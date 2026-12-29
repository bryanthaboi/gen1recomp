-- Bounded data-driven resolver, scene state, and verified field rendering
-- support for the zone 64 Ferris wheel ride and daily seasonal riders.
-- All dialogue comes from a/0/0/2 bank 205 (9 riders x 3 lines); the 3D
-- Ferris wheel model and 113-frame rotation clip come from a/2/2/9 bank 35
-- (prop 129), and rider sprites come from a/0/4/8 + a/0/4/9.
local Joints = require("src.core.game4.title.Joints")
local Wheel = {
  sceneId = 3,
  bank = 205,
  storyBank = false,
  linesPerRider = 3,
  minParam = 0,
  maxParam = 8,
  zoneId = 64,
  propId = 129,
  storyActorModel = 103,
  dailyActorId = 8,
  dailyPlaceholderModel = 110,
  dailyModelVar = 0x4010,
  -- Verified IRBO tables indexed by season * 2 + gender (0..7).
  models = { [0] = 15, 55, 64, 30, 53, 43, 154, 13 },
  trainers = { [0] = 285, 537, 535, 281, 96, 538, 536, 284 },
}

local knownModel = {}
for i = 0, 7 do knownModel[Wheel.models[i]] = true end

local function checkIndex(index, kind)
  assert(type(index) == "number" and index % 1 == 0 and index >= 0 and index <= 7,
    "unsupported Ferris wheel " .. kind .. " index: " .. tostring(index))
end

local function normalize(raw)
  assert(type(raw) == "string", "missing Ferris wheel dialogue line")
  local text = raw:gsub("{(%x+):(%d+)}", function(kind, key)
    if kind == "be01" then return "\f" end
    if kind == "be00" then return "\n" end
    if kind == "ff00" or kind == "be09" then return "" end
    error("unsupported Ferris wheel message token " .. kind .. ":" .. key)
  end)
  assert(text:match("%S"), "empty Ferris wheel dialogue line")
  return text
end

function Wheel.model(index, models)
  checkIndex(index, "model")
  local id = Wheel.models[index]
  if models ~= nil then
    assert(models[id] ~= nil, "missing Ferris wheel actor model " .. tostring(id))
  end
  return id
end

function Wheel.trainer(index)
  checkIndex(index, "trainer")
  return Wheel.trainers[index]
end

-- Resolve zone 64 daily rider actor 8 (model 110) through verified p.vars[0x4010].
function Wheel.actorTexture(field, p, npc)
  if not npc then return nil end
  if p and p.map == "zone:64" and npc.id == Wheel.dailyActorId
      and npc.model == Wheel.dailyPlaceholderModel then
    local model = p.vars and p.vars[Wheel.dailyModelVar]
    if model and knownModel[model] and field and field.models and field.models[model] then
      return field.models[model]
    end
  end
  return npc.texture
end

-- Resolve the verified rider sprite sheet ID for scene param 0..8.
function Wheel.riderTexture(field, param)
  assert(field and field.models, "missing Black actor model table")
  assert(type(param) == "number" and param % 1 == 0
    and param >= Wheel.minParam and param <= Wheel.maxParam,
    "unsupported Ferris wheel rider param: " .. tostring(param))
  local model = param == 0 and Wheel.storyActorModel or Wheel.models[param - 1]
  return assert(field.models[model], "missing Ferris wheel rider texture for model " .. tostring(model))
end

-- Load the verified 113-frame BCA0 rotation clip for zone 64's Ferris wheel
-- building (prop 129 in outdoor building bank 35).
function Wheel.clips(r, at, index, indoor)
  if indoor or index ~= Wheel.propId then return nil end
  if at + 8 > r.size then return nil end
  local off = r.u32(at + 4)
  if off == 0 or off == 0xffffffff or at + off + 12 > r.size then return nil end
  local pos = at + off
  if r.sub(pos, 4) ~= "BCA0" then return nil end
  local len = r.u32(pos + 8)
  if pos + len > r.size then return nil end
  return { motion = Joints.new(r.sub(pos, len)) }
end

-- Frame the zone 64 Ferris wheel (centered at tile 54.0, 10.5, height 16..271)
-- in the upper display above the dialogue box (y = 144..192).
function Wheel.camera(wheel, time)
  local elapsed = math.max(0, (time or 0) - (wheel.started or 0))
  local total = math.max(1, (wheel.total or Wheel.linesPerRider) - 1)
  local progress = math.max(0, math.min(1, ((wheel.line or 1) - 1) / total))
  local sway = math.sin(elapsed * 0.9)
  local x = 54.0 + 0.75 * sway
  local y = 16.0
  local scale = 0.72
  local s = 0.28 + 0.06 * progress
  local c = math.sqrt(1 - s * s)
  local inv = 0.0028
  local elevation = 78 + 46 * progress + 10 * math.sin(elapsed * 0.7)
  return x, y, scale, s, c, inv, elevation
