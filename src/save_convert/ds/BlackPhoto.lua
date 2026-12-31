local Species = require("src.core.game5.Species")
local Text = require("src.save_convert.ds.Text")
local BlackPhoto = {}

-- Overlay 10 0x0215611c. The date and the raised performers, four performers,
-- the title, the version and a mark.
local ACTOR, SIZE, WORN = 4, 0x58, 0x18
local TITLE, LETTERS, VERSION, MARK = 0x164, 37, 0x1AE, 0x1AF
local NOTHING, EMPTY, CENTURY = 255, 10, 2000
local SHOWS, CAST, ROW = 4, 6, 44

local function program(ctx, show) return ctx.cart:archive("a/1/1/" .. show).member(0) end

function BlackPhoto.read(v, ctx)
  if v:bits(2, 0, 5) == 0 then return end
  local photo = { year = CENTURY + v:bits(0, 9, 7), month = v:bits(2, 0, 5), day = v:bits(2, 5, 6), cast = {} }
  for show = 1, SHOWS do if program(ctx, show):byte(1) == v:bits(0, 0, 5) then photo.show = show end end
  for i = 0, 3 do
    local at, worn = ACTOR + i * SIZE, {}
    for row = at + WORN, at + WORN + 56, 8 do
      local id, angle = v:u16(row), v:u16(row + 2)
      if id ~= NOTHING then
        if angle > 32767 then angle = angle - 65536 end
        worn[#worn + 1] = { slot = v:u8(row + 4), id = id, angle = angle ~= 0 and angle or nil }
      end
    end
    local gender = v:bits(at + 2, 0, 2)
    photo.cast[i + 1] = { id = v:u16(at), form = v:bits(at + 2, 3, 5), gender = gender < 2 and gender or nil,
      shiny = v:bits(at + 2, 2, 1) == 1 or nil, top = v:bits(0, 5 + i, 1) == 1, worn = worn }
  end
  return require("src.core.game5.activities.MusicalRecords").valid({ photo = photo }) and photo or nil
end

local function named(ctx, show, id)
  local rows = program(ctx, show)
  for at = 12, 12 + (CAST - 1) * ROW, ROW do
    if rows:byte(at + 1) + rows:byte(at + 2) * 256 == id then return ctx.data.text:get(76, rows:byte(at + 4)) end
  end
end

local function put(v, at, count, text)
  local units = assert(Text.write(text, 5, count - 1))
  units[#units + 1] = 0xFFFF
  for i, unit in ipairs(units) do v:put16(at + i * 2 - 2, unit) end
end

local function plain(photo)
  local out = { photo.show, photo.year, photo.month, photo.day }
  for i, actor in ipairs(photo.cast) do
    local worn = {}
    for n, own in ipairs(actor.worn) do worn[n] = { own.slot, own.id, own.angle or 0 } end
    table.sort(worn, function(a, b) return a[1] < b[1] end)
    out[4 + i] = { actor.id, actor.form, actor.gender or 2, actor.shiny == true, actor.top, worn }
  end
  return out
end

function BlackPhoto.write(v, photo, ctx)
  if not photo then return end
  -- The cartridge has no species that a mod added.
  for _, actor in ipairs(photo.cast) do if actor.id > Species.LAST then return end end
  local old = BlackPhoto.read(v, ctx)
  if old and ctx.alike(plain(old), plain(photo)) then return end
  v:fill(0, TITLE + LETTERS * 2)
  v:putBits(0, 0, 5, program(ctx, photo.show):byte(1))
  v:putBits(0, 9, 7, photo.year % 100)
  v:putBits(2, 0, 5, photo.month)
  v:putBits(2, 5, 6, photo.day)
  local own
  for i, actor in ipairs(photo.cast) do
    local at = ACTOR + (i - 1) * SIZE
    local name = named(ctx, photo.show, actor.id)
    if not name and not own then
      own, name = i - 1, ctx.p.name
      v:putBits(2, 11, 2, own)
    end
    local ratio = ctx.data:personal(actor.id, actor.form).genderRatio
    v:putBits(0, 4 + i, 1, actor.top and 1 or 0)
    v:put16(at, actor.id)
    v:putBits(at + 2, 0, 2, actor.gender or ratio == 255 and 2 or ratio == 254 and 1 or 0)
    v:putBits(at + 2, 2, 1, actor.shiny and 1 or 0)
    v:putBits(at + 2, 3, 5, actor.form)
    put(v, at + 8, 8, name or "")
    for n = 1, 8 do
      local row, worn = at + WORN + (n - 1) * 8, actor.worn[n]
      v:put16(row, worn and worn.id or NOTHING)
      v:put16(row + 2, worn and (worn.angle or 0) % 65536 or 0)
      v:put8(row + 4, worn and worn.slot or EMPTY)
    end
  end
  put(v, TITLE, LETTERS, ctx.data.text:get(286, 28 + photo.show, true))
  v:put8(VERSION, require("src.save_convert.ds.BlackImage").number(ctx.cart.version))
  v:put8(MARK, 1)
end

return BlackPhoto
