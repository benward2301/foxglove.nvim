local devicon_color = require('foxglove.devicons').icon_color

local waiting_for_load, watching, overridden = false, false, false

local function foxglove_active()
  return vim.g.colors_name == require('foxglove._theme').SCHEME
end

local function rerender()
  vim.schedule(function()
    if foxglove_active() then
      require('foxglove._theme').rerender()
    end
  end)
end

local function rerender_when_loaded()
  if waiting_for_load then
    return
  end
  waiting_for_load = true
  vim.api.nvim_create_autocmd('User', {
    pattern = 'LazyLoad',
    callback = function(args)
      if args.data ~= 'nvim-web-devicons' then
        return
      end
      waiting_for_load = false
      rerender()
      return true
    end,
  })
end

local variant_colors = {}

local function colors_by_name(variant)
  if not variant_colors[variant] then
    local ok, sets = pcall(require, 'nvim-web-devicons.' .. variant)
    local colors = {}
    for _, set in pairs(ok and sets or {}) do
      for _, icon in pairs(set) do
        if icon.name and icon.color then colors[icon.name] = icon.color end
      end
    end
    variant_colors[variant] = colors
  end
  return variant_colors[variant]
end

local originals = {}

local function reload_fzf_lua_icons()
  local fzf_icons = package.loaded['fzf-lua.devicons']
  if fzf_icons and fzf_icons.unload then
    pcall(fzf_icons.unload)
  end
end

local function push(devicons, color_of)
  local groups, overrides = {}, {}
  for key, icon in pairs(devicons.get_icons()) do
    originals[key] = originals[key] or icon.color
    local color = icon.name and color_of(icon, key)
    if color then
      groups['DevIcon' .. icon.name] = { fg = color }
      if type(key) == 'string' then
        overrides[key] = vim.tbl_extend('force', icon, { color = color })
      else
        devicons.set_default_icon(icon.icon, color, icon.cterm_color)
      end
    end
  end
  devicons.set_icon(overrides)
  reload_fzf_lua_icons()
  return groups
end

local function restore()
  local devicons = package.loaded['nvim-web-devicons']
  if not overridden or not devicons or foxglove_active() then
    return
  end
  local by_name = colors_by_name(vim.o.background == 'light' and 'icons-light' or 'icons-default')
  push(devicons, function(icon, key)
    return by_name[icon.name] or originals[key]
  end)
end

local function watch()
  if watching then
    return
  end
  watching = true
  vim.api.nvim_create_autocmd('OptionSet', {
    pattern = 'background',
    callback = function()
      rerender()
      vim.schedule(restore)
    end,
  })
  vim.api.nvim_create_autocmd('ColorScheme', {
    callback = function()
      vim.schedule(restore)
    end,
  })
end

return function(palette)
  local devicons = package.loaded['nvim-web-devicons']
  if not devicons then
    rerender_when_loaded()
    return nil
  end
  watch()

  local by_name, palette_colors = colors_by_name('icons-default'), {}
  overridden = true
  return push(devicons, function(icon, key)
    local color = by_name[icon.name] or originals[key]
    if color then
      palette_colors[color] = palette_colors[color] or devicon_color(color, palette)
      return palette_colors[color]
    end
  end)
end