end

-- Place the verified rider and player together at gondola elevation in front
-- of the spinning wheel using only verified a/0/4/9 actor sprites.
function Wheel.actors(field, p, wheel, time)
  local elapsed = math.max(0, (time or 0) - (wheel.started or 0))
  local total = math.max(1, (wheel.total or Wheel.linesPerRider) - 1)
  local progress = math.max(0, math.min(1, ((wheel.line or 1) - 1) / total))
  local lift = 72 + 46 * progress + 10 * math.sin(elapsed * 0.7)
  local cx = 54.0 + 0.35 * math.sin(elapsed * 0.9)
  local riderTex = Wheel.riderTexture(field, wheel.param or 0)
  local playerTex = p and p.gender == "girl" and 9 or 6
  return {
    { texture = riderTex, dir = "right", frame = 0, x = cx - 0.55, y = 12.6, lift = lift },
    { texture = playerTex, dir = "left", frame = 0, x = cx + 0.55, y = 12.6, lift = lift },
  }
end

function Wheel.resolve(text, id, param)
  assert(text and type(text.get) == "function", "missing Black text reader")
  assert(id == Wheel.sceneId, "unsupported Ferris wheel scene id: " .. tostring(id))
  assert(type(param) == "number" and param % 1 == 0
    and param >= Wheel.minParam and param <= Wheel.maxParam,
    "unsupported Ferris wheel rider param: " .. tostring(param))
  local base = param * Wheel.linesPerRider
  local indices, lines = {}, {}
  for offset = 0, Wheel.linesPerRider - 1 do
    local msgId = base + offset
    indices[offset + 1] = msgId
    lines[offset + 1] = normalize(text:get(Wheel.bank, msgId, Wheel.storyBank))
  end
  return {
    id = id,
    param = param,
    bank = Wheel.bank,
    story = Wheel.storyBank,
    indices = indices,
    lines = lines,
  }
end

-- Play the verified three-line sequence through the host's ordinary dialogue
-- panel. Publishes g.wheelScene and g.field.wheelScene for field/Scene.lua
-- and always restores prior state on finish, cancel, or error.
function Wheel.play(g, id, param)
  assert(g and type(g.say) == "function", "missing Black dialogue host")
  local scene = Wheel.resolve(g.text, id, param)
  local prevSpeaker, prevTop = g.speaker, g.textTop
  local prevField = g.field and g.field.wheelScene
  local started = g.time or 0
  g.speaker, g.textTop = nil, nil
  local ok, err = pcall(function()
    for i, line in ipairs(scene.lines) do
      local state = {
        id = scene.id,
        param = scene.param,
        line = i,
        total = #scene.lines,
        started = started,
      }
      g.wheelScene = state
      if g.field then g.field.wheelScene = state end
      g:say(line)
    end
  end)
  g.wheelScene, g.speaker, g.textTop = nil, prevSpeaker, prevTop
  if g.field then g.field.wheelScene = prevField end
  if not ok then error(err, 0) end
  return scene
end

function Wheel.fadeMusic(g, target, ticks)
  assert(type(target) == "number" and target % 1 == 0 and target >= 0 and target <= 127,
    "unsupported BGM fade target: " .. tostring(target))
  assert(type(ticks) == "number" and ticks % 1 == 0 and ticks >= 0,
    "unsupported BGM fade duration: " .. tostring(ticks))
  if g and g.audio and g.audio.fadeMusic then
    return g.audio:fadeMusic(target, ticks)
  end
  return false
end

function Wheel.restoreMusic(g, ticks)
  return Wheel.fadeMusic(g, 127, ticks)
end

-- Optional command-table installer matching script/{Trainers,Rewards}.install(C).
function Wheel.install(C, otherScene)
  C[0x154] = function(s)
    local id, param = s:value(), s:value()
    assert(s.app, "scene command 0x154 requires active app scope (0x14b)")
    if id ~= Wheel.sceneId and otherScene then return otherScene(s, id, param) end
    Wheel.play(s.g, id, param)
  end
  C[0x232] = function(s)
    local index, dest = s:value(), s:word()
    local models = s.g and s.g.field and s.g.field.models
    s:write(dest, Wheel.model(index, models))
  end
  C[0x233] = function(s)
    local index, dest = s:value(), s:word()
    s:write(dest, Wheel.trainer(index))
  end
  C[0x253] = function(s)
    Wheel.fadeMusic(s.g, s:value(), s:value())
  end
  C[0x254] = function(s)
    Wheel.restoreMusic(s.g, s:value())
  end
end

return Wheel
