-- HG/US field billboards. The event sprite number, mmodel member number,
-- sequence frame and texture index are four different identifiers.
-- Reference: pokeheartgold's overlay_01_sprite_data.s and billboard_gfx_sequence.c.
local Binary = require("src.import.gen5.Binary")
local Forms = require("src.core.game4.Forms")
local Nitro = require("src.core.game4.Nitro")
local DSSprites = require("src.mods.DSSprites")
local Actors = { male = 0, female = 97 }
Actors.__index = Actors

local ARCHIVE = "a/0/8/1"
local facing = { up = 0, down = 1, left = 2, right = 3 }

-- Every event sprite and its texture: first and last sprite, then the member of
-- the first. Sprites 101 to 116 stand for a variable, see Actors.sprite, and
-- 8192 is the camera's own object.
local runs = {
  0,0,69, 1,11,0, 12,14,12, 15,18,16, 19,20,34, 21,21,71, 22,23,31, 24,25,23, 29,30,25, 31,31,36, 33,33,22,
  34,37,37, 38,39,20, 40,45,41, 50,56,47, 59,60,29, 62,63,27, 68,68,11, 69,69,15, 70,70,33, 71,71,68, 84,87,91,
  97,97,70, 98,98,72, 99,99,54, 126,133,215, 141,146,62, 148,148,58, 168,168,57, 169,169,61, 175,175,55,
  176,177,75, 178,179,73, 180,181,77, 188,189,79, 193,193,56, 196,201,85, 210,210,239, 211,211,170,
  218,218,171, 219,219,83, 220,225,172, 227,227,178, 229,229,179, 232,232,180, 233,233,223, 234,234,242,
  235,237,181, 238,239,213, 248,249,81, 250,250,84, 258,261,95, 262,262,251, 263,263,255, 264,264,258,
  265,265,252, 266,266,254, 267,267,257, 268,268,256, 269,269,253, 270,270,262, 271,271,265, 272,272,259,
  273,273,261, 274,274,264, 275,275,263, 276,276,260, 277,284,103, 285,286,101, 287,287,111, 290,290,112,
  293,299,244, 315,338,113, 341,348,137, 349,349,243, 350,350,229, 351,375,145, 376,376,230, 377,378,184,
  379,379,231, 380,380,224, 381,384,186, 385,387,225, 389,389,190, 390,390,228, 392,395,191, 396,396,241,
  397,397,240, 398,398,237, 399,401,234, 402,402,238, 403,404,232, 406,406,195, 407,408,99, 409,409,200,
  410,410,198, 411,411,197, 412,412,199, 413,413,196, 414,414,209, 415,420,201, 421,422,59, 423,424,207,
  425,427,210, 428,993,297, 994,994,309, 995,995,313, 996,996,316, 997,998,318, 999,999,322, 1000,1000,327,
  1001,1002,330, 1003,1003,333, 1004,1004,337, 1005,1005,339, 1006,1006,341, 1007,1007,348, 1008,1010,350,
  1011,1012,360, 1013,1014,364, 1015,1016,377, 1017,1017,381, 1018,1018,383, 1019,1019,399, 1020,1021,410,
  1022,1022,413, 1023,1023,429, 1024,1027,442, 1028,1029,447, 1030,1030,451, 1031,1031,481, 1032,1032,483,
  1033,1033,490, 1034,1034,498, 1035,1039,571, 1040,1040,581, 1041,1045,710, 1046,1046,472, 1047,1047,452,
  1048,1048,456, 1049,1049,459,
}
local models = {}
for i = 1, #runs, 3 do
  for id = runs[i], runs[i+1] do models[id] = runs[i+2] + id - runs[i] end
end
-- Things that stand among the actors as 3D models: members of a/1/0/3, like
-- the book on a table in Ecruteak and the shutters in the Radio Tower
-- (sMapObjectModelFiles in map_object_model_list.c).
Actors.models = {
  [183] = 84, [251] = 110, [252] = 111, [253] = 109, [254] = 112, [255] = 113, [256] = 107,
  [257] = 108, [288] = 114, [289] = 117, [291] = 116, [292] = 115,
}
-- One more is a model, with its texture among the billboards: the doors
-- between the rooms of the Pokémon League, as {model, texture}.
Actors.doors = {[290] = {279, 112}}

