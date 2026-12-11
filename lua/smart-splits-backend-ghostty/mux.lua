-- The adapter smart-splits v2 loads as `smart-splits.mux.ghostty`; v2.setup()
-- registers it under that name. v3 uses init.lua instead.
local backend = require('smart-splits-backend-ghostty')
local ghostty = require('smart-splits-backend-ghostty.ghostty')
local rex = require('smart-splits-backend-ghostty.rex')
local M = {
  type = 'ghostty',
  is_in_session = backend.detect,
  current_pane_id = function()
    if rex.in_terminal() then
      return rex.focused_block_id()
    end
    return ghostty.focused_terminal_id()
  end,
  next_pane = backend.move,
  resize_pane = function(direction, amount)
    if rex.in_terminal() then
      return rex.resize(direction, amount)
    end
    return ghostty.resize(direction, amount)
  end,
  split_pane = function(direction)
    if rex.in_terminal() then
      return rex.split(direction)
    end
    return ghostty.split(direction)
  end,
  -- Preserve the helpers exposed by the original module.
  attach = ghostty.attach,
  perform = ghostty.perform,
}

function M.current_pane_at_edge()
  return false
end

function M.current_pane_is_zoomed()
  return rex.in_terminal() and rex.is_zoomed()
end

function M.update_mux_layout_details() end

return M
