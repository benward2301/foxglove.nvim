
local palette_registry = require('foxglove._palette')
local syntax_style_registry = require('foxglove._syntax_style')
local state = require('foxglove._state')
local derive_lib = require('foxglove._derive')
local derive = derive_lib.derive
local cl = require('foxglove.colorlab')
local build = require('foxglove._highlights')
local hook = require('foxglove._hook')
local editor = require('foxglove._editor')

local M = {}

M.SCHEME = 'foxglove'

M.current = nil

M.palette = nil

M.syntax_style = nil

M.shown = nil

M.groups = nil

M.resolved = nil

local DEFAULT = { palette = palette_registry.default, syntax_style = syntax_style_registry.default }

local overrides = {}

local pending

local shell_pending = false

local carried_over, switch_through_colorscheme, as_foxglove_error, compose, show
local render_composed, take_over, settle, write_shell, carry_extras, announce_render
local announce_theme_change
local override_highlight, overridden_highlights, pre_render

local function pick(want_half, from_half, default)
  return want_half or from_half or default
end

function M.resolve(want)
  local from = M.current or carried_over()
  want = want or {}
  local out = {
    palette = pick(want.palette, from.palette, DEFAULT.palette),
    syntax_style = pick(want.syntax_style, from.syntax_style, DEFAULT.syntax_style),
  }
  palette_registry.resolve(out.palette)
  syntax_style_registry.resolve(out.syntax_style)
  return out
end

function M.render(want)
  return show(M.resolve(want), want and want.preview or false, false)
end

function M.rerender()
  if M.shown then
    return M.render(M.shown)
  end
end

function M.switch(want)
  local ok, result = pcall(switch_through_colorscheme, want)
  if not ok then
    error(as_foxglove_error(result), 0)
  end
  return result
end

function M.enter_colorscheme(want)
  local stashed = pending
  pending = nil
  return show(M.resolve(want or stashed), false, true)
end

function M.highlight(group, fn)
  overrides[group] = fn
  if not M.palette then
    return
  end
  local hl = fn and override_highlight(group, fn, M.palette, M.syntax_style)
  if hl then
    editor.define_group(group, hl)
  end
  M.resolved[group] = hl or M.groups[group]
  if M.current and not M.shown.preview then
    write_shell()
  end
end

local function foxglove()
  return require('foxglove')
end

function carried_over()
  local left = state.remembered() or {}
  local out = {}
  for half, registry in pairs { palette = palette_registry, syntax_style = syntax_style_registry } do
    local name = left[half]
    if name and pcall(registry.resolve, name) then
      out[half] = name
    end
  end
  return out
end

function switch_through_colorscheme(want)
  pending = M.resolve(want)
  local ok, err = pcall(vim.cmd.colorscheme, M.SCHEME)
  pending = nil
  if not ok then
    error(err, 0)
  end
  return M.palette
end

function as_foxglove_error(err)
  local line = tostring(err):match('^[^\n]*')
  if not line:find('foxglove: ', 1, true) then
    return 'foxglove: ' .. line
  end
  return (line:gsub('^.-foxglove: ', 'foxglove: '))
end

function override_highlight(group, fn, palette, syntax_style)
  return hook(("highlight '%s'"):format(group), fn, nil, palette, syntax_style)
end

function overridden_highlights(palette, syntax_style)
  local out = {}
  for group, fn in pairs(overrides) do
    out[group] = override_highlight(group, fn, palette, syntax_style)
  end
  return out
end

function compose(target)
  local config = foxglove().config

  local raw = palette_registry.resolve(target.palette)
  raw = hook('pre_palette', config.pre_palette, raw, raw)

  local palette = carry_extras(raw, derive(raw))
  palette = hook('post_palette', config.post_palette, palette, palette)

  local syntax_style = syntax_style_registry.instantiate(target.syntax_style, palette)

  return { palette = palette, syntax_style = syntax_style, groups = build(palette, syntax_style) }
end

local SLOTS = { name = true }
for _, slot in ipairs(derive_lib.slots) do SLOTS[slot] = true end

function carry_extras(raw, palette)
  local keys = {}
  for key in pairs(raw) do
    if not SLOTS[key] then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, key in ipairs(keys) do
    if palette[key] ~= nil then
      vim.notify(("foxglove: palette '%s' key '%s' clashes with a derived colour")
        :format(tostring(raw.name), tostring(key)), vim.log.levels.WARN)
    else
      palette[key] = cl.hex(raw[key]) or raw[key]
    end
  end
  return palette
end

function show(target, preview, clear)
  local palette = render_composed(compose(target), preview, clear)
  M.shown = { palette = target.palette, syntax_style = target.syntax_style, preview = preview }
  if not preview then
    settle(target)
  end
  announce_render(target)
  return palette
end

function take_over(palette, clear)
  if clear or vim.g.colors_name ~= M.SCHEME then
    vim.cmd('highlight clear')
    if vim.fn.exists('syntax_on') == 1 then
      vim.cmd('syntax reset')
    end
  end
  local background = palette.dark and 'dark' or 'light'
  if vim.o.background ~= background then
    vim.g.colors_name = nil
    vim.o.background = background
  end
  vim.g.colors_name = M.SCHEME
end

function pre_render(palette, syntax_style)
  hook('pre_render', foxglove().config.pre_render, nil, palette, syntax_style)
end

function render_composed(composed, preview, clear)
  M.palette, M.syntax_style, M.groups = composed.palette, composed.syntax_style, composed.groups
  take_over(composed.palette, clear)
  pre_render(composed.palette, composed.syntax_style)
  editor.render(composed.palette, composed.groups, preview)
  local overridden = overridden_highlights(composed.palette, composed.syntax_style)
  for group, hl in pairs(overridden) do
    editor.define_group(group, hl)
  end
  M.resolved = vim.tbl_extend('force', {}, composed.groups, overridden)
  return composed.palette
end

function settle(target)
  local previous = M.current
  M.current = target

  write_shell(true)

  local record = { palette = target.palette, syntax_style = target.syntax_style }

  local left = state.remembered()
  if not left or left.palette ~= record.palette or left.syntax_style ~= record.syntax_style then
    local state_ok, state_err = pcall(state.remember, record)
    if not state_ok then
      vim.notify('foxglove: could not write ' .. state.dir .. ': ' .. tostring(state_err),
        vim.log.levels.WARN)
    end
  end

  if not previous or previous.palette ~= target.palette or previous.syntax_style ~= target.syntax_style then
    announce_theme_change(target, previous)
  end
end

local function flush_shell()
  if not shell_pending then
    return
  end
  shell_pending = false
  if M.shown and M.shown.preview then
    return
  end
  local script = foxglove().shell_script
  local ok, err = pcall(require('foxglove._shell').write, script)
  if not ok then
    vim.notify('foxglove: could not write ' .. script .. ': ' .. tostring(err), vim.log.levels.WARN)
  end
end

vim.api.nvim_create_autocmd('VimLeavePre', { callback = flush_shell })

function write_shell(now)
  if now then
    shell_pending = true
    return flush_shell()
  end
  if shell_pending then
    return
  end
  shell_pending = true
  vim.schedule(flush_shell)
end

function announce_render(target)
  vim.api.nvim_exec_autocmds('User', {
    pattern = 'FoxgloveRendered',
    modeline = false,
    data = { theme = target },
  })
end

function announce_theme_change(target, previous)
  vim.api.nvim_exec_autocmds('User', {
    pattern = 'FoxgloveThemeChanged',
    modeline = false,
    data = { theme = target, previous = previous },
  })
end

return M