-- These stand still and always show their first picture, whichever way they
-- face. The other props have only one.
local still = {[234] = true, [350] = true, [376] = true, [379] = true}
-- Poses that run by themselves, each action {first tick, last tick, loop} of a
-- sequence. frame picks the action, or the direction where there are four, and
-- runTick counts from its start (gSpriteBillboardInfos).
local salute = {283, {0,10}}
local cast = {286, {0,15}, {16,31}, {32,47}, {48,64}, turned = true}
local drink = {294, {0,23}, {24,47}, {48,71}, {72,95}, turned = true}
local raise = {291, {0,20}, {21,41}}
local call = {289, {0,11}, {12,23}, {24,35}, {36,48}, turned = true}
local save = {290, {0,8}}
local tree = {293, {0,0}, {1,15,true}} -- an Apricorn tree, at rest and shaken
local acts = {
  [176] = salute, [177] = salute, -- a move used outside battle
  [180] = {284, {0,15,true}, {16,28,true}}, -- watering
  [188] = cast, [189] = cast, -- fishing
  [196] = call, [197] = call, -- the Poketch of Sinnoh
  [198] = save, [199] = save, [297] = save, [298] = save,
  [200] = raise, [201] = raise, [260] = raise, [261] = raise, -- Balls to be healed
  [262] = {293, {0,0}, {1,15,true}, {16,25}}, -- the bare tree also lets go of an Apricorn
  [423] = drink, [424] = drink, -- the Apriblender
  [425] = {295, {0,23,true}, {24,78}}, -- Ho-Oh in the air: gliding, one flap
  [426] = {296, {0,23,true}, {24,78}}, -- Lugia
}
acts[181] = acts[180]
for id = 263, 269 do acts[id] = tree end

-- The follower bank is in National Dex order with variant models inserted
-- directly after their species.
local Species = require("src.core.game4.Species")
local followers = { 428 }
for species = 1, 492 do
  followers[species + 1] = followers[species] + 1 + Forms.walkers(species)
end

-- gender 1 is a woman, who has a model of her own in some species.
function Actors.follower(species, form, gender)
  species = Species.base(species)
  return followers[species] and followers[species] + Forms.walker(species, form, gender)
end

-- The sprite to draw. 101 to 116 are the sixteen variables from 0x4020, which
-- map scripts set (FieldSystem_ResolveObjectSpriteID). The first two are nearly
-- always the friend, who is also there before a script has said so.
function Actors.sprite(player, sprite)
  if not sprite or sprite < 101 or sprite > 116 then return sprite end
  local chosen = player.vars and player.vars[tostring(0x4020 + sprite - 101)]
  if chosen then return chosen end
  if sprite <= 102 then return player.sprite == Actors.female and Actors.male or Actors.female end
end

function Actors.known(sprite) return (models[sprite] or Actors.models[sprite] or Actors.doors[sprite]) ~= nil end

-- The model and the textures of a thing that is not a billboard, or nil.
function Actors:solid(sprite)
  local member, door = Actors.models[sprite], Actors.doors[sprite]
  if door then
    return self.cart:member(ARCHIVE, door[1]), Nitro.textures(self.cart:member(ARCHIVE, door[2]))
  elseif member then
    local bytes = self.cart:member("a/1/0/3", member)
    return bytes, Nitro.textures(bytes)
  end
end

function Actors.new(cart)
  return setmetatable({ cart = cart, textures = {}, sequences = {} }, Actors)
end

local function readModel(data)
  local r = Binary.reader(data)
  assert(r.sub(0, 4) == "BTX0" and r.u32(8) == r.size, "Invalid field texture")
  local tex = r.u32(16)
  assert(r.sub(tex, 4) == "TEX0" and tex + r.u32(tex + 4) == r.size,
    "Invalid field texture block")
  local dict = tex + r.u16(tex + 14)
  local count = r.u8(dict + 1)
  local tableStart = dict + r.u16(dict + 6)
  assert(count > 0 and r.u16(tableStart) == 8, "Invalid field texture table")
  r.bounds(tableStart + 4, count * 8)
  local limit = tex + r.u32(tex + 20) + r.u16(tex + 12) * 8
  return { set = Nitro.textures(data), count = count, limit = limit, frames = {} }
end

