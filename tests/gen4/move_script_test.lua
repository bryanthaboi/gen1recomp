-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/move_script_test.lua
local Scripts = require("src.core.game4.battle.MoveScript")
local Particles = require("src.core.game4.battle.Particles")
local Nitro = require("src.core.game4.Nitro")
local T = require("tests.harness").suite("HeartGold move scripts and particles")

local function word(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function words(...)
  local out = {}
  for i, n in ipairs({...}) do out[i] = word(n) .. word(math.floor(n / 65536)) end
  return table.concat(out)
end
local function zeros(n) return string.rep("\0", n) end

-- Load a bank, play two sounds three frames apart, wait for the hit
-- motion, then attach the first emitter to the user of the move.
local script = Scripts.decode(words(51,1,7, 2,2, 5,1798, 0,3, 3, 45,36,1,2, 1, 46,1,0,3, 4), false)
T.same(script.sounds, {{id=1798,at=2},{id=1798,at=5}}, "load delay and loop count")
T.same(script.motions, {{2,id=36,at=8}}, "motion arguments")
T.same({script.hit, script.duration}, {8,16}, "wait for the pending motion")
T.same(script.emitters, {{bank=7,id=0,callback=3,at=16}}, "bank slot resolved at emission")
local call = Scripts.decode(words(10,2, 4, 5,1700, 11), false)
T.eq(call.sounds[1].id, 1700, "subroutine offsets are relative to the operand")
T.raises(function() Scripts.decode(words(13,-1,0)) end, "budget", "bound a zero-time branch loop")
T.raises(function() Scripts.decode(words(45,36,4,0)) end, "operands", "truncated variable arguments")
T.raises(function() Scripts.decode(words(999)) end, "instruction", "unknown opcode")

-- One synthetic 8x8, 4-bit particle, mirrored horizontally. The first
-- two texels are red and green and all remaining palette indices are zero.
local emitter = zeros(16) .. words(4096) .. zeros(14) .. word(0x7fff) .. zeros(8)
  .. words(4096) .. word(4096) .. word(2) .. zeros(8) .. word(1) .. word(4)
  .. zeros(4) .. string.char(1,31) .. zeros(5) .. string.char(1) .. zeros(12)
local texture = " TPS" .. words(0x17003,32,64,32,0,0,96) .. string.char(0x21)
  .. zeros(31) .. word(0) .. word(31) .. word(992) .. zeros(26)
local spa = " APS" .. words(0) .. word(1) .. word(1) .. zeros(12) .. words(120,0) .. emitter .. texture
T.raises(function() Particles.decode(spa:sub(1, -2)) end, "texture", "truncated SPA texture")
T.raises(function() Particles.decode(spa:sub(1, 24) .. words(119) .. spa:sub(29)) end,
  "resource section", "invalid emitter boundary")
local reads = {}
local fake = {member=function(_, path, id)
  reads[#reads + 1] = {path, id}
  return spa
end}
local anim = {length=0, clouds={}}
local from, to = {x=60,y=104}, {x=192,y=50}
Particles.add(anim, fake, script.emitters[1], 1, from, to)
local cloud = anim.clouds[1]
T.eq(cloud.origin, from, "callback chooses the attacker")
T.same({cloud.at, cloud.untilFrame, anim.length}, {19,24,24}, "script delay, offset, span and lifetime")
T.eq(Particles.bank(fake, 7), cloud.set, "cached particle bank")
Particles.bank(fake, 1007)
Particles.bank(fake, 2007)
T.same(reads, {{"a/0/2/9",7},{"a/0/9/6",7},{"a/0/9/5",7}}, "separate particle archives")

local original = rawget(_G, "love")
local draws, uploads, wrap = {}, 0
_G.love = {image={newImageData=function(w,h,format,bytes)
  T.same({w,h,format,#bytes}, {8,8,"rgba8",256}, "decoded texture shape")
  T.eq(bytes:sub(1,12), string.char(255,0,0,255,0,255,0,255)..zeros(4), "nibbles and transparent index")
  uploads = uploads + 1
  return {release=function() end}
end}}
local g = {
  newImage=function()
    return {setFilter=function() end, setWrap=function(_,x,y) wrap={x,y} end}
  end,
  newQuad=function(...) return {...} end,
  draw=function(_,quad,x,y) draws[#draws+1]={quad,x,y} end,
  setColor=function() end,
}
for _, frame in ipairs({18,19,19,23,24}) do
  anim.frame = frame
  Particles.draw(g, anim)
end
_G.love = original
T.eq(uploads, 1, "cache the uploaded texture")
T.same(wrap, {"mirroredrepeat","repeat"}, "horizontal mirror only")
T.eq(#draws, 2, "visible only at the two draws of the live frame")
T.same(draws[1], {{0,0,16,8,8,8},60,104}, "repeat the texture across the whole particle")
T.same(draws[1], draws[2], "drawing the same frame is deterministic")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local cart = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local banks = {}
  for _, enemy in ipairs({false,true}) do
    local count, events = 0, 0
    for id = 1, 467 do
      local label = (enemy and "opponent" or "player") .. " move " .. id
      local move = assert(Scripts.read(cart,id,enemy), label)
      assert(move.duration >= 0 and move == Scripts.read(cart,id,enemy), label)
      for _, cue in ipairs(move.sounds) do
        assert(cue.at >= 0 and (cue.kind == "cry" or cue.id >= 1372 and cue.id < 2378), label)
      end
      for _, event in ipairs(move.emitters) do
        local set = Particles.bank(cart,assert(event.bank, label))
        assert(set.emitters[event.id], label .. " missing emitter " .. event.id)
        banks[event.bank] = set
        events = events + 1
      end
      count = count + 1
    end
    T.same({count,events}, {467,1531}, enemy and "all opponent scripts" or "all player scripts")
  end
  local tackle = Scripts.read(cart,33,false)
  T.same({tackle.sounds[1].id,tackle.sounds[1].at,tackle.hit}, {1833,4,6}, "Tackle impact timing")
  T.same(Scripts.read(cart,45,false).sounds, {{id=9,at=4,kind="cry"},{id=10,at=17,kind="cry"}},
    "Growl waits for the reversed cry")
  T.same(Scripts.read(cart,75,false).sounds[2], {id=2121,at=19,kind="stop"}, "Razor Leaf stop command")
  local ember = Scripts.read(cart,52,false)
  T.same({#ember.sounds,ember.sounds[4].at,ember.emitters[1].anchor}, {4,13,2}, "Ember repeats and travels")
  local user, enemy = Scripts.read(cart,55,false), Scripts.read(cart,55,true)
  T.same({user.emitters[1].id,enemy.emitters[1].id}, {2,5}, "Water Gun selects the side-specific emitter")
  T.same({Scripts.read(cart,12,false,true).sounds[1].id,Scripts.read(cart,13,false,true).sounds[1].id},
    {2059,2058}, "stat changes use the separate effect archive")
  for i = 1, 24 do
    banks[2000+i] = Particles.bank(cart,2000+i)
    banks[2026+i] = Particles.bank(cart,2026+i)
  end
  T.same({#banks[2004].emitters+1,#banks[2030].emitters+1}, {3,5}, "Poké Ball release and burst")
  local bankCount, textures = 0, 0
  for id, set in pairs(banks) do
    bankCount = bankCount + 1
    for _, e in pairs(set.emitters) do
      assert(e.life > 0 and set.textures[e.tex], "invalid emitter in bank " .. id)
      for _, index in ipairs(e.frames or {}) do
        assert(set.textures[index], "missing particle frame in bank " .. id)
      end
    end
    for _, tex in pairs(set.textures) do
      local bytes = Nitro.pixels(set, tex, tex.palette)
      assert(#bytes == tex.width * tex.height * 4, "short particle texture in bank " .. id)
      textures = textures + 1
    end
  end
  T.same({bankCount,textures}, {462,1566}, "all referenced move banks and both ball sets")
  local tex = banks[83].textures[0]
  local rgba = Nitro.pixels(banks[83], tex, tex.palette)
  local visible = 0
  for i = 4, #rgba, 4 do if rgba:byte(i) > 0 then visible = visible + 1 end end
  T.same({tex.width,tex.height,tex.format,visible}, {16,32,6,247}, "Ember alpha mask")
end
T.finish()
