local M = {}

local palette_registry = require('foxglove._palette')
local syntax_style_registry = require('foxglove._syntax_style')
local theme = require('foxglove._theme')
local editor = require('foxglove._editor')

M.config = {}

M.shell_script = vim.fn.stdpath('data') .. '/foxglove.sh'

function M.setup(opts)
  M.config = opts or {}
  if vim.g.colors_name ~= theme.SCHEME then
    return
  end
  local ok, err = pcall(theme.rerender)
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

local source = debug.getinfo(1, 'S').source:sub(2)
local HERE = source:match('^(.*/lua/foxglove)/init%.lua$')
if not HERE then
  error('foxglove: cannot resolve plugin root from ' .. source)
end

local function source_bundled(dir, registry)
  local at = HERE .. '/' .. dir
  local ok, entries = pcall(vim.fn.readdir, at)
  for _, entry in ipairs(ok and entries or {}) do
    local name = entry:match('^(.+)%.lua$')
    if name then
      registry.source(name, at .. '/' .. entry)
    end
  end
end

source_bundled('palette', palette_registry)
source_bundled('syntax_style', syntax_style_registry)
editor.load_integrations(HERE .. '/integrations')

return M
