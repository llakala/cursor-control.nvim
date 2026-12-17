-- Place a cursor on all instances of the current word / visual selection in the
-- motion's range

local M = {}
M.normal_operator = function(motion)
  motion = motion or ""
  local ns = vim.api.nvim_create_namespace("nvim.multicursor")
  local primary_pos = vim.api.nvim_win_get_cursor(0)
  local primary_vimpos = vim.fn.getpos(".")

  -- fail if the cursor is off-line
  if primary_vimpos[4] ~= 0 or primary_vimpos[3] > #vim.fn.getline(".") then
    if motion == "" then
      vim.o.operatorfunc = function()
        vim.fn.setpos(".", primary_vimpos)
      end
      local keys = vim.keycode("g@" .. motion)
      vim.api.nvim_feedkeys(keys, "ni", false)
    end
    return
  end

  -- if current character is special, use it. otherwise, expand <cword>
  local cword = vim.fn.getregion(primary_vimpos, primary_vimpos)[1]
  local cword_len = 1
  if vim.fn.match(cword, [[\k]]) ~= -1 then
    cword = vim.fn.expand("<cword>")
    cword_len = #cword
    cword = [[\C\V\<]] .. vim.fn.escape(cword, [[\]]) .. [[\>]]
  else
    assert(cword_len == #cword) -- TODO: remove when we're sure this is true
    cword = [[\C\V]] .. vim.fn.escape(cword, [[\]])
  end

  vim.o.operatorfunc = function(optype)
    local start_pos = vim.api.nvim_buf_get_mark(0, "[")
    local end_pos = vim.api.nvim_buf_get_mark(0, "]")
    if optype == "line" then
      start_pos[2] = 0
      end_pos[2] = #vim.fn.getline(end_pos[1]) - 1
      -- TODO: visual block mode?
    end

    -- We don't know exactly where the primary match started, so we have to
    -- underestimate
    vim.api.nvim_win_set_cursor(0, { start_pos[1], 0 })

    local matches = {}
    local dist
    local match = vim.fn.searchpos(cword, "Wc", end_pos[1])
    repeat
      match[2] = match[2] - 1
      if
        -- primary selection is within the match's range
        match[1] == primary_pos[1]
        and match[2] <= primary_pos[2]
        and match[2] + cword_len >= primary_pos[2]
      then
        if dist then
          assert(false) -- TODO: remove
        end
        -- store the offset from the primary cursor to the start of its match
        dist = primary_pos[2] - match[2]
      elseif
        -- start of the match is between start_pos and end_pos
        (match[1] > start_pos[1] or match[2] >= start_pos[2])
        and (match[1] < end_pos[1] or match[2] <= end_pos[2])
      then
        matches[#matches + 1] = match
      end
      match = vim.fn.searchpos(cword, "W", end_pos[1])
    until match[1] == 0 and match[2] == 0

    vim.api.nvim_win_set_cursor(0, primary_pos)
    for _, m in ipairs(matches) do
      vim.api.nvim_buf_set_extmark(0, ns, m[1] - 1, m[2] + dist)
    end
  end

  local keys = vim.keycode("1q=g@" .. motion)
  vim.api.nvim_feedkeys(keys, "ni", false)
end

M.normal_line = function()
  M.normal_operator("_")
end

M.visual_operator = function(motion)
  local ns = vim.api.nvim_create_namespace("nvim.multicursor")
  motion = motion or ""
  local primary_vimpos = vim.fn.getpos(".")
  local other_vimpos = vim.fn.getpos("v")

  -- fail if the cursor is off-line
  if primary_vimpos[4] ~= 0 or other_vimpos[4] ~= 0 then
    if motion == "" then
      vim.o.operatorfunc = function()
        vim.fn.setpos(".", primary_vimpos)
      end
      local keys = vim.keycode("<Esc>g@" .. motion)
      vim.api.nvim_feedkeys(keys, "ni", false)
    end
    return
  end

  -- TODO: add newline to `lines`
  -- TODO: v on empty line doesn't work
  if primary_vimpos[3] > #vim.fn.getline(primary_vimpos[2]) then
    primary_vimpos[3] = primary_vimpos[3] - 1
  end
  if other_vimpos[3] > #vim.fn.getline(other_vimpos[2]) then
    other_vimpos[3] = other_vimpos[3] - 1
  end

  local primary = { primary_vimpos[2], primary_vimpos[3] - 1 }
  local primary_offset = vim.pos.cursor(0, primary):to_offset()
  local other = { other_vimpos[2], other_vimpos[3] - 1 }
  local other_offset = vim.pos.cursor(0, other):to_offset()
  local sel_start, sel_start_offset
  if primary_offset < other_offset then
    sel_start, sel_start_offset = primary, primary_offset
  else
    sel_start, sel_start_offset = other, other_offset
  end

  -- get current visual selection
  local text = [[\C\V]]
  local text_len = 0
  local lines = vim.fn.getregion(other_vimpos, primary_vimpos, { type = vim.fn.mode() })
  for i, line in ipairs(lines) do
    if i ~= 1 then
      text = text .. [[\n]]
      text_len = text_len + 1
    end
    text_len = text_len + #line
    text = text .. vim.fn.escape(line, [[\]])
  end

  vim.o.operatorfunc = function(optype)
    local range_start = vim.api.nvim_buf_get_mark(0, "[")
    local range_end = vim.api.nvim_buf_get_mark(0, "]")

    if optype == "line" then
      sel_start[2] = 0
      range_start[2] = 0
      range_end[2] = #vim.fn.getline(range_end[1]) - 1
      -- TODO: visual block mode
    end

    local range_start_offset = vim.pos.cursor(0, range_start):to_offset()
    local range_end_offset = vim.pos.cursor(0, range_end):to_offset()
    local forward = range_start_offset > primary_offset

    -- when going forwards, we can simply start at our selection and use it as
    -- the first match, when going backwards, we need to include matches before
    -- the selection
    vim.api.nvim_win_set_cursor(0, forward and sel_start or range_start)
    -- TODO: make sure changes to this account for `qcig`
    local dynamic_start_offset = forward and sel_start_offset or range_start_offset

    local offsets = {}
    -- primary cursor's offset from the start of its match
    local dist = primary_offset - sel_start_offset
    -- TODO: why does the e flag not fix intersecting matches?
    -- TODO: why does the e flag break visual line mode?
    local match = vim.fn.searchpos(text, "Wc", range_end[1])

    repeat
      match[2] = match[2] - 1
      local offset = vim.pos.mark(0, match[1], match[2]):to_offset()

      if
        offset ~= sel_start_offset
        and offset >= dynamic_start_offset
        and offset <= range_end_offset
        -- TODO: how to make this work backwards?
        -- and (offset >= (offsets[#offsets] or sel_start_offset) + text_len)
      then
        -- assert(offset >= start_offset)
        offsets[#offsets + 1] = offset
      end
      match = vim.fn.searchpos(text, "W", range_end[1])
    until match[1] == 0 and match[2] == 0

    vim.api.nvim_win_set_cursor(0, primary)
    assert(dist ~= nil) -- for debugging, this should be impossible

    for _, offset in ipairs(offsets) do
      local row, col = vim.pos.offset(0, offset + dist):to_extmark()
      vim.api.nvim_buf_set_extmark(0, ns, row, col)
    end
  end

  local keys = vim.keycode("<Esc>1q=g@" .. motion)
  vim.api.nvim_feedkeys(keys, "ni", false)
end

M.visual_line = function()
  M.visual_operator("_")
end

return M
