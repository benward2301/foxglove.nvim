local groups_lib = require('foxglove._groups')

local registry = require('foxglove._registry')('syntax style', function(syntax_style)
  if type(syntax_style.groups) ~= 'function' then
    error(("foxglove: syntax style '%s' must have a groups function"):format(syntax_style.name), 0)
  end
end)

registry.default = 'foxglove'

local function normalize(who, groups)
  return groups_lib.normalize(groups, function(group, got)
    vim.notify(("foxglove: %s gave group '%s' a %s, wanted a highlight")
      :format(who, group, got), vim.log.levels.WARN)
  end)
end

function registry.instantiate(name, palette)
  local syntax_style = vim.deepcopy(registry.resolve(name))
  syntax_style.groups = normalize(("syntax style '%s'"):format(syntax_style.name),
    syntax_style.groups(palette))
  return syntax_style
end

return registry
