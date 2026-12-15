require 'treesitter-context'.setup {
    enable = true,            -- Enable this plugin (Can be enabled/disabled later via commands)
    multiwindow = false,      -- Enable multiwindow support.
    max_lines = 0,            -- How many lines the window should span. Values <= 0 mean no limit.
    min_window_height = 0,    -- Minimum editor window height to enable context. Values <= 0 mean no limit.
    line_numbers = true,
    multiline_threshold = 20, -- Maximum number of lines to show for a single context
    trim_scope = 'outer',     -- Which context lines to discard if `max_lines` is exceeded. Choices: 'inner', 'outer'
    mode = 'cursor',          -- Line used to calculate context. Choices: 'cursor', 'topline'
    -- Separator between context and content. Should be a single character string, like '-'.
    -- When separator is set, the context will only show up when there are at least 2 lines above cursorline.
    separator = nil,
    zindex = 20,     -- The Z-index of the context window
    on_attach = nil, -- (fun(buf: integer): boolean) return false to disable attaching
}

-- Frozen context window: derive its colors from the current
-- colorscheme at runtime, so every theme gets a matching look.
-- Design: a subtle "header bar" like VSCode sticky scroll —
--   * background: slightly *lighter* than Normal bg in dark themes
--     (slightly darker in light themes) so it reads as a floating
--     panel without feeling heavy;
--   * bottom: a thin hairline under the context window.
local function setup_context_hl()
    local ok, normal = pcall(vim.api.nvim_get_hl, 0, { name = "Normal", link = false })
    if not ok or normal.bg == nil then
        return
    end
    local bg = normal.bg
    local function chan(color, i) -- extract channel i (0,1,2) of a 0xRRGGBB color
        return math.floor(color / 256 ^ (2 - i)) % 256
    end
    local r, g, b = chan(bg, 0), chan(bg, 1), chan(bg, 2)
    local lum = 0.299 * r + 0.587 * g + 0.114 * b
    local dark = lum <= 128
    -- lift dark backgrounds slightly, dim light ones slightly
    local amount = dark and 0.07 or 0.05
    local target = dark and 0xFFFFFF or 0x000000
    local tr, tg, tb = chan(target, 0), chan(target, 1), chan(target, 2)
    local function blend(c, t)
        return math.floor(c + (t - c) * amount)
    end
    local hex = string.format(
        "#%02x%02x%02x",
        blend(r, tr),
        blend(g, tg),
        blend(b, tb)
    )
    vim.api.nvim_set_hl(0, "TreesitterContext", { bg = hex })
    vim.api.nvim_set_hl(0, "TreesitterContextLineNumber", { bg = hex })
    -- a slightly stronger tint for the line-number column gives the
    -- bar a subtle two-tone structure
    local amount2 = dark and 0.13 or 0.10
    local function blend2(c, t)
        return math.floor(c + (t - c) * amount2)
    end
    local hex2 = string.format(
        "#%02x%02x%02x",
        blend2(r, tr),
        blend2(g, tg),
        blend2(b, tb)
    )
    vim.api.nvim_set_hl(0, "TreesitterContextLineNumber", { bg = hex2 })
    -- hairline under the context bar: use the theme's Comment grey
    local comment_ok, comment = pcall(vim.api.nvim_get_hl, 0, { name = "Comment", link = false })
    local sp
    if comment_ok and comment.fg then
        sp = string.format("#%06x", comment.fg)
    else
        sp = dark and "#6c7086" or "#a0a0a0"
    end
    vim.api.nvim_set_hl(0, "TreesitterContextBottom", {
        underline = true,
        sp = sp,
    })
    vim.api.nvim_set_hl(0, "TreesitterContextSeparator", { fg = sp, bg = hex })
end

setup_context_hl()
-- re-apply whenever the colorscheme changes (theme switch at runtime)
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = setup_context_hl,
})
