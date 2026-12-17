-- TODO: document

local M = {}

M.normal_operator = function(motion)
  local cursor = vim.api.nvim_win_get_cursor(0)
  motion = motion or ""

  vim.o.operatorfunc = function(optype)
    local key
    if optype == "line" then
      key = "V"
    elseif optype == "block" then
      key = vim.keycode("<C-v>")
    else
      key = "v"
    end

    local range_start = vim.api.nvim_buf_get_mark(0, "[")
    local range_end = vim.api.nvim_buf_get_mark(0, "]")
    if cursor[1] <= range_start[1] then
      range_start, range_end = range_end, range_start
    end

    vim.api.nvim_win_set_cursor(0, range_start)
    vim.api.nvim_feedkeys(key, "nx", false)
    vim.api.nvim_win_set_cursor(0, range_end)

    vim.api.nvim_create_autocmd("CmdAtom", {
      callback = function()
        vim.cmd("silent! normal! 1q=")
        return true
      end,
    })
    vim.api.nvim_feedkeys("zq", "n", false)
  end

  local keys = vim.keycode("g@" .. motion)
  vim.api.nvim_feedkeys(keys, "ni", false)
end

M.normal_line = function()
  M.normal_operator("_")
end

M.visual_operator = function(motion)
  motion = motion or ""

  vim.api.nvim_create_autocmd("CmdAtom", {
    callback = function()
      vim.cmd("silent! normal! 1q=")
      return true
    end,
  })

  local keys = vim.keycode("zq" .. motion)
  vim.api.nvim_feedkeys(keys, "n", false)
end

return M
