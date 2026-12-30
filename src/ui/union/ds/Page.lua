local Page = {}
Page.__index = Page
Page.opaque = true
Page.ROWS = 10
Page.ROW = 16

Page.INFO, Page.MENU = 112, 96

local function groups(skin, lines, width)
  local out = {}
  for _, line in ipairs(lines or {}) do out[#out + 1] = skin:lines(line, width) end
  return out
end

local function wrapped(skin, lines, width)
  local out = {}
  for _, g in ipairs(groups(skin, lines, width)) do
    for _, part in ipairs(g) do out[#out + 1] = part end
  end
  return out
end

function Page.open(ui, kind, model, onDone)
  return ui:push(setmetatable({ kind = kind, model = model, onDone = onDone }, Page))
end

function Page:frames()
  if self.ui.game.dualScreen then
    return { x = 16, y = 16, w = 224, h = 160 }, { x = 16, y = 16, w = 224, h = 160 }
  end
  return { x = 16, y = 16, w = Page.INFO, h = 160 }, { x = Page.INFO + 32, y = 16, w = Page.MENU, h = 160 }
end

function Page:layout()
  local pg, skin, model = self.model:page(), self.ui.skin, self.model
  local width, room = self:frames().w, Page.ROWS - 1
  local out = { page = pg, items = pg.items or {}, cursor = pg.cursor or 1, lines = {} }
  if self.kind == "battle" and not pg.pager then
    out.lines = model.fitGroups(groups(skin, pg.lines, width), groups(skin, pg.info, width), room,
      { notice = pg.notice, keepBody = pg.keepBody })
  else
    local body = wrapped(skin, pg.lines, width)
    if self.kind == "trade" then
      for _, line in ipairs(wrapped(skin, pg.info, width)) do body[#body + 1] = line end
    end
    local last = math.max(0, #body - room)
    local first = math.min(pg.scroll or 0, last)
    if self.kind == "trade" and (pg.scroll or 0) > last then model.scroll = last end
    for i = first + 1, math.min(#body, first + room) do out.lines[#out.lines + 1] = body[i] end
    out.first, out.room, out.more = first, room, first < last
  end
  out.visible = math.min(#out.items, Page.ROWS)
  out.scroll = math.max(0, out.cursor - out.visible)
  return out
end

function Page:finish()
  if self.closed then return end
  self.closed = true
  self.ui:remove(self)
  if self.onDone then self.onDone() end
end

function Page:update(dt)
  self.model:poll(dt)
  if self.model.done then self:finish() end
end

function Page:key(key)
  if self.kind == "battle" and (key == "left" or key == "right") then return end
  if key == "l" or key == "r" or key == "select" then return end
  self.ui.skin:sfx(key == "b" and "cancel" or "select")
  if self.kind == "trade" and key == "a" then
    local L = self:layout()
    if L.more then
      self.model.scroll = L.first + L.room
      return
    end
  end
  self.model:input(key)
  if self.model.done then self:finish() end
end

function Page:pointer(x, y, screen)
  local L = self:layout()
  local info, menu = self:frames()
  local dual = self.ui.game.dualScreen
  if (not dual or screen == 2) and L.visible > 0 and self.ui.hit(x, y, menu.x - 8, menu.y, menu.w + 16, menu.h) then
    if L.more and self.kind == "trade" then return self:key("a") end
    local at = L.scroll + math.floor((y - menu.y) / Page.ROW) + 1
    if at > #L.items then return end
    self.model.cursor = at
    return self:key("a")
  end
  if (not dual or screen == 1) and (L.more or L.page.pager)
      and self.ui.hit(x, y, info.x - 8, info.y - 8, info.w + 16, info.h + 16) then
    if self.kind == "battle" and L.more then
      for _ = 1, L.room do self.model:input("down") end
      return
    end
    self:key("a")
  end
end

function Page:drawInfo(L, box)
  local skin = self.ui.skin
  skin:window(box.x, box.y, box.w, box.h)
  skin:text(L.page.title or "", box.x, box.y, { color = "title", maxWidth = box.w })
  for i, line in ipairs(L.lines) do skin:text(line, box.x, box.y + i * Page.ROW) end
  if L.more then skin:more(box.x + box.w - 4, box.y + box.h + 1) end
end

function Page:drawItems(L, box)
  local skin = self.ui.skin
  if L.visible == 0 then return end
  skin:window(box.x, box.y, box.w, box.h)
  for row = 1, L.visible do
    local item = L.items[L.scroll + row]
    if item then
      skin:text(item.label or "", box.x + 12, box.y + (row - 1) * Page.ROW,
        { color = item.disabled and "dim" or item.chosen and "chosen" or nil, maxWidth = box.w - 12 })
    end
  end
  skin:cursor(box.x, box.y + (L.cursor - L.scroll - 1) * Page.ROW)
  if L.scroll > 0 then skin:more(box.x + box.w - 4, box.y - 3, true) end
  if L.scroll + L.visible < #L.items then skin:more(box.x + box.w - 4, box.y + box.h + 1) end
end

function Page:draw(screen)
  local L = self:layout()
  local info, menu = self:frames()
  self.ui.skin:background()
  if screen ~= 2 then self:drawInfo(L, info) end
  if screen ~= 1 then self:drawItems(L, menu) end
end

return Page
