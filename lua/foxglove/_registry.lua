
return function(kind, validate)
  local M = {}

  local entries = {}

  local sources = {}

  local function checked(entry)
    if type(entry) ~= 'table' or type(entry.name) ~= 'string' then
      error('foxglove: a ' .. kind .. ' must have a name', 0)
    end
    local ok, copy = pcall(vim.deepcopy, entry)
    if not ok then
      error(("foxglove: %s '%s' can't be copied: %s")
        :format(kind, entry.name, (tostring(copy):gsub('^.-:%d+: ', ''))), 0)
    end
    if validate then
      validate(copy)
    end
    return copy
  end

  function M.register(entry)
    if type(entry) ~= 'table' then
      error(('foxglove: a %s must be a table, got a %s'):format(kind, type(entry)), 0)
    end
    if next(entry) == nil then
      return
    end
    local batch = type(entry[1]) == 'table' and entry or { entry }
    local copies = {}
    for i, one in ipairs(batch) do
      copies[i] = checked(one)
    end
    for _, copy in ipairs(copies) do
      entries[copy.name] = copy
      sources[copy.name] = nil
    end
  end

  function M.source(name, path)
    if not entries[name] then
      sources[name] = path
    end
  end

  local function load(name)
    local path = sources[name]
    sources[name] = nil
    local ok, err = pcall(function()
      local one = dofile(path)
      if type(one) ~= 'table' or one.name ~= name then
        error(("wanted a table named '%s'"):format(name), 0)
      end
      M.register(one)
    end)
    if not ok then
      error(("foxglove: %s did not load: %s"):format(path, tostring(err)), 0)
    end
  end

  function M.list()
    local names = {}
    for name in pairs(entries) do
      names[#names + 1] = name
    end
    for name in pairs(sources) do
      names[#names + 1] = name
    end
    table.sort(names)
    return names
  end

  function M.resolve(name)
    if type(name) ~= 'string' then
      error(('foxglove: wanted the name of a %s, got a %s'):format(kind, type(name)), 0)
    end
    if sources[name] then
      load(name)
    end
    local entry = entries[name]
    if not entry then
      error(('foxglove: no %s named %s'):format(kind, name), 0)
    end
    return entry
  end

  return M
end
