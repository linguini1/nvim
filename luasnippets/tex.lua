-- Helper functions for figuring out contexts

local MATH_ENVIRONMENTS = {
    displaymath = true,
    equation = true,
    eqnarray = true,
    align = true,
    math = true,
    array = true,
}

local MATH_NODES = {
    displayed_equation = true,
    inline_formula = true,
}

local function get_node_at_cursor()
    local cursor = vim.api.nvim_win_get_cursor(0)
    local cursor_range = { cursor[1] - 1, cursor[2] }
    local buf = vim.api.nvim_get_current_buf()
    local ok, parser = pcall(vim.treesitter.get_parser, buf, "latex")
    if not ok or not parser then return end
    local root_tree = parser:parse()[1]
    local root = root_tree and root_tree:root()

    if not root then return end

    return root:named_descendant_for_range(
        cursor_range[1],
        cursor_range[2],
        cursor_range[1],
        cursor_range[2]
    )
end

local function in_comment()
    local node = get_node_at_cursor()
    while node do
        if node:type() == "comment" then return true end
        node = node:parent()
    end
    return false
end

-- https://github.com/nvim-treesitter/nvim-treesitter/issues/1184#issuecomment-830388856
local function in_mathzone()
    local buf = vim.api.nvim_get_current_buf()
    local node = get_node_at_cursor()
    while node do
        if MATH_NODES[node:type()] then
            return true
        elseif
            node:type() == "math_environment"
            or node:type() == "generic_environment"
        then
            local begin = node:child(0)
            local names = begin and begin:field("name")
            if
                names
                and names[1]
                and MATH_ENVIRONMENTS[vim.treesitter
                    .get_node_text(names[1], buf)
                    :match("[A-Za-z]+")]
            then
                return true
            end
        end
        node = node:parent()
    end
    return false
end

local function in_env(name)
    local x, y = vim.fn["vimtex#env#is_inside"](name)
    return x ~= 0 and y ~= 0
end

-- Negated versions for opposite contexts

local function not_in_mathzone() return not in_mathzone() end
local function not_in_comment() return not in_comment() end
local function not_in_env(name) return not in_env(name) end

-- Create a snippet for an indexed operator
local function indexed_operator(opcmd)
    return {
        t(opcmd .. "_{"),
        i(1, "i = 1"), -- Index var
        t("}"),
        c(2, {
            sn(nil, { t("^{"), i(1), t("}") }), -- Max index number
            t(""), -- Nothing (for set index var)
        }),
        t(" "),
        i(3, "x_i"), -- Variable
    }
end

