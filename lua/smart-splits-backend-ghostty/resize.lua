---@module 'smart-splits.backend'

local ghostty = require('smart-splits-backend-ghostty.ghostty')
local rex = require('smart-splits-backend-ghostty.rex')

local M = {}

---@param direction SmartSplitsDirection
---@param opts? SmartSplitsBackendResizeOpts
---@return boolean
function M.resize(direction, opts)
  opts = opts or {}
  if rex.in_terminal() then
    return rex.resize(direction, opts.amount)
  end
  return ghostty.resize(direction, opts.amount)
end

return M
