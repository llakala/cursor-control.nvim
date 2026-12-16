-- TODO: docuemnt

---@class (exact) CursorMeta
---@field range vim.Range
---@field text string[]
---@field start_offset integer
---@field end_offset integer
---@field cursor_offset integer
---@field primary boolean?

local ns = vim.api.nvim_create_namespace("nvim.multicursor")
local cursor_ns = vim.api.nvim_create_namespace("nvim.multicursor.cursor")
local visual_ns = vim.api.nvim_create_namespace("nvim.multicursor.visual")

---@param cursors CursorMeta[]
local function apply_rotation(cursors, primary_placed, distance)
  -- Applies rotations in reverse buffer order, so previous cursors don't
  -- invalidate the ranges of later cursors
  for i = #cursors, 1, -1 do
    local cursor = cursors[i]
    local range = cursor.range
    local next_cursor = cursors[(i - distance - 1) % #cursors + 1]
    vim.api.nvim_buf_set_text(0, range[1], range[2], range[3], range[4], next_cursor.text)

    local pos
    if next_cursor.cursor_offset < next_cursor.start_offset or next_cursor.cursor_offset > next_cursor.end_offset then
      -- next cursor is outside of its range, ignore its offset
      pos = vim.pos.offset(0, cursor.start_offset)
    else
      pos = vim.pos.offset(0, cursor.start_offset + next_cursor.cursor_offset - next_cursor.start_offset)
    end

    -- Preserve whether there was a multicursor underneath the primary
    if not cursor.primary or primary_placed then
      vim.api.nvim_buf_set_extmark(0, ns, pos:to_extmark())
    end
    if cursor.primary then
      vim.api.nvim_win_set_cursor(0, pos:to_cursor())
    end
  end
end

local function rotate_normal(forward, motion, info)
  if vim.v.cascading then
    return
  end
  motion = motion or ""
  local primary_pos = info and info.pos or vim.pos.cursor(0)
  local normal_extmarks = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1)
  if #normal_extmarks == 0 then
    return
  end

  vim.async.run(function()
    -- on dot repeat, reuse the cached info. otherwise, get the motion keys
    -- via a CmdAtom
    if not info then
      info = {}
      info.count = vim.v.count1
      vim.async.await(function(finish)
        -- dummy operatorfunc
        vim.o.operatorfunc = function(op_type)
          vim.api.nvim_win_set_cursor(0, primary_pos:to_cursor())
          info.optype = op_type
        end

        vim.api.nvim_create_autocmd("CmdAtom", {
          once = true,
          callback = function(ev)
            info.keys = ev.data.keys
            finish()
          end,
        })

        -- TODO: escape motion
        vim.api.nvim_feedkeys("g@" .. motion, "ni", true)
      end)
    end

    ---@type CursorMeta[]
    local cursors = {}
    local primary_placed = false
    local primary_start = vim.api.nvim_buf_get_mark(0, "[")
    local primary_end = vim.api.nvim_buf_get_mark(0, "]")
    local distance = (forward and 1 or -1) * info.count

    -- await all the operators finishing, so the `cursors` table is fully
    -- populated. by queueing all the operator calls eagerly with
    -- nvim_feedkeys, the cursors are placed in a single visual refresh!
    vim.async.await(function(finish)
      ---@type vim.Pos[]
      local cursor_positions = {}
      local op_index = 1

      vim.o.operatorfunc = function()
        local curpos = cursor_positions[op_index]
        local range_start = vim.api.nvim_buf_get_mark(0, "[")
        local range_end = vim.api.nvim_buf_get_mark(0, "]")
        if info.optype == "line" then
          range_start[2] = 0
          range_end[2] = #vim.fn.getline(range_end[1]) - 1
        end
        local range = vim.range.mark(0, range_start[1], range_start[2], range_end[1], range_end[2])

        ---@type CursorMeta
        local cursor = {
          range = range,
          text = vim.api.nvim_buf_get_text(0, range:to_extmark()),
          start_offset = vim.pos.cursor(0, range_start):to_offset(),
          end_offset = vim.pos.cursor(0, range_end):to_offset(),
          cursor_offset = curpos:to_offset(),
        }

        if curpos == primary_pos then
          cursor.primary = true
          primary_placed = true
        end

        cursors[op_index] = cursor
        op_index = op_index + 1
        if op_index > #normal_extmarks then
          finish()
        end
      end

      -- since we don't have access to each cursor's marks, emit a faux-cascade
      -- ourselves
      for i, mark in ipairs(normal_extmarks) do
        local start_pos = vim.pos.extmark(0, mark[2], mark[3])
        vim.api.nvim_win_set_cursor(0, start_pos:to_cursor())
        cursor_positions[i] = start_pos
        vim.api.nvim_feedkeys(info.keys, "nx", false)
      end
    end)

    -- if there's not already a multicursor under the primary, insert it to the
    -- sorted list of cursors
    if not primary_placed then
      if info.optype == "line" then
        primary_start[2] = 0
        primary_end[2] = #vim.fn.getline(primary_end[1]) - 1
      end
      local range = vim.range.mark(0, primary_start[1], primary_start[2], primary_end[1], primary_end[2])

      ---@type CursorMeta
      local primary = {
        range = range,
        text = vim.api.nvim_buf_get_text(0, range:to_extmark()),
        start_offset = vim.pos.cursor(0, primary_start):to_offset(),
        end_offset = vim.pos.cursor(0, primary_end):to_offset(),
        cursor_offset = primary_pos:to_offset(),
        primary = true,
      }

      local index = vim.list.bisect(cursors, primary, {
        ---@param cursor CursorMeta
        key = function(cursor)
          return cursor.cursor_offset
        end,
      })
      table.insert(cursors, index, primary)
    end

    vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
    apply_rotation(cursors, primary_placed, distance)

    -- on dot repeat, re-call the function, caching the optype and keys
    -- note: qnk won't dot repeat properly, as all multicursors are moved
    -- before the state of each cursor can be saved
    vim.o.operatorfunc = function()
      if vim.v.cascading then
        return
      end
      info.pos = vim.pos.cursor(0, vim.b.cursor_before_operator)
      rotate_normal(forward, motion, info)
    end
  end)
