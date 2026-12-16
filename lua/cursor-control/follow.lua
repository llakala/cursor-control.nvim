-- When disabling follow mode, if there's an extra multicursor underneath the
-- main cursor, delete it

local ns = vim.api.nvim_create_namespace("nvim.multicursor")

local function await_motion(value)
  local triggered = false
  vim.api.nvim_create_autocmd("CmdAtom", {
    callback = function()
      if not triggered then
        triggered = true
        return
      end
      vim.o.follow = value
      return true
    end,
  })
end

local function delete_multi_at_cursor()
  local cursor = vim.api.nvim_win_get_cursor(0)
  cursor[1] = cursor[1] - 1
  local extmarks = vim.api.nvim_buf_get_extmarks(0, ns, cursor, cursor, {})
  if #extmarks > 0 then
    vim.api.nvim_buf_del_extmark(0, ns, extmarks[1][1])
  end
end

local M = {}

M.enable = function()
  vim.o.follow = true
end
M.enable_once = function()
  vim.o.follow = true
  await_motion(false)
end

M.disable = function()
  vim.o.follow = false
  delete_multi_at_cursor()
end
M.disable_once = function()
  vim.o.follow = false
  await_motion(true)
end

M.toggle = function()
  if vim.o.follow then
    M.enable()
  else
    M.disable()
  end
end
M.toggle_once = function()
  if vim.o.follow then
    M.enable_once()
  else
    M.disable_once()
  end
end

return M
