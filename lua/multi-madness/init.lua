local M = {}
M.cword = require("multi-madness.cword")
M.follow = require("multi-madness.follow")
M.make_plus_mappings = function()
  require("multi-madness.make_plus_mappings")
end
M.repeat_motion = require("multi-madness.repeat_motion")
M.rotate_forward = require("multi-madness.rotate").forward
M.rotate_backward = require("multi-madness.rotate").backward
return M
