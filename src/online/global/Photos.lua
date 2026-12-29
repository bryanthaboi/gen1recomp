local Videos = require("src.online.global.Videos")

-- Pictures that players show each other: "dressup" and "boxes" of HeartGold,
-- "musicals" of Black. A list has all there is of each.
local Photos = setmetatable({}, { __index = Videos })
Photos.__index = Photos

local FEMALE_SPRITE = 97
local MOST = 30

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function list(value, low, high)
  return type(value) == "table" and #value >= low and #value <= high
end

local function dyed(self, raw, id)
  if type(raw) ~= "table" then return nil end
  local out = self:look({ species = raw[id], form = raw.form })
  if not out or not (raw.gender == nil or whole(raw.gender, 0, 2))
      or not (raw.shiny == nil or type(raw.shiny) == "boolean") then
    return nil
  end
  return { [id] = out.species, form = out.form, gender = raw.gender, shiny = raw.shiny or nil }
end

local kinds = {}

kinds.dressup = {
  holds = "photo",
  read = function(self, raw)
    local out = dyed(self, raw, "species")
    if not out or not whole(raw.x, -256, 512) or not whole(raw.y, -256, 512) or not whole(raw.backdrop, 0, 17)
        or not whole(raw.word, 0, 65535) or not list(raw.items, 0, 10) or not whole(raw.rank, 0, #raw.items) then
      return nil
    end
    out.x, out.y, out.backdrop, out.word, out.rank, out.items = raw.x, raw.y, raw.backdrop, raw.word, raw.rank, {}
    for i, one in ipairs(raw.items) do
      if type(one) ~= "table" or not whole(one.id, 0, 99) or not whole(one.x, -256, 512)
          or not whole(one.y, -256, 512) then
        return nil
      end
      out.items[i] = { id = one.id, x = one.x, y = one.y }
    end
    return out
  end,
}

kinds.boxes = {
  holds = "box",
  read = function(self, raw)
    if type(raw) ~= "table" or not whole(raw.category, 0, 5) or not whole(raw.wallpaper, 0, 23)
        or not list(raw.mons, 1, 30) or not (raw.name == nil or Videos.named(raw.name)) then
      return nil
    end
    local out, taken = { category = raw.category, wallpaper = raw.wallpaper, name = raw.name, mons = {} }, {}
    for i, one in ipairs(raw.mons) do
      local mon = dyed(self, one, "species")
      if not mon or not whole(one.slot, 1, 30) or taken[one.slot] then return nil end
      taken[one.slot] = true
      mon.slot, mon.egg = one.slot, one.egg == true or nil
      out.mons[i] = mon
    end
    return out
  end,
}

kinds.musicals = {
  holds = "photo",
  read = function(self, raw)
    if type(raw) ~= "table" or not whole(raw.show, 1, 4) or not whole(raw.year, 2000, 2099)
        or not whole(raw.month, 1, 12) or not whole(raw.day, 1, 31) or not list(raw.cast, 4, 4) then
      return nil
    end
    local out = { show = raw.show, year = raw.year, month = raw.month, day = raw.day, cast = {} }
    for i, one in ipairs(raw.cast) do
      local actor = dyed(self, one, "id")
      if not actor or type(one.top) ~= "boolean" or not list(one.worn, 0, 9) then return nil end
      actor.top, actor.worn = one.top, {}
      local used = {}
      for at, own in ipairs(one.worn) do
        if type(own) ~= "table" or not whole(own.slot, 0, 8) or not whole(own.id, 0, 99) or used[own.slot]
            or not (own.angle == nil or whole(own.angle, -2730, 2730)) then
          return nil
        end
        used[own.slot] = true
        actor.worn[at] = { slot = own.slot, id = own.id, angle = own.angle }
      end
      out.cast[i] = actor
    end
    return out
  end,
}

function Photos.new(terminal, gen, game, board)
  local self = Videos.new(terminal, gen, game)
  self.board, self.what = board, kinds[board]
  return setmetatable(self, Photos)
end

function Photos:row(raw)
  local head = type(raw) == "table" and raw.head
  local by = type(raw) == "table" and raw.trainer
  if type(head) ~= "table" or type(by) ~= "table" or not Videos.named(by.name) then return nil end
  local holds = self.what.holds
  local made = self.what.read(self, head[holds])
  if not made then return nil end
  return { name = by.name, sprite = by.gender == 1 and FEMALE_SPRITE or 0, gender = by.gender == 1 and "girl" or "boy",
    profile = self:profile(head.profile), [holds] = made }
end

-- True, or nil and a reason.
function Photos:send(thing, card)
  local holds = self.what.holds
  local made = self.what.read(self, thing)
  if not made then return nil, "corrupted" end
  local data, why = self:ask(self.board .. "/send", { data = { [holds] = made, profile = card } })
  if data then return true end
  return nil, why
end

function Photos:list(query)
  local data, why = self:ask(self.board .. "/list", query)
  if not data then return nil, why end
  local out = {}
  for _, raw in ipairs(type(data) == "table" and type(data.results) == "table" and data.results or {}) do
    if #out < MOST then out[#out + 1] = self:row(raw) end
  end
  return out
end

return Photos
