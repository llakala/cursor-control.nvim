local M = {}
M.cword = require("cursor-control.cword")
M.follow = require("cursor-control.follow")
M.make_plus_mappings = function()
  require("cursor-control.make_plus_mappings")
end
M.repeat_motion = require("cursor-control.repeat_motion")
M.rotate_forward = require("cursor-control.rotate").forward
M.rotate_backward = require("cursor-control.rotate").backward
return M