end

local function rotate_visual(forward)
  if vim.v.cascading then
    return
  end

  local cursor_extmarks = vim.api.nvim_buf_get_extmarks(0, cursor_ns, 0, -1)
  local visual_extmarks = vim.api.nvim_buf_get_extmarks(0, visual_ns, 0, -1, { details = true })
  if #visual_extmarks == 0 then
    return
  end

  local distance = (forward and 1 or -1) * vim.v.count1
  -- `!` flag is needed to prevent https://github.com/neovim/neovim/issues/42263
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx!", false)
  local primary_start = vim.pos.cursor(0, vim.api.nvim_buf_get_mark(0, "<"))
  local primary_end = vim.pos.cursor(0, vim.api.nvim_buf_get_mark(0, ">"))

  ---@type CursorMeta[]
  local cursors = {}
  local primary_placed = false
  for i, mark in ipairs(visual_extmarks) do
    local cursor_pos = vim.pos.extmark(0, cursor_extmarks[i][2], cursor_extmarks[i][3])
    local range_start = vim.pos.extmark(0, mark[2], mark[3])
    local range_end = vim.pos.extmark(0, mark[4].end_row, mark[4].end_col)
    ---@type vim.Range
    local range = vim.range(range_start, range_end)

    ---@type CursorMeta
    local cursor = {
      range = range,
      text = vim.api.nvim_buf_get_text(0, range:to_extmark()),
      start_offset = range_start:to_offset(),
      end_offset = range_end:to_offset(),
      cursor_offset = cursor_pos:to_offset(),
    }
    if range_start == primary_start then
      cursor.primary = true
      primary_placed = true
    end

    cursors[i] = cursor
  end

  --- if there's not a multicursor underneath the primary, add it to the list
  --- of cursors to be moved. Keeping the list sorted preserves our axioms
  --- about iterating backwards
  if not primary_placed then
    local cursor_pos = vim.pos.cursor(0)
    if vim.fn.visualmode() == "V" then
      primary_end[2] = #vim.fn.getline(primary_end[1]) - 1
    end
    local primary_range = vim.range.mark(0, primary_start[1] + 1, primary_start[2], primary_end[1] + 1, primary_end[2])

    local primary = {
      range = primary_range,
      text = vim.api.nvim_buf_get_text(0, primary_range:to_extmark()),
      start_offset = primary_start:to_offset(),
      end_offset = primary_end:to_offset(),
      cursor_offset = cursor_pos:to_offset(),
      primary = true,
    }

    local index = vim.list.bisect(cursors, primary, {
      ---@param cursor CursorMeta
      key = function(cursor)
        return cursor.cursor_offset
      end,
    })
    table.insert(cursors, index, primary)
  end

  -- delete all existing cursors, then rotate each cursor
  vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
  apply_rotation(cursors, primary_placed, distance)
end

local M = {}
M.forward = {
  normal_operator = function(motion)
    rotate_normal(true, motion)
  end,
  normal_line = function()
    rotate_normal(true, "_")
  end,
  visual_operator = function()
    rotate_visual(true)
  end,
}
M.backward = {
  normal_operator = function(motion)
    rotate_normal(false, motion)
  end,
  normal_line = function()
    rotate_normal(false, "_")
  end,
  visual_operator = function()
    rotate_visual(true)
  end,
}
return M
