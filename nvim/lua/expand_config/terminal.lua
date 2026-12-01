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
		-- termopen must run with the new buffer as current, so the job
		-- attaches to it
		local prev = vim.api.nvim_get_current_buf()
		vim.api.nvim_set_current_buf(buf)
		vim.fn.termopen(vim.o.shell)
		vim.api.nvim_set_current_buf(prev)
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

-- ===== Drag-to-move: when LeftDrag happens over the floating terminal =====
local dragging = false
local drag_row, drag_col = nil, nil

vim.keymap.set("n", "<LeftDrag>", function()
	local mpos = vim.fn.getmousepos()
	if not (term_winid and vim.api.nvim_win_is_valid(term_winid)) then
		dragging = false
		return "<LeftDrag>"
	end
	local winid = mpos.winid
	-- Only start/continue dragging when the mouse is over the float
	if winid ~= term_winid then
		if dragging then
			-- Mouse moved off the float while dragging: keep following
			winid = term_winid
		else
			return "<LeftDrag>"
		end
	end

	local config = vim.api.nvim_win_get_config(term_winid)
	local cur_row, cur_col = config.row, config.col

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
		row = cur_row + drow,
		col = cur_col + dcol,
	})
	return ""
end, { expr = true, desc = "Drag floating terminal" })

vim.keymap.set("n", "<LeftRelease>", function()
	dragging = false
	return ""
end, { expr = true })

vim.api.nvim_create_user_command("TermToggle", M.toggle, {
	nargs = 0,
	desc = "Toggle floating terminal",
})

return M
