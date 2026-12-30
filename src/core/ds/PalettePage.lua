local PaletteScreen = require("src.ui.PaletteScreen")
local Palette = require("src.render.Palette")
local Strings = require("src.core.Strings")
local Colors = require("src.core.ds.Colors")
local Page = {}
Page.__index = Page
local COLS, ROWS = 5, 4
local LEFT, TOP, CELL_W, CELL_H = 8, 24, 48, 30

function Page.new(host, gen, changed)
  local opts = host.options
  local function set(id)
    Colors.set(opts, id, gen)
    changed()
    host:writeOptions()
  end
  local self = setmetatable({game=host, name=Strings("COLORS")}, Page)
  self.picker = PaletteScreen.new(host, {
    palette=Palette, modes=Colors.modes(gen),
    get=function() return Colors.get(opts, gen) end, set=set,
    getMode=function() return Colors.get(opts, gen) end, setMode=set,
  })
  self:sync()
  return self
end

function Page:sync()
  local p = self.picker
  local items = p:items()
  self.grid, self.index = p:isGrid(), p.index
  self.title = p.view == "root" and self.name or p:title()
  self.footer = nil
  if self.grid then
    self.items = items
    local item = items[p.index]
    if item then self.footer = PaletteScreen.sanitize(item.name or item[1]) end
    return
  end
  self.items = {}
  for i, row in ipairs(items) do
    local right = ""
    if row.folder then right = tostring(#(row.group and row.group.palettes or Palette.MONO_COLOURS))
    elseif row.mode == p.getMode() then right = Strings("ON") end
    self.items[i] = {label=Strings(row.label), right=right}
  end
end

function Page:update()
  local p, input = self.picker, self.game.input
  local before, total = self.index, #self.items
  p.index = before
  p:update()
  if p.index == 0 then
    p.index = input:wasPressed("left") and math.max(1, before - 1) or total + 1
    p:clampScroll(total, total + 1, p:isGrid() and COLS * ROWS or 12)
  end
  self:sync()
end

function Page:atEnd()
  return self.picker.scroll + COLS * ROWS >= #self.items
end

function Page:more()
  local p, size = self.picker, COLS * ROWS
  p.scroll = self:atEnd() and 0 or p.scroll + size
  p.index = p.scroll + 1
  self:sync()
end
function Page:at(x, y)
  local col, row = math.floor((x - LEFT) / CELL_W), math.floor((y - TOP) / CELL_H)
  if col < 0 or col >= COLS or row < 0 or row >= ROWS then return end
  local i = self.picker.scroll + row * COLS + col + 1
  return self.items[i] and i
end

function Page:drawGrid()
  local g, p = love.graphics, self.picker
  Colors.keepRaw()
  g.push("all")
  g.setLineWidth(1)
  g.setLineStyle("rough")
  local chosen = p.get()
  for slot = 0, COLS * ROWS - 1 do
    local i = p.scroll + slot + 1
    local item = self.items[i]
    if not item then break end
    local x, y = LEFT + slot % COLS * CELL_W + 4, TOP + math.floor(slot / COLS) * CELL_H + 4
    local id = p:idAt(i)
    local ramp = Palette.ramp(id)
    if i == self.index then
      g.setColor(1, 1, 1); g.rectangle("fill", x - 3, y - 3, 46, 28)
      g.setColor(0.9, 0.2, 0.1); g.rectangle("fill", x - 2, y - 2, 44, 26)
    end
    for n = 1, ramp and 4 or 0 do
      g.setColor(ramp[n][1]/255, ramp[n][2]/255, ramp[n][3]/255)
      g.rectangle("fill", x + (n - 1) * 10, y, 10, 22)
    end
    if id == chosen then
      g.setColor(0, 0, 0); g.rectangle("fill", x + 32, y + 14, 6, 6)
      g.setColor(1, 1, 1); g.rectangle("fill", x + 33, y + 15, 4, 4)
    end
  end
  g.pop()
end

return Page
