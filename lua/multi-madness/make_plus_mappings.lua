-- Create macro bindings on +, -, and _
-- This frees up q to be used as a multicursor leader

vim.keymap.set({ "n", "x" }, "+", function()
  if vim.fn.reg_recording() ~= "" then
    return "q"
  end
  local char = vim.fn.getcharstr()
  if char == "+" then
    return "qq"
  end
  return "q" .. char
end, { expr = true })

-- Repeat last recorded macro
vim.keymap.set("n", "-", function()
  local reg = vim.fn.reg_recorded()
  return reg == "" and "" or ("@" .. reg)
end, { expr = true })
vim.keymap.set("x", "-", function()
  local reg = vim.fn.reg_recorded()
  return reg == "" and "" or ":normal! @" .. reg .. "<CR>"
end, { silent = true, expr = true })

-- Repeat <register> as a macro
vim.keymap.set("n", "_", "@")
vim.keymap.set("n", "__", "@@")
vim.keymap.set("x", "_", function()
  return ":normal! @" .. vim.fn.getcharstr() .. "<CR>"
end, { silent = true, expr = true })
