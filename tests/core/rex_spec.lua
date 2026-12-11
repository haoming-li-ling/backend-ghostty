local backend = require('smart-splits-backend-ghostty')
local h = require('tests.helpers')

local function rex_session()
  local ghostty = h.mock()
  local state = { available = true, revision = 1, neighbors = {} }
  local editor = 'block:editor'
  vim.env.REX_BLOCK = editor
  local executable = vim.fn.executable
  h.stub(vim.fn, 'executable', function(name)
    if name == 'rex' then
      return state.available and 1 or 0
    end
    return executable(name)
  end)
  local layer = { layout = { block_id = editor, rect = { 0, 0, 1, 1 } } }
  local window = { window_id = 'tab', focused_block_id = editor, layers = { layer } }
  state.window = window
  h.stub(vim, 'system', function(argv)
    assert.are.equal('rex', argv[1])
    assert.are.equal(editor, argv[6])
    assert.are.equal(editor, argv[8])
    local lua = assert(loadfile(argv[9]))
    setfenv(lua, {
      ipairs = ipairs,
      math = math,
      rex = {
        block_id = editor,
        args = vim.json.decode(argv[11]),
        layout = {
          block = function(opts)
            return opts
          end,
        },
        session = {
          view = function()
            return { revision = state.revision, active_window_id = 'tab', windows = { window } }
          end,
          focus_direction = function(opts)
            if state.focus_error then
              return nil, 'transport error'
            end
            local target = state.neighbors[opts.direction] or (opts.wrap and 'block:wrapped')
            if target then
              window.focused_block_id = target
              state.revision = state.revision + 1
            end
            return { revision = state.revision }
          end,
          new_split = function(opts)
            state.split = opts
            if state.split_error then
              return nil, 'pane limit'
            end
            window.focused_block_id = 'block:split'
            return { revision = state.revision + 1 }
          end,
          resize_pane = function(opts)
            state.resize = opts
            return { revision = state.revision + 1 }
          end,
        },
      },
    })
    local result = lua()
    -- A bare true is a successful Rex action with no printed result.
    local stdout = result ~= true and result ~= nil and vim.json.encode(result) or ''
    return {
      wait = function()
        return { code = 0, stdout = stdout }
      end,
    }
  end)
  return state, layer, editor, ghostty
end

describe('Rex integration', function()
  after_each(h.restore)

  it('selects Rex without AppleScript even with TERM_PROGRAM=ghostty', function()
    local state, _, _, ghostty = rex_session()
    ghostty.linux = true
    assert.is_true(backend.detect())
    assert.is_true(backend.activate())
    state.available = false
    ghostty.linux = false
    assert.is_false(backend.detect()) -- No Ghostty fallback in a Rex pane.
    state.available = true
    vim.env.TMUX = 'nested'
    assert.is_false(backend.detect())
    vim.env.TMUX = nil
    backend.setup({ enable = false })
    assert.is_false(backend.detect())
    assert.is_false(backend.move('left', { at_edge = 'split' }))
    assert.is_nil(state.split)
  end)

  it('prefers an existing pane without wrapping or acting from a different pane', function()
    local state, _, editor = rex_session()
    assert.is_false(backend.move('right', { at_edge = 'wrap' }))
    assert.are.equal(editor, state.window.focused_block_id)
    state.neighbors.right = 'block:neighbor'
    assert.is_true(backend.move('right', { at_edge = 'split' }))
    assert.are.equal('block:neighbor', state.window.focused_block_id)
    assert.is_false(backend.move('down', { at_edge = 'split' }))
    assert.is_nil(state.split)
  end)

  it('splits in the requested direction at an edge, not when focus errors', function()
    local state, _, editor = rex_session()
    state.focus_error = true
    assert.is_false(backend.move('up', { at_edge = 'split' }))
    assert.is_nil(state.split)
    state.focus_error, state.split_error = false, true
    assert.is_false(backend.move('up', { at_edge = 'split' }))
    state.split_error = false
    assert.is_true(backend.move('up', { at_edge = 'split' }))
    assert.are.same({
      anchor_id = editor,
      direction = 'vertical',
      side = 'before',
      focus = true,
      layout = { flavor = 'com.superlogical.terminal.shell', options = { cwd = vim.fn.getcwd() } },
    }, state.split)
  end)

  it('resizes the divider on the requested side, even with a nearer divider on the other side', function()
    local state, layer, editor = rex_session()
    layer.layout = {
      rect = { 0, 0, 1, 1 },
      split = {
        direction = 'horizontal',
        ratio = 0.5,
        before = {
          rect = { 0, 0, 0.5, 1 },
          split = {
            direction = 'horizontal',
            ratio = 0.5,
            before = { block_id = 'block:left', rect = { 0, 0, 0.25, 1 } },
            after = { block_id = editor, rect = { 0.25, 0, 0.25, 1 } },
          },
        },
        after = { block_id = 'block:right', rect = { 0.5, 0, 0.5, 1 } },
      },
    }
    assert.is_false(backend.resize('up')) -- No divider on this axis.
    assert.is_nil(state.resize)
    assert.is_true(backend.resize('right', { amount = vim.o.columns / 2 }))
    assert.are.same({
      before_block_id = 'block:left',
      after_block_id = 'block:right',
      direction = 'horizontal',
      ratio = 0.625,
    }, state.resize)
  end)
end)
