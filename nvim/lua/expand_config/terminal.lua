-- Floating terminal management using Neovim's built-in :terminal.
-- <C-t> (TermToggle):
--   - terminal float visible  -> hide it (shell job keeps running, 'hidden' is set)
--   - terminal hidden/none   -> show/create it as a floating window
-- Dragging: hold left mouse button on the floating terminal and move -- the
-- window follows the cursor (implemented via LeftDrag mouse events).
local M = {}

local term_bufnr = nil
local term_winid = nil

-- Default size/position (percent of editor screen)
local WIDTH_RATIO = 0.8
local HEIGHT_RATIO = 0.7

local function term_alive()
	if not term_bufnr or not vim.api.nvim_buf_is_valid(term_bufnr) then
		return false
	end
	if vim.bo[term_bufnr].buftype ~= "terminal" then
		return false
	end
	local job = vim.b[term_bufnr].terminal_job_id
	if not job then
		return false
	end
	local running = false
	pcall(function()
		local r = vim.fn.jobwait({ job }, 0)
		-- vim.fn.jobwait may return a list-wrapped number ({-1}) from Lua
		if type(r) == "table" then
			r = r[1]
		end
		running = (r == -1)
	end)
	return running
end

local function close_float()
	if term_winid and vim.api.nvim_win_is_valid(term_winid) then
		vim.api.nvim_win_close(term_winid, false)
	end
	term_winid = nil
end

local function open_float()
	local width = math.floor(vim.o.columns * WIDTH_RATIO)
	local height = math.floor(vim.o.lines * HEIGHT_RATIO)
	local row = math.floor((vim.o.lines - height) / 2)
	local col = math.floor((vim.o.columns - width) / 2)

	local config = {
		relative = "editor",
		row = row,
		col = col,
		width = width,
		height = height,
		style = "minimal",
		border = "rounded",
	}
	if term_winid and vim.api.nvim_win_is_valid(term_winid) then
		vim.api.nvim_win_set_config(term_winid, config)
	else
		term_winid = vim.api.nvim_open_win(term_bufnr, true, config)
	end
	vim.cmd("startinsert")
end

function M.toggle()
	if term_winid and vim.api.nvim_win_is_valid(term_winid) then
		close_float()
		return
	end

	if not term_alive() then
		-- Dead or none: wipe the old buffer and start a fresh terminal
		if term_bufnr and vim.api.nvim_buf_is_valid(term_bufnr) then
			pcall(vim.api.nvim_buf_delete, term_bufnr, { force = true })
		end
		vim.o.hidden = true
		local buf = vim.api.nvim_create_buf(false, true)
		term_bufnr = buf
		-- Run termopen with `buf` as the target without touching the
		-- current buffer of any window
		vim.api.nvim_buf_call(buf, function()
			vim.fn.termopen(vim.o.shell)
		end)
		vim.api.nvim_create_autocmd("TermClose", {
			buffer = buf,
			callback = function()
				if term_winid and vim.api.nvim_win_is_valid(term_winid) then
					vim.api.nvim_win_close(term_winid, true)
					term_winid = nil
				end
				if term_bufnr and vim.api.nvim_buf_is_valid(term_bufnr) then
					vim.api.nvim_buf_delete(term_bufnr, { force = true })
				end
				term_bufnr = nil
			end,
		})
	end

	open_float()
end

-- ===== Drag-to-move: only drags when the press started on the float's =====
-- ===== border, so clicking inside the terminal still selects text.     =====
local dragging = false
local drag_row, drag_col = nil, nil
local press_on_border = false

-- Is the mouse position on the float's border (not its content area)?
local function on_float_border(mpos)
	if not (term_winid and vim.api.nvim_win_is_valid(term_winid)) then
		return false
	end
	if mpos.winid ~= term_winid then
		return false
	end
	-- win_config: row/col are the top-left of the border box; width/height
	-- include the border. Border = outside the inner text area.
	local cfg = vim.api.nvim_win_get_config(term_winid)
	local height = vim.api.nvim_win_get_height(term_winid) -- text rows
	local width = vim.api.nvim_win_get_width(term_winid) -- text cols
	-- Position relative to the window's border box (top-left corner)
	local rel_col = mpos.screencol - cfg.col
	local rel_row = mpos.screenrow - cfg.row
	-- Inner text area is inset by 1 from the border box on each side.
	local in_text = rel_col >= 2 and rel_col <= width + 1
		and rel_row >= 2 and rel_row <= height + 1
	return not in_text
end

vim.keymap.set("n", "<LeftMouse>", function()
	local mpos = vim.fn.getmousepos()
	press_on_border = on_float_border(mpos)
	dragging = false
	return "<LeftMouse>"
end, { expr = true, desc = "Begin drag on border press" })

vim.keymap.set("n", "<LeftDrag>", function()
	if not press_on_border then
		return "<LeftDrag>"
	end
	if not (term_winid and vim.api.nvim_win_is_valid(term_winid)) then
		dragging = false
		return "<LeftDrag>"
	end

	local mpos = vim.fn.getmousepos()
	local cfg = vim.api.nvim_win_get_config(term_winid)

	if not dragging then
		dragging = true
		drag_row, drag_col = mpos.screenrow, mpos.screencol
		return ""
	end

	local drow = mpos.screenrow - drag_row
	local dcol = mpos.screencol - drag_col
	drag_row, drag_col = mpos.screenrow, mpos.screencol

	vim.api.nvim_win_set_config(term_winid, {
		relative = "editor",
		row = cfg.row + drow,
		col = cfg.col + dcol,
	})
	return ""
end, { expr = true, desc = "Drag floating terminal by its border" })

vim.keymap.set("n", "<LeftRelease>", function()
	dragging = false
	press_on_border = false
	return "<LeftRelease>"
end, { expr = true })

vim.api.nvim_create_user_command("TermToggle", M.toggle, {
	nargs = 0,
	desc = "Toggle floating terminal",
})

return M
