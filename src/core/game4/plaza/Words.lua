-- src/wifi_plaza/wifi_plaza_room.c:578, the messages and lists over the room.
local Words = {}
local PLAZA = 777
local ROWS = 6

function Words:text(id, values)
  if type(id) ~= "table" then id = {PLAZA, id} end
  return (self.game.dialogue:message(id[1], id[2], values, true) or "")
end
function Words:line(id, values) return (self:text(id, values):gsub("[\r\n\f ]+$", "")) end

function Words:beat()
  self:wait()
  local key, tap = self.key, self.tap
  self.key, self.tap = nil, nil
  if key == "select" and not self:dual() then
    self.view = 3-self.view
    return
  end
  if tap and (self:dual() or self.view ~= 1) then tap = nil end
  return key, tap
end

-- "\r" waits and begins again, "\f" waits and moves up by a line.
function Words:say(id, values, still)
  local text = self:text(id, values)
  local kept = ""
  while text ~= "" do
    local at = text:find("[\r\f]")
    local page, stop = text:sub(1, (at or #text+1)-1), at and text:sub(at, at)
    text = at and text:sub(at+1) or ""
    self.words, self.shown = {text=kept..page}, still and #page or #kept
    while self.shown < #self.words.text do
      local key, tap = self:beat()
      self.shown = (key == "z" or key == "x" or tap) and #self.words.text or self.shown+1
    end
    if stop then
      self.words.waits = true
      local key, tap
      repeat key, tap = self:beat() until key == "z" or key == "x" or tap
      self.words.waits = nil
      self:effect("select")
      kept = stop == "\f" and (self.words.text:match("([^\n]*)$").."\n") or ""
    end
  end
end

function Words:tell(id, values)
  self:say(id, values)
  self:hush()
end

-- rows are lines of text. Answers the number of the one that was picked, or
-- last for B.
function Words:pick(rows, opts)
  opts = opts or {}
  local width = 0
  for _, row in ipairs(rows) do width = math.max(width, self.kit.ui.normal:width(row)) end
  local most = math.min(ROWS, #rows)
  local list = {at=opts.at or 1, top=0, rows=rows, most=most, w=8*math.ceil((width+20)/8)}
  list.x, list.y = 248-list.w, 136-16*most
  self.list = list
  local picked
  repeat
    local key, tap = self:beat()
    if key == "up" or key == "down" then
      local at = list.at+(key == "up" and -1 or 1)
      if #rows <= most then at = (at-1)%#rows+1 end
      if rows[at] and at ~= list.at then
        list.at = at
        list.top = math.max(math.min(list.top, at-1), at-most)
        self:effect("select")
      end
    elseif key == "z" then picked = list.at
    elseif key == "x" then picked = opts.cancel or #rows
    elseif tap and tap[1] >= list.x and tap[2] >= list.y and tap[2] < list.y+16*most then
      picked = list.top+math.floor((tap[2]-list.y)/16)+1
    end
    if opts.watch and opts.watch() then break end
  until picked
  if picked then self:effect("select") end
  self.list = nil
  return picked
end

function Words:ask(no) return self:pick({self:line(67), self:line(66)}, {at=no and 2 or 1, cancel=2}) == 1 end

function Words:lists()
  local list = self.list
  if not list then return end
  self.game.hud:window(list.x, list.y, list.w, 16*list.most)
  for i = 1, list.most do
    local n = list.top+i
    if n == list.at then self:put("‣", list.x+1, list.y+16*i-16) end
    self:put(list.rows[n], list.x+12, list.y+16*i-16)
  end
  local x, y, foot = list.x+list.w-8, list.y+4, list.y+16*list.most-4
  love.graphics.setColor(.35,.35,.4)
  if list.top > 0 then love.graphics.polygon("fill", x-4, y+4, x+4, y+4, x, y) end
  if list.top+list.most < #list.rows then love.graphics.polygon("fill", x-4, foot-4, x+4, foot-4, x, foot) end
  love.graphics.setColor(1,1,1)
end

return Words