local function decode(model, index, colors, sprite)
  local set = model.set
  local tex = assert(set.textureByIndex[index], "Missing field animation frame")
  assert(tex.format == 3 and tex.width <= 64 and tex.height <= 64
    and tex.offset + tex.width * tex.height / 2 <= model.limit, "Invalid 4bpp field texture")
  -- Multiple poses can alias the same texels.
  local ramp = DSSprites.objectRamp(sprite)
  local key = tex.offset * 16 + colors
  if ramp then key = key .. "/" .. sprite end
  if not model.frames[key] then
    -- Palette 0 is standard. Follower files also contain shiny palette 1, and
    -- a shaken Apricorn tree goes through its own.
    model.frames[key] = {width = tex.width, height = tex.height,
      rgba = Nitro.pixels(set, tex, assert(set.paletteByIndex[colors]))}
    if ramp then model.frames[key].rgba = DSSprites.recolorRgba(model.frames[key].rgba, ramp) end
  end
  return model.frames[key]
end

local function sequence(self, id)
  if not self.sequences[id] then
    local r = Binary.reader(self.cart:member(ARCHIVE, id))
    local count = r.u32(0)
    assert(count > 0 and 4 + 4 * count == r.size, "Invalid field animation")
    self.sequences[id] = r
  end
  return self.sequences[id]
end

-- The texture and palette a sequence shows at one tick.
local function at(r, tick)
  local count = r.u32(0)
  for i = count - 1, 0, -1 do
    if r.u16(4 + i * 2) <= tick then return r.u8(4 + count * 2 + i), r.u8(4 + count * 3 + i) end
  end
  error("Empty field animation")
end

local function act(self, info, dir, frame, runTick)
  local range = info[(info.turned and (facing[dir] or facing.down) or frame or 0) + 2] or info[2]
  local tick, length = math.floor(runTick or 0), range[2] - range[1] + 1
  return at(sequence(self, info[1]), range[1] + (range[3] and tick % length or math.min(tick, length - 1)))
end

-- The mmodel sequences give the texture index active at each start tick.
-- Dictionary entries are sorted by name, so direct texture-index arithmetic
-- produces a mix of unrelated directions.
local function textureIndex(self, model, dir, frame, runTick)
  local id, span, step = 280, 16, 4
  if model.count == 32 then
    id = 281 -- trainer
  elseif model.count == 24 then
    id = 282 -- the player on the Bicycle
  elseif model.count == 17 then
    id = 288 -- nurse
  elseif model.count == 8 then
    id, span, step = 292, 20, 10 -- two poses per follower direction
  elseif model.count == 6 then
    id, span = 287, 24 -- climbing uses two 24-tick loops
  elseif model.count == 4 then
    return facing[dir] or facing.down -- the player on the water
  elseif model.count ~= 16 then
    return 0 -- stationary field props
  end
  local phase = frame == 1 and step or frame == 2 and (span - step) or 0
  local tick = (facing[dir] or facing.down) * span + phase
  if id == 281 and runTick then
    tick = (4 + facing[dir]) * span + math.floor(runTick)%span
  end
  -- Four poses for each direction, then one for standing still.
  if id == 282 then
    if runTick then tick = (facing[dir] or facing.down) * span + math.floor(runTick) % span
    elseif phase == 0 then tick = 5 * span + (facing[dir] or facing.down) * step end
  end
  if id == 287 then tick = (dir=="down" and span or 0)+frame%span end
  -- BillboardMotion_PcWomanBow selects the fifth sequence regardless of
  -- facing. The healing counter nurse has one extra pose after the walks.
  if id == 288 and frame == 3 then tick = 4 * span end
  return (at(sequence(self, id), tick))
end

-- shiny is for partners only.
function Actors:frame(spriteId, dir, frame, runTick, shiny)
  local member = models[spriteId]
  if not member then return nil end
  local model = self.textures[member]
  if not model then
    model = readModel(self.cart:member(ARCHIVE, member))
    self.textures[member] = model
  end
  if still[spriteId] then return decode(model, 0, 0, spriteId) end
  if acts[spriteId] then
    local index, colors = act(self, acts[spriteId], dir, frame, runTick)
    return decode(model, index, colors, spriteId)
  end
  return decode(model, textureIndex(self, model, dir, frame, runTick),
    shiny and spriteId >= followers[1] and spriteId <= followers[493] + Forms.walkers(493) and 1 or 0, spriteId)
end

-- The billboard model's lower edge is at local y=0. The transparent
-- rows below the feet are already part of its texture.
function Actors:image(spriteId, dir, frame, runTick, shiny)
  local pose = self:frame(spriteId, dir, frame, runTick, shiny)
  if not pose then return false end
  if not pose.image then
    local pixels = love.image.newImageData(pose.width, pose.height, "rgba8", pose.rgba)
    pose.image = love.graphics.newImage(pixels)
    pose.image:setFilter("nearest", "nearest")
    pixels:release()
  end
  return pose
end

return Actors
