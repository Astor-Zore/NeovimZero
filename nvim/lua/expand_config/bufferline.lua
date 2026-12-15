-- =============================================================================
-- Bufferline.nvim Configuration
-- Modern, clean buffer line with dark theme compatibility
-- =============================================================================

vim.opt.termguicolors = true

local bufferline = require("bufferline")

-- =============================================================================
-- Helper Functions
-- =============================================================================

-- Custom numbers: show ordinal/total (e.g., "2/5")
local function buffer_numbers(opts)
    local total_buffers = #vim.fn.getbufinfo({ buflisted = 1 })
    return string.format("%d/%d", opts.ordinal, total_buffers)
end

-- Custom filter: hide help and quickfix buffers from bufferline
local function custom_filter(buf_number, buf_numbers)
    if vim.bo[buf_number].filetype == "help" then
        return false
    end
    if vim.bo[buf_number].buftype == "quickfix" then
        return false
    end
    if vim.fn.bufname(buf_number):match("%.log$") then
        return false
    end
    return true
end

-- Diagnostics indicator with icons
local function diagnostics_indicator(count, level, diagnostics_dict, context)
    local icons = {
        error = " ",
        warning = " ",
        info = " ",
        hint = " ",
    }
    local icon = icons[level] or " "
    return " " .. icon .. count
end

-- =============================================================================
-- Main Setup
-- =============================================================================

bufferline.setup({
    options = {
        mode = "buffers",
        style_preset = bufferline.style_preset.default,
        themable = true,

        numbers = buffer_numbers,

        close_command = "bdelete! %d",
        right_mouse_command = "bdelete! %d",
        left_mouse_command = "buffer %d",
        middle_mouse_command = nil,

        -- Active buffer indicator
        indicator = {
            icon = "▎",
            style = "icon",
        },

        -- Icons
        buffer_close_icon = "󰅖",
        modified_icon = "●",
        close_icon = "󰅖",
        left_trunc_marker = "",
        right_trunc_marker = "",

        -- Name formatting
        max_name_length = 22,
        max_prefix_length = 15,
        truncate_names = true,
        tab_size = 0, -- auto-size

        -- LSP Diagnostics
        diagnostics = "nvim_lsp",
        diagnostics_update_in_insert = false,
        diagnostics_update_on_event = true,
        diagnostics_indicator = diagnostics_indicator,

        -- Filter
        custom_filter = custom_filter,

        -- Sidebar offsets
        offsets = {
            {
                filetype = "NvimTree",
                text = "File Explorer",
                text_align = "left",
                separator = true,
            },
            {
                filetype = "neo-tree",
                text = "Neo-tree",
                text_align = "left",
                separator = true,
            },
            {
                filetype = "undotree",
                text = "Undo Tree",
                text_align = "center",
                separator = true,
            },
            {
                filetype = "Outline",
                text = "Symbols",
                text_align = "right",
                separator = true,
            },
        },

        -- Appearance
        color_icons = true,
        show_buffer_icons = true,
        show_buffer_close_icons = true,
        show_close_icon = true,
        show_tab_indicators = true,
        show_duplicate_prefix = true,
        duplicates_across_groups = true,
        persist_buffer_sort = true,
        move_wraps_at_ends = false,

        -- Thin separator: 1px line between tabs, no white gaps
        separator_style = "thin",

        -- Tab sizing
        enforce_regular_tabs = false,
        always_show_bufferline = true,
        auto_toggle_bufferline = true,

        -- Hover shows close button
        hover = {
            enabled = true,
            delay = 200,
            reveal = { "close" },
        },

        -- Sorting
        sort_by = "insert_after_current",

        -- Buffer groups
        groups = {
            items = {},
        },

        -- Pick buffer by letter
        pick = {
            alphabet = "abcdefghijklmopqrstuvwxyzABCDEFGHIJKLMOPQRSTUVWXYZ1234567890",
        },
    },

    -- =============================================================================
    -- Highlights: let the theme handle everything (themable = true)
    -- Only override separator to avoid white gaps
    -- =============================================================================
    highlights = {
        -- Blend separators into the bar background, preventing white gaps
        separator = {
            fg = { attribute = "bg", highlight = "TabLine" },
        },
        separator_selected = {
            fg = { attribute = "bg", highlight = "TabLine" },
        },
        separator_visible = {
            fg = { attribute = "bg", highlight = "TabLine" },
        },
        -- Active tab text: bold, no italic
        buffer_selected = {
            bold = true,
            italic = false,
        },
    },
})

