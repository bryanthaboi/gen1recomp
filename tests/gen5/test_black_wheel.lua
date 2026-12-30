local T = require("tests.harness").suite("Black Ferris wheel scene")
local Wheel = require("src.core.game5.field.Wheel")

-- Synthetic fixture tests run without a cartridge or disk writes.
local function mockText()
  return {
    get = function(_, bank, id, story)
      assert(bank == 205 and story == false, "expected interface bank 205")
      if id < 0 or id > 26 then return nil end
      if id < 3 then return "{be09:1}Line " .. id .. "{be09:0}" end
      return "Rider line " .. id .. "{be00:0}next{be01:0}page"
    end,
  }
end

local validModels = { [103] = 108, [110] = 114 }
for i = 0, 7 do
  local id = Wheel.model(i)
  T.check(type(id) == "number" and id > 0, "valid model for slot " .. i)
  validModels[id] = 100 + i
  T.eq(Wheel.model(i, validModels), id, "model verified against table")
  local tr = Wheel.trainer(i)
  T.check(type(tr) == "number" and tr > 0, "valid trainer for slot " .. i)
end

for _, bad in ipairs({ -1, 8, 1.5, "0" }) do
  T.check(not pcall(Wheel.model, bad), "reject bad model index " .. tostring(bad))
  T.check(not pcall(Wheel.trainer, bad), "reject bad trainer index " .. tostring(bad))
end
T.check(not pcall(Wheel.model, 0, {}), "reject missing actor model in archive table")

-- Daily rider actor 8 texture resolution via verified p.vars[0x4010].
local mockField = { models = validModels }
local actor8 = { id = 8, model = 110, texture = 114 }
local otherActor = { id = 4, model = 103, texture = 108 }
T.eq(Wheel.actorTexture(mockField, { map = "zone:64", vars = { [0x4010] = 64 } }, actor8),
  validModels[64], "actor 8 uses verified 0x4010 model texture")
T.eq(Wheel.actorTexture(mockField, { map = "zone:64", vars = { [0x4010] = 999 } }, actor8),
  114, "unverified 0x4010 falls back to default actor 8 texture")
T.eq(Wheel.actorTexture(mockField, { map = "zone:64", vars = {} }, actor8),
  114, "unset 0x4010 keeps default actor 8 texture")
T.eq(Wheel.actorTexture(mockField, { map = "zone:62", vars = { [0x4010] = 64 } }, actor8),
  114, "non-zone-64 actor 8 unchanged")
T.eq(Wheel.actorTexture(mockField, { map = "zone:64", vars = { [0x4010] = 64 } }, otherActor),
  108, "non-actor-8 unchanged")

-- Verified rider sprite sheets, camera motion, and riding actors.
T.eq(Wheel.riderTexture(mockField, 0), 108, "story ride uses actor 4 model 103")
T.eq(Wheel.riderTexture(mockField, 3), validModels[Wheel.models[2]], "daily ride uses verified seasonal model")
T.check(not pcall(Wheel.riderTexture, mockField, 9), "reject out-of-range riderTexture param")

local x1, y1, sc1, s1, c1, inv1, e1 = Wheel.camera({ line = 1, total = 3, started = 0 }, 0)
local x2, y2, sc2, s2, c2, inv2, e2 = Wheel.camera({ line = 3, total = 3, started = 0 }, 1.0)
T.check(sc1 > 0 and inv1 > 0 and c1 > 0 and c2 > 0, "valid camera projection terms")
T.check(e2 > e1, "camera elevation rises across ride lines")
T.check(x2 ~= x1 and s2 > s1, "camera view shifts smoothly across ride")