return {
    s({
        trig = "\\begin",
        priority = 1001,
        name = "begin",
        dscr = "Opens a begin directive with a matching end directive.",
    }, {
        t("\\begin{"),
        i(1),
        t({ "}", "\t" }),
        i(0),
        f(
            function(args) return { "", "\\end{" .. args[1][1] .. "}" } end,
            { 1 }
        ),
    }),
    s({
        trig = "fig",
        name = "figure",
        dscr = "Figure environment.",
    }, {
        t({ "\\begin{figure}", "\t\\centering", "\t\\includegraphics[" }),
        i(1, "0.8"), -- Percentage
        c(2, { -- Unit
            t("\\textwidth"),
            t("\\linewidth"),
        }),
        t("]{"),
        i(3, "assets/file.png"), -- Image file
        t({ "}", "\t\\caption{" }),
        i(4, "Lorem ipsum dolor"), -- Caption
        t({ "}", "\t\\label{fig:" }),
        i(5, "fig1"), -- Label,
        t({ "}", "\\end{figure}" }),
    }),
    s({
        trig = "table",
        name = "table",
        dscr = "Table environment",
    }, {
        t({ "\\begin{table}", "\t\\centering", "\t\\caption{" }),
        i(1, "Lorem ipsum dolor"), -- Caption
        t({ "}", "\t\\begin{tabular}{" }),
        i(2, "| c |"), -- Table column formatting
        t({ "}", "\t\t" }),
        i(3), -- Table content
        t({ "", "\t\\end{tabular}", "\\end{table}" }),
    }),
    s({
        trig = "iff",
        name = "iff",
        dscr = "If and only if",
    }, {
        t("$\\iff$"),
    }, { condition = not_in_mathzone, show_condition = not_in_mathzone }),
}, {
    -- Constructions
    s({
        trig = "pgrad",
        name = "Partial gradient",
        dscr = "Partial gradient.",
    }, {
        c(1, {
            -- Fraction form
            sn(nil, {
                t("\\frac{\\partial "),
                i(1), -- Function
                t("}{\\partial "),
                i(2), -- Variable
                t("}"),
                i(0),
            }),
            -- Division form
            sn(nil, {
                t("\\partial "),
                i(1), -- Function
                t(" / \\partial "),
                i(2), -- Variable
            }),
        }),
    }),
    s({
        trig = "\\author",
        name = "author",
        dscr = "My name as an author directive.",
    }, {
        t("\\author{Matteo Golin}"),
    }),
    s(
        { trig = "sum", name = "Sum" },
        indexed_operator("\\sum"),
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "prod", name = "Product" },
        indexed_operator("\\prod"),
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "coprod", name = "Co product" },
        indexed_operator("\\coprod"),
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "bcup", name = "Union" },
        indexed_operator("\\bigcup"),
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "bcap", name = "Intersection" },
        indexed_operator("\\bigcap"),
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s({ trig = "lim", name = "Limit" }, {
        t("\\lim_{"),
        i(1), -- Variable
        t(" \\to "), -- TODO: why not \rightarrow?
        i(2, "\\infty"), -- Limit
        t("}"),
    }, { condition = in_mathzone, show_condition = in_mathzone }),
    s({ trig = "inte", name = "Integral" }, {
        c(1, {
            sn(nil, { -- Definite integral
                t("\\int_{"),
                i(1), -- Lower limit
                t("}"),
                t("^{"),
                i(2), -- Upper limit
                t("} "),
                i(3), -- Integrand
                t(" \\,d"),
                i(4, "x"), -- Variable of integration
            }),
            sn(nil, { -- Indefinite integral
                t("\\int "),
                i(1), -- Integrand
                t(" \\,d"),
                i(2, "x"), -- Variable of integration
            }),
        }),
    }, { condition = in_mathzone, show_condition = in_mathzone }),
    -- Automatic short-hands in math mode
    s({
        trig = "iff",
        name = "iff",
        dscr = "If and only if",
    }, {
        t("\\iff"),
    }, { condition = in_mathzone, show_condition = in_mathzone }),
    s(
        { trig = ">=" },
        { t("\\ge") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "<=" },
        { t("\\le") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "!=" },
        { t("\\neq") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "=>", name = "Implies" },
        { t("\\implies") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "=<", name = "Implied by" },
        { t("\\impliedby") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s( -- TODO: won't auto-expand?
        { trig = "^inv", name = "Inverse" },
        { t("^{-1}") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s( -- TODO: Can't get this to expand __ to _{}; have to check trigEngine?
        { trig = "__", name = "Escaped subscript" },
        { t("_{"), i(1), t("}") },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s({
        trig = "//",
        name = "frac.",
        dscr = "Fraction.",
    }, {
        t("\\frac{"),
        i(1, "1"), -- Common to have 1/something
        t("}{"),
        i(2),
        t("}"),
        i(0),
    }, { condition = in_mathzone, show_condition = in_mathzone }),
    s(
        { trig = "pmat", name = "Matrix (paren)" },
        { t({ "\\begin{pmat}", "\t" }), i(1), t({ "", "\\end{pmat}" }) },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
    s(
        { trig = "bmat", name = "Matrix (brace)" },
        { t({ "\\begin{bmat}", "\t" }), i(1), t({ "", "\\end{bmat}" }) },
        { condition = in_mathzone, show_condition = in_mathzone }
    ),
}
