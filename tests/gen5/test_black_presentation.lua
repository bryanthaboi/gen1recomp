-- Focused presentation regressions for #480: form art resolution, trainer
-- portrait bounds, verified IRBO backgrounds/stages, multi-combatant camera
-- framing, shifts/rotations, reactions, Shift command and multi-ball Bag hooks.
local T = require("tests.harness")
local Art = require("src.core.game5.battle.Art")
local Camera = require("src.core.game5.battle.Camera")
local Motion = require("src.core.game5.battle.Motion")
local Lighting = require("src.core.game5.battle.Lighting")
local Effects = require("src.core.game5.battle.Effects")
local Controls = require("src.core.game5.battle.Controls")

-- 1. Multi-combatant 3D slot projection & active camera framing
do
  local singleCam = Camera.project(Camera.action)
  local sAlly = Camera.slot(singleCam, true, 1, 1, 0)
  local sFoe = Camera.slot(singleCam, false, 1, 1, 0)
  T.same({sAlly.x, sAlly.y, sAlly.w}, {singleCam.heroX, singleCam.heroY, singleCam.heroW}, "singles ally slot exact")
  T.same({sFoe.x, sFoe.y, sFoe.w}, {singleCam.foeX, singleCam.foeY, singleCam.foeW}, "singles foe slot exact")

  local teamCam = Camera.project(Camera.teamAction)
  local d1 = Camera.slot(teamCam, true, 1, 2, 1)
  local d2 = Camera.slot(teamCam, true, 2, 2, 1)
  T.check(d1.x < d2.x and d1.w > 0 and d2.w > 0, "doubles ally slots separated in viewport")

  local t1 = Camera.slot(teamCam, true, 1, 3, 2)
  local t2 = Camera.slot(teamCam, true, 2, 3, 2)
  local t3 = Camera.slot(teamCam, true, 3, 3, 2)
  T.check(t1.x < t2.x and t2.x < t3.x, "triples ally lanes ordered left-center-right")

  local rFront = Camera.slot(teamCam, false, 1, 3, 3)
  local rBackL = Camera.slot(teamCam, false, 2, 3, 3)
  local rBackR = Camera.slot(teamCam, false, 3, 3, 3)
  T.check(rFront.w > rBackL.w and rFront.w > rBackR.w, "rotation front slot closer than reserve slots")

  local pair = Camera.trainers(singleCam, true)
  T.eq(#pair, 2, "paired trainers project two spots")
  T.check(pair[1].x ~= pair[2].x and pair[1].scale > 0 and pair[2].scale > 0, "paired trainers distinct")
end

-- 2. Active multi-combatant Motion: real lanes, shift interpolation, reactions, spread targets
do
  local a1, a2, a3 = {id=495, hp=20, maxHp=20}, {id=498, hp=20, maxHp=20}, {id=501, hp=20, maxHp=20}
  local e1, e2, e3 = {id=504, hp=20, maxHp=20}, {id=506, hp=20, maxHp=20}, {id=509, hp=20, maxHp=20}
  local b = {
    format = 2,
    allies = {a1, a2, a3},
    enemies = {e1, e2, e3},
    lanes = {[a1]=1, [a2]=2, [a3]=3, [e1]=1, [e2]=2, [e3]=3},
    hero = a1, foe = e1, p = {}, mode = "message", appeared = {}, age = 5, elapsed = 0,
  }
  T.check(Motion.isMulti(b), "triples detected as multi-combatant")
  local isBack, lane, count = Motion.slotOf(b, a3)
  T.same({isBack, lane, count}, {true, 3, 3}, "slotOf reads real b.lanes[mon]")

  local cam = Motion.camera(b)
  local p1 = Motion.actor(b, a1, true, cam, false)
  local p3 = Motion.actor(b, a3, true, cam, false)
  T.check(p1.x < p3.x, "actor placement follows real lane indices")

  -- Shift animation smoothly interpolates from old lane to new lane
  b.lanes[a1], b.lanes[a2] = 2, 1
  b.effect = {kind="shift", source=a1, target=a2, from=1, to=2}
  b.elapsed = 0
  local startP = Motion.actor(b, a1, true, Motion.camera(b), false)
  b.elapsed = Motion.shift / 2
  local midP = Motion.actor(b, a1, true, Motion.camera(b), false)
  b.elapsed = Motion.shift
  local endP = Motion.actor(b, a1, true, Motion.camera(b), false)
  T.check(midP.x > startP.x and midP.x < endP.x, "shift interpolates horizontally between lanes")
  T.check(midP.ground < startP.ground and midP.ground < endP.ground, "shift includes hop arc")
  T.eq(Motion.duration(b.effect), Motion.shift, "shift effect duration set")

  -- Spread hit blinks all listed targets
  local Timing = require("src.core.game5.battle.Timing")
  b.effect = {kind="hit", source=a1, target=e1, targets={e1, e2}, move={id=33}}
  b.elapsed = Timing.impact(b.effect)
  local h1 = Motion.actor(b, e1, false, Motion.camera(b), false)
  local h2 = Motion.actor(b, e2, false, Motion.camera(b), false)
  local h3 = Motion.actor(b, e3, false, Motion.camera(b), false)
  T.check(h1.light < 0.1 and h2.light < 0.1 and h3.light == 1, "spread hit blinks both targets only")

  -- Heal & critical reactions tint targeted combatant
  b.effect, b.elapsed = {kind="heal", target=a2}, 17/60
  local healP = Motion.actor(b, a2, true, Motion.camera(b), false)
  T.check(healP.color and healP.color[2] == 1 and healP.color[4] > 0.3, "heal tints target green")

  b.effect, b.elapsed = {kind="critical", target=e2}, 4/60
  local critP = Motion.actor(b, e2, false, Motion.camera(b), false)
  T.check(critP.color and critP.sx > 1 and critP.sy < 1, "critical reaction pulses target")
end

-- 3. Controls:tap Shift 5th command & Effects:reaction dispatch
do
  local pressed = {}
  local ctrl = Controls.new({}, {})
  local b = {
    mode = "commands", count = 5, cursor = 1, canShift = true, script = true,
    press = function(self, key) pressed[#pressed+1] = {key=key, cursor=self.cursor} end,
  }
  ctrl:tap(b, 128, 10, true)
  T.same(pressed[#pressed], {key="a", cursor=5}, "dual Shift button selects command 5")
  ctrl:tap(b, 210, 140, false)
  T.same(pressed[#pressed], {key="a", cursor=5}, "single Shift button selects command 5")
  b.canShift, b.count = false, 4
  ctrl:tap(b, 210, 140, false)
  T.eq(pressed[#pressed].cursor, 1, "without canShift top bar stays Fight")

  local fxCalls = {}
  local rec = {draw = function(_, id, age, x, y, scale) fxCalls[#fxCalls+1] = id end}
  Effects.reaction(rec, {kind="heal"}, 0.1, 100, 100, 1)
  Effects.reaction(rec, {kind="critical"}, 0.1, 100, 100, 1)
  Effects.reaction(rec, {kind="shift"}, 0.1, 100, 100, 1)
  T.same(fxCalls, {149, 195, 6}, "reaction effects dispatch verified particle banks")
end

-- 4. Scene key resolution
do
  T.eq(Lighting.sceneKey(false, nil), "grass", "default outdoor scene")
  T.eq(Lighting.sceneKey(true, nil), "indoor", "default indoor scene")
  T.eq(Lighting.sceneKey(false, {environment="cave"}), "cave", "explicit environment")
  T.eq(Lighting.sceneKey(false, {facility=true}), "facility", "facility scene")
  T.eq(Lighting.sceneKey(false, {opponent={class=78}}), "elite_shauntal", "Elite Four scene")
  T.eq(Lighting.sceneKey(false, {opponent={class=89}}), "champion", "Champion scene")
  T.eq(Lighting.sceneKey(false, {opponent={class=101}}), "castle", "N castle scene")
end

-- 5. Verified IRBO cartridge checks (form art, trainer portraits, all battle backgrounds)
local path = os.getenv("BLACK_ROM")
if path then
  local file = assert(io.open(path, "rb"))
  local rom = file:read("*a")
  local cart = require("src.import.gen5.Cart").open(rom)
  file:close()

  -- Form sprite index mapping against real a/0/1/6 + a/0/0/4
  local cases = {
    {201, 1, 652, true},   -- Unown B
    {201, 27, 678, true},  -- Unown ?
    {351, 1, 679, true},   -- Castform Sunny
    {386, 1, 682, true},   -- Deoxys Attack
    {412, 1, 685, true},   -- Burmy Sandy
    {413, 2, 688, true},   -- Wormadam Trash
    {421, 1, 689, true},   -- Cherrim Sunshine
    {422, 1, 690, true},   -- Shellos East
    {423, 1, 691, true},   -- Gastrodon East
    {479, 1, 692, true},   -- Rotom Heat
    {479, 5, 696, true},   -- Rotom Mow
    {487, 1, 697, true},   -- Giratina Origin
    {492, 1, 698, true},   -- Shaymin Sky
    {550, 1, 699, true},   -- Basculin Blue-Striped
    {555, 1, 700, true},   -- Darmanitan Zen
    {585, 1, 701, true},   -- Deerling Summer
    {585, 2, 702, true},   -- Deerling Autumn
    {585, 3, 703, true},   -- Deerling Winter
    {586, 3, 706, true},   -- Sawsbuck Winter
    {648, 1, 707, true},   -- Meloetta Pirouette
    {649, 4, 711, true},   -- Genesect Chill
    {493, 1, 493, false},  -- Arceus keeps the base animation block
    {495, 0, 495, false},  -- Base form
    {495, 5, 495, false},  -- Out-of-range form -> safe base species
  }
  local cache = {}
  for _, c in ipairs(cases) do
    local block, isForm = Art.spriteIndex(cart, {id=c[1], form=c[2]}, nil, cache)
    T.eq(block, c[3], ("form sprite block for %d form %d"):format(c[1], c[2]))
    T.eq(isForm, c[4], ("form sprite flag for %d form %d"):format(c[1], c[2]))
    T.check(block~=650 and block~=651, "form does not select an egg block")
  end

  -- Arceus has 16 extra palette pairs at the end of the sprite archive.
  do
    local archive = cart:archive("a/0/0/4")
    local art = Art.new(cart)
    local base = art:actor(493)
    for form=1,16 do
      for variant=0,1 do
        local shiny = variant==1
        local actor = art:actor({id=493,form=form,shiny=shiny},form%2==0)
        local colors = actor.shiny and actor.sprite.shiny or actor.sprite.normal
        local member = archive.count-32+2*(form-1)+variant
        local raw = require("src.import.gen5.Binary").reader(archive.member(member))
        local expected = {}
        for i=1,16 do expected[i] = raw.u16(40+2*(i-1)) end
        T.same(colors.raw_colors, expected, "Arceus palette member "..member)
      end
    end
    for _,form in ipairs({0,-1,1.5,17,"1"}) do
      T.eq(art:actor({id=493,form=form}), base, "base cache for form "..form)
    end
    local old = {count=archive.count-32, member=archive.member}
    local legacy = setmetatable({archive=function(_,name)
      if name=="a/0/0/4" then return old end
      return cart:archive(name)
    end}, {__index=cart})
    local mon = {id=493,form=16,shiny=true}
    T.same(Art.new(legacy):actor(mon).sprite.shiny, base.sprite.shiny, "short archive keeps base shiny")
    old.count = archive.count
    old.member = function(i)
      if i==archive.count-1 then return "broken" end
      return archive.member(i)
    end
    T.same(Art.new(legacy):actor(mon).sprite.shiny, base.sprite.shiny, "bad palette keeps base shiny")
  end

  -- Trainer portraits: compare the actual member reads with the front
  -- lookup used by the cartridge. All six resources must share a block.
  do
    local reader = require("src.import.gen5.Binary").reader
    local header = reader(rom)
    local arm = reader(require("src.import.gen4.Overlay").unpack(header.sub(header.u32(0x20),header.u32(0x2c))))
    local lookup = arm.u32(0x29618) - header.u32(0x28)
    local function portrait(kind, archive, index)
      T.check(Art.hasTrainer(cart,kind), "portrait available for "..kind)
      local reads = {}
      local probe = setmetatable({member=function(_,name,id)
        assert(name==archive, "wrong portrait archive for "..kind)
        reads[id-index*8]=true
        return cart:member(name,id)
      end}, {__index=cart})
      local actor = Art.new(probe):actor(kind)
      T.same(reads,{[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[7]=true},"portrait block for "..kind)
      T.check(#actor.sprite.nmar.animations>0, "portrait animation for "..kind)
    end
    for cls=0,104 do portrait("class"..cls,"a/0/7/2",arm.u8(lookup+cls)) end
    portrait("cheren","a/0/7/2",37)
    portrait("bianca","a/0/7/2",38)
    for i,back in ipairs({"boy","girl","juniper","cheren_back","bianca_back","partner_back"}) do
      portrait(back,"a/0/7/3",i-1)
    end
    for _,bad in ipairs({"class105","class999","class-1","class1.5","class","",100}) do
      T.check(not Art.hasTrainer(cart,bad),"reject invalid trainer "..bad)
    end
    local short = {archive=function() return {count=95*8-1} end}
    T.check(not Art.hasTrainer(short,"class104"),"reject incomplete last block")
    T.check(Art.hasTrainer(short,"class101"),"shared portrait still in bounds")
  end

  -- Every scene key in Lighting.SCENES loads valid BMD0 + BCA0 + stage from a/0/1/1
  for name in pairs(Lighting.SCENES) do
    for season = 1, (name == "plain" or name == "forest") and 4 or 1 do
      local field, joints, stage = Lighting.models(cart, name == "indoor", season, name)
      T.check(#field:skin() >= 3, "scene " .. name .. " field model valid")
      T.check(joints and joints.frames > 0, "scene " .. name .. " joint anim valid")
      T.check(#stage:skin() >= 1, "scene " .. name .. " stage model valid")
    end
  end
end

T.finish("Black battle presentation")
