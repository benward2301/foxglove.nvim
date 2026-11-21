local cl = require('foxglove.colorlab')

local SLICES = {
  { 'red', 40 },
  { 'orange', 77.5 },
  { 'yellow', 120 },
  { 'green', 167.5 },
  { 'cyan', 260 },
  { 'blue', 285 },
  { 'magenta', 350 },
}

local M = {}

local function slice_of(hue)
  for _, bound in ipairs(SLICES) do
    if hue < bound[2] then
      return bound[1]
    end
  end
  return 'red'
end

function M.icon_color(color, palette)
  if cl.chroma(color) < 0.04 then
    return cl.lightness(color) >= 70 and palette.text1 or palette.subtext0
  end
  return palette[slice_of(cl.hue(color)) .. '1']
end

return M
