local Base64 = require("src.core.Base64")
local Card = require("src.core.game5.CardData")
local BlackCard = {}

-- ARM9 0x020089cc to 0x02008adc, and overlay 10 0x0216f540: the signature, then these.
local NATURE, CHOSEN, MOVING, DATES, SEEN, SHINE = 0x600, 0x602, 0x603, 0x604, 0x624, 0x638
-- ARM9 0x02008554, the trainer's look: 0 to 7 for boys, 8 to 15 for girls.
local CLASS = 0x20
-- Overlay 10 0x0216f576, seconds since 2000 on the console's own clock.
local BEGAN, DEBUT = 0x34, 0x3C
local EPOCH, WORD = 946684800, 4294967296

local function moment(v, at)
  local seconds = v:u32(at) + v:u32(at + 4) * WORD
  if seconds == 0 or seconds >= 3155760000 then return end
  return os.date("!*t", EPOCH + seconds)
end

local function put(v, at, date)
  local days = os.time({ year = date.year, month = date.month, day = date.day, hour = 12 })
    - os.time({ year = 2000, month = 1, day = 1, hour = 12 })
  local seconds = math.floor(days / 86400 + 0.5) * 86400 + (date.hour or 0) * 3600 + (date.min or 0) * 60 + (date.sec or 0)
  v:put32(at, seconds % WORD)
  v:put32(at + 4, math.floor(seconds / WORD))
end

local function minute(date)
  return date and { year = date.year, month = date.month, day = date.day, hour = date.hour, min = date.min } or nil
end

local function stored(v, ctx)
  local trainer, started = ctx.image:chunk("TRAINER"), ctx.image:chunk("STARTED")
  local c = { began = minute(moment(started, BEGAN)), debut = minute(moment(started, DEBUT)), dates = {}, shine = {} }
  local signature = v:sub(0, Card.size)
  if signature:find("[^%z]") then c.signature = Base64.encode(signature) end
  if v:u8(CHOSEN) > 0 and trainer:u8(CLASS) < 16 then c.class = trainer:u8(CLASS) % 8 + 1 end
  local nature = v:u16(NATURE)
  if nature > 0 and nature <= 24 then c.nature = nature end
  c.moving = v:u8(MOVING) > 0 or nil
  local seen = moment(v, SEEN)
  if seen then
    seen.isdst = nil
    c.seen = os.time(seen)
  end
  for id = 1, 8 do
    local at = DATES + (id - 1) * 4
    local date = { year = 2000 + v:u8(at), month = v:u8(at + 1), day = v:u8(at + 2) }
    if Card.valid({ dates = { [id] = date } }) then c.dates[id] = date end
    local shine = v:u16(SHINE + (id - 1) * 2)
    if shine > 0 then c.shine[id] = math.min(Card.most, shine) end
  end
  return c
end

function BlackCard.read(v, _, ctx)
  local c = stored(v, ctx)
  if not next(c.dates) then c.dates = nil end
  if not next(c.shine) then c.shine = nil end
  ctx.services.card = c
end

function BlackCard.write(v, p, ctx)
  local c, was = ctx.services.card, stored(v, ctx)
  local trainer, started = ctx.image:chunk("TRAINER"), ctx.image:chunk("STARTED")
  local debut = Card.debut(p)
  if c and c.began and not ctx.alike(minute(c.began), was.began) then put(started, BEGAN, c.began) end
  if debut and (ctx.image.fresh or c and c.debut) and not ctx.alike(minute(debut), was.debut) then put(started, DEBUT, debut) end
  if not c then return end
  if c.signature ~= was.signature then
    v:fill(0, Card.size)
    if c.signature then v:set(0, Base64.decode(c.signature)) end
  end
  if c.class and c.class ~= was.class then
    trainer:put8(CLASS, (p.gender == "girl" and 8 or 0) + c.class - 1)
    v:put8(CHOSEN, 1)
  end
  if (c.nature or 0) ~= (was.nature or 0) then v:put16(NATURE, c.nature or 0) end
  if c.moving ~= was.moving then v:put8(MOVING, c.moving and 1 or 0) end
  if c.seen and c.seen ~= was.seen then put(v, SEEN, os.date("*t", c.seen)) end
  for id = 1, 8 do
    local date, before = c.dates and c.dates[id], was.dates[id]
    if date and not (before and date.year == before.year and date.month == before.month and date.day == before.day) then
      local at = DATES + (id - 1) * 4
      v:put8(at, date.year - 2000)
      v:put8(at + 1, date.month)
      v:put8(at + 2, date.day)
      v:put8(at + 3, 0)
    end
    local shine = c.shine and c.shine[id] or 0
    if shine ~= (was.shine[id] or 0) then v:put16(SHINE + (id - 1) * 2, shine) end
  end
end

return BlackCard
