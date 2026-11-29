local M = {}

local palette_registry = require('foxglove._palette')
local syntax_style_registry = require('foxglove._syntax_style')
local theme = require('foxglove._theme')
local state = require('foxglove._state')
local editor = require('foxglove._editor')

M.config = {}

M.shell_script = vim.fn.stdpath('data') .. '/foxglove.sh'

local half_name

function M.setup(opts)
  M.config = opts or {}
  local want = { palette = half_name('palette'), syntax_style = half_name('syntax_style') }
  if not (want.palette or want.syntax_style or theme.current or state.remembered()) then
    return
  end
  local ok, err = pcall(theme.switch, want)
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

function M.highlight(group, fn)
  theme.highlight(group, fn)
end

function M.palette()
  return vim.deepcopy(theme.palette)
end

function M.syntax_style()
  return vim.deepcopy(theme.syntax_style)
end

function M.register_palette(palette)
  palette_registry.register(palette)
end

function half_name(key)
  local value = M.config[key]
  if value == nil or type(value) == 'string' then
    return value
  end
  vim.notify(('foxglove: %s wants the name of a %s, got a %s'):format(key, key, type(value)),
    vim.log.levels.WARN)
  return nil
end

local source = debug.getinfo(1, 'S').source:sub(2)
local HERE = source:match('^(.*/lua/foxglove)/init%.lua$')
if not HERE then
  error('foxglove: cannot resolve plugin root from ' .. source)
end

local function load_bundled(dir, registry)
  local at = HERE .. '/' .. dir
  local ok, entries = pcall(vim.fn.readdir, at)
  local bundled = {}
  for _, entry in ipairs(ok and entries or {}) do
    if entry:match('%.lua$') then
      local loaded, one = pcall(dofile, at .. '/' .. entry)
      if loaded and type(one) == 'table' then
        bundled[#bundled + 1] = one
      else
        vim.notify(('foxglove: %s/%s did not load: %s'):format(dir, entry, tostring(one)),
          vim.log.levels.WARN)
      end
    end
  end
  registry.register(bundled)
end

load_bundled('palette', palette_registry)
load_bundled('syntax_style', syntax_style_registry)
editor.load_integrations(HERE .. '/integrations')

return M