-- =============================================================================
-- Adaptive tab colors: re-derive from the active colorscheme
-- =============================================================================
-- Design (VSCode / Tokyo Night style "raised card"):
--   * inactive tabs: keep the theme's dim TabLine look;
--   * active tab: a noticeably LIGHTER block (dark themes) / paper-white
--     block (light themes) derived from Normal's background, with bright
--     Normal foreground text — so the active tab reads like it is raised
--     out of the bar and connected to the editor below it.
-- Because `themable = true` makes bufferline follow TabLine*/TabLineFill
-- groups, we only override those, and re-apply on every colorscheme switch.
local function setup_tabline_hl()
    local function get(name)
        local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
        return ok and hl or {}
    end
    local normal = get("Normal")
    local function chan(color, i)
        return math.floor(color / 256 ^ (2 - i)) % 256
    end
    -- transparent themes (e.g. dracula soft) leave Normal without a bg;
    -- fall back to TabLine's bg, then sane defaults
    local bg = normal.bg or get("TabLine").bg or 0x303030
    local r, g, b = chan(bg, 0), chan(bg, 1), chan(bg, 2)
    local lum = 0.299 * r + 0.587 * g + 0.114 * b
    local dark = lum <= 128
    -- dark themes: lift the active block clearly out of the bar;
    -- light themes: near-paper white, still clearly distinct from the grey bar
    local amount = dark and 0.28 or 0.15
    local function blend(c)
        return math.floor(c + (255 - c) * amount)
    end
    local active_bg = string.format("#%02x%02x%02x", blend(r), blend(g), blend(b))
    local fg = normal.fg and string.format("#%06x", normal.fg)
        or (dark and "#e0e0e0" or "#303030")

    vim.api.nvim_set_hl(0, "TabLineSel", { bg = active_bg, fg = fg, bold = true })
    -- bufferline resolves TabLine* into its own BufferLine* groups at setup
    -- time and does NOT follow later TabLine* changes, so override the
    -- BufferLine* groups directly as well. Every sub-element of the active
    -- tab (numbers, icon, name, close button, diagnostics...) has its own
    -- `*Selected` group, so walk them all: replace the background with the
    -- active card color, keep theme-provided foregrounds (diagnostic
    -- colors etc.), and only force the bright fg on plain text elements.
    local plain_fg_groups = {
        "BufferLineBufferSelected",
        "BufferLineNumbersSelected",
        "BufferLineModifiedSelected",
        "BufferLineDuplicateSelected",
        "BufferLinePickSelected",
        "BufferLineCloseButtonSelected",
        "BufferLineTabSelected",
    }
    for _, grp in ipairs(plain_fg_groups) do
        pcall(vim.api.nvim_set_hl, 0, grp, { bg = active_bg, fg = fg, bold = true })
    end
    -- every other existing *Selected group: keep its fg (e.g. diagnostic
    -- colors, file-type icons), just repaint the background
    for _, grp in ipairs(vim.fn.getcompletion("BufferLine", "highlight")) do
        if grp:match("Selected$") and not grp:match("Separator") and not grp:match("Indicator")
            and not vim.list_contains(plain_fg_groups, grp) then
            local old = get(grp)
            if old.fg then
                pcall(vim.api.nvim_set_hl, 0, grp, { bg = active_bg, fg = old.fg })
            else
                pcall(vim.api.nvim_set_hl, 0, grp, { bg = active_bg })
            end
        end
    end
    -- blend the thin separators around the active tab into the card color
    pcall(vim.api.nvim_set_hl, 0, "BufferLineSeparatorSelected", { fg = active_bg })
    pcall(vim.api.nvim_set_hl, 0, "BufferLineSeparatorSelectedVisible", { fg = active_bg })
    pcall(vim.api.nvim_set_hl, 0, "BufferLineTabSeparatorSelected", { fg = active_bg })
    -- icons are a special case: bufferline creates `BufferLineIcon*`
    -- groups lazily at render time from its *internal* resolved highlight
    -- spec (captured from the theme at setup), and caches them. So we also
    -- patch the internal spec table and clear the icon cache, so newly
    -- created icon groups inherit our colors.
    local ok_cfg, conf = pcall(require, "bufferline.config")
    if ok_cfg and conf.get and conf.get() and conf.get().highlights then
        local hls = conf.get().highlights
        for _, key in ipairs({
            "buffer_selected",
            "numbers_selected",
            "modified_selected",
            "duplicate_selected",
            "pick_selected",
            "close_button_selected",
            "tab_selected",
            "diagnostic_selected",
            "error_selected",
            "warning_selected",
            "info_selected",
            "hint_selected",
        }) do
            if type(hls[key]) == "table" then
                hls[key].bg = active_bg
            end
        end
        pcall(function() require("bufferline.highlights").reset_icon_hl_cache() end)
    end

    -- keep inactive tabs as the theme styles them, but make sure the bar
    -- itself stays a dim, recessed background
    local tabline = get("TabLine")
    if tabline.bg == nil then
        local dim = dark and 0.35 or 0.12
        local function dimm(c)
            return math.floor(c * (1 - dim))
        end
        local bar = string.format("#%02x%02x%02x", dimm(r), dimm(g), dimm(b))
        vim.api.nvim_set_hl(0, "TabLine", { bg = bar, fg = dark and "#909090" or "#707070" })
    end
    vim.api.nvim_set_hl(0, "TabLineFill", { bg = get("TabLine").bg })
end

setup_tabline_hl()
vim.api.nvim_create_autocmd("ColorScheme", { callback = setup_tabline_hl })