local riders = Wheel.actors(mockField, { gender = "girl" }, { param = 0, line = 2, total = 3, started = 0 }, 0.5)
T.eq(#riders, 2, "two riding actors in gondola")
T.eq(riders[1].texture, 108, "story rider sprite")
T.eq(riders[2].texture, 9, "female player sprite")
T.check(riders[1].lift > 80 and riders[1].lift == riders[2].lift, "riding actors elevated together")

local text = mockText()
for param = 0, 8 do
  local scene = Wheel.resolve(text, 3, param)
  T.eq(scene.bank, 205, "resolved bank 205")
  T.eq(scene.story, false, "resolved interface bank")
  T.eq(#scene.lines, 3, "three lines for param " .. param)
  T.eq(scene.indices[1], param * 3, "first message index for param " .. param)
  T.eq(scene.indices[3], param * 3 + 2, "last message index for param " .. param)
  if param == 0 then
    T.eq(scene.lines[1], "Line 0", "strips be09 control tokens")
  else
    T.eq(scene.lines[1], "Rider line " .. (param * 3) .. "\nnext\fpage", "normalizes newline and page tokens")
  end
end

T.check(not pcall(Wheel.resolve, text, 2, 0), "reject unsupported scene id")
T.check(not pcall(Wheel.resolve, text, 3, -1), "reject negative rider param")
T.check(not pcall(Wheel.resolve, text, 3, 9), "reject out-of-range rider param")
T.check(not pcall(Wheel.resolve, { get = function() return "{0100:0}" end }, 3, 0),
  "reject unsupported dialogue token")
T.check(not pcall(Wheel.resolve, { get = function() return "   " end }, 3, 0),
  "reject blank dialogue line")

-- Playback through ordinary host dialogue, field hook sync, and cleanup on error.
local said, activeLog, fieldSeen = {}, {}, {}
local fades = {}
local host = {
  time = 12.5,
  text = text,
  speaker = "old",
  textTop = true,
  field = { models = validModels },
  audio = {
    fadeMusic = function(_, target, ticks)
      fades[#fades + 1] = { target = target, ticks = ticks }
      return true
    end,
  },
  say = function(self, line)
    activeLog[#activeLog + 1] = self.wheelScene.line
    fieldSeen[#fieldSeen + 1] = self.field.wheelScene == self.wheelScene
    said[#said + 1] = line
  end,
}

local played = Wheel.play(host, 3, 0)
T.eq(#said, 3, "plays all three story lines")
T.eq(activeLog[1], 1, "tracks line 1 state")
T.eq(activeLog[3], 3, "tracks line 3 state")
T.check(fieldSeen[1] and fieldSeen[3], "mirrors g.wheelScene to g.field.wheelScene")
T.eq(host.wheelScene, nil, "clears wheelScene after completion")
T.eq(host.field.wheelScene, nil, "clears field.wheelScene after completion")
T.eq(host.speaker, "old", "restores prior speaker")
T.eq(host.textTop, true, "restores prior textTop")
T.eq(played.indices[2], 1, "returns resolved descriptor")

local boomHost = {
  time = 1,
  text = text,
  field = { models = validModels },
  say = function() error("aborted") end,
}
T.check(not pcall(Wheel.play, boomHost, 3, 0), "propagates dialogue errors")
T.eq(boomHost.wheelScene, nil, "clears wheelScene on error")
T.eq(boomHost.field.wheelScene, nil, "clears field.wheelScene on error")

-- BGM attenuation (0x253) and restore (0x254).
T.check(Wheel.fadeMusic(host, 0x40, 0x1e), "fadeMusic forwards 0x253 operands")
T.check(Wheel.restoreMusic(host, 1), "restoreMusic forwards 0x254 operand")
T.eq(fades[1].target, 64, "0x253 target volume")
T.eq(fades[1].ticks, 30, "0x253 duration ticks")
T.eq(fades[2].target, 127, "0x254 restores full volume")
T.eq(fades[2].ticks, 1, "0x254 restore ticks")
T.check(not pcall(Wheel.fadeMusic, host, 128, 10), "reject volume > 127")
T.check(not pcall(Wheel.fadeMusic, host, 64, -1), "reject negative ticks")

-- Command installer contract for events integration.
local C = {}
Wheel.install(C)
local written = {}
local function makeScript(vals, words, app)
  local vi, wi = 0, 0
  return {
    g = host,
    app = app,
    value = function() vi = vi + 1; return vals[vi] end,
    word = function() wi = wi + 1; return words[wi] end,
    write = function(_, dest, val) written[dest] = val end,
  }
end

C[0x232](makeScript({ 2 }, { 0x8010 }))
T.eq(written[0x8010], 64, "0x232 resolves Summer/Boy actor model")
C[0x233](makeScript({ 2 }, { 0x8022 }))
T.eq(written[0x8022], 535, "0x233 resolves Summer/Boy trainer")
C[0x253](makeScript({ 0x40, 0x1e }, {}))
C[0x254](makeScript({ 1 }, {}))
T.eq(#fades, 4, "0x253 and 0x254 dispatch through audio fadeMusic")

T.check(not pcall(C[0x154], makeScript({ 3, 0 }, {}, false)), "0x154 requires 0x14b app scope")
said = {}
C[0x154](makeScript({ 3, 4 }, {}, true))
T.eq(#said, 3, "0x154 plays three lines for daily rider 4")

local delegated
local C2 = {}
Wheel.install(C2, function(s, id, param)
  delegated = { app = s.app, id = id, param = param }
  return "handled"
end)
T.check(not pcall(C2[0x154], makeScript({ 15, 0 }, {}, false)), "delegated 0x154 still requires 0x14b app scope")
T.eq(C2[0x154](makeScript({ 15, 0 }, {}, true)), "handled", "0x154 delegates non-wheel scene ids")
T.eq(delegated.id, 15, "forwarded scene id 15")
T.eq(delegated.param, 0, "forwarded scene param 0")

-- Read-only player cartridge validation when BLACK_ROM is supplied.
local romPath = os.getenv("BLACK_ROM")
if romPath and romPath ~= "" then
  local Binary = require("src.import.gen5.Binary")
  local Cart = require("src.import.gen5.Cart")
  local Text = require("src.core.game5.Text")
  local Field = require("src.core.game5.Field")
  local f = assert(io.open(romPath, "rb"))
  local cart = Cart.open(f:read("*a"))
  f:close()
  local field = Field.new(cart)
  local realText = Text.new(cart)
  local trainers = cart:archive("a/0/9/2").count
  for slot = 0, 7 do
    local model = Wheel.model(slot, field.models)
    T.check(field.models[model] ~= nil, "IRBO actor model exists for slot " .. slot)
    local tr = Wheel.trainer(slot)
    T.check(tr > 0 and tr < trainers, "IRBO trainer exists for slot " .. slot)
  end
  for param = 0, 8 do
    local scene = Wheel.resolve(realText, 3, param)
    T.eq(#scene.lines, 3, "IRBO bank 205 resolves 3 lines for param " .. param)
    for i = 1, 3 do
      T.check(not scene.lines[i]:find("{", 1, true), "no unresolved tokens in param " .. param .. " line " .. i)
    end
    T.check(Wheel.riderTexture(field, param) > 0, "IRBO rider texture exists for param " .. param)
  end
  -- Verify prop 129 BCA0 clip in zone 64's outdoor building bank 35.
  local z64 = field:zone("zone:64")
  local bank = math.floor((z64.area - 2) / 4)
  local br = Binary.reader(cart:member("a/2/2/9", bank))
  local count = br.u16(2) / 2
  local clip
  for i = 0, count - 1 do
    local at = br.u32(4 + i * 4)
    if br.u16(at) == Wheel.propId then
      clip = Wheel.clips(br, at + 16, Wheel.propId, false)
      break
    end
  end
  T.check(clip and clip.motion and clip.motion.frames == 113 and clip.motion.count == 11,
    "IRBO prop 129 exposes 113-frame 11-node BCA0 rotation clip")
  T.eq(package.loaded["src.core.game5.native.Client"], nil, "zero legacy client loaded")
end

T.finish()
