-- Run from the checkout in a private LÖVE guest with BLACK_ROM set.
local function verify()
  local Battle = require("src.core.game5.Battle")
  local Cart = require("src.import.gen5.Cart")
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local battle = Battle.new(Cart.open(file:read("*a")))
  file:close()
  local out = os.getenv("BATTLE_FRAMES")
  local canvas = love.graphics.newCanvas(256,192)
  local function check(label,dt,screen)
    if screen~=2 then battle:update(dt or 0.6) end
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0,0,0,0)
    battle:draw(dt or 0.6,screen)
    love.graphics.setCanvas()
    local data = canvas:newImageData()
    if out then
      local png = assert(io.open(out.."/"..label..".png","wb"))
      png:write(data:encode("png"):getString())
      png:close()
    end
    for y=0,191,8 do
      for x=0,255,8 do
        assert(select(4,data:getPixel(x,y))>0.95,"Unpainted background in "..label)
      end
    end
    data:release()
  end
  local function dual(label)
    check(label.."-top",0.6,1)
    check(label.."-bottom",0.6,2)
  end
  local function finish()
    assert(battle.mode=="message")
    if battle.duration>0 then battle:update(battle.duration-battle.elapsed)
    else battle:press("a") end
  end
  local p = {name="Test",starter=495,party={battle:mon(495,5)},balls=5}
  for _,kind in ipairs({"bianca","cheren","wild"}) do
    p.gender=kind=="cheren" and "girl" or "boy"
    battle:heal(p)
    battle:begin(p,kind)
    check(kind.."-approach",0.17,1)
    check(kind)
    if battle.trainer then
      finish()
      check(kind.."-send",2.61,1)
      check(kind.."-foe",0.65,1)
    end
    finish()
    check(kind.."-windup",1.20,1)
    check(kind.."-release",0.35,1)
    check(kind.."-burst",1.15,1)
    check(kind.."-land",1.20,1)
    while battle.mode=="message" do finish() end
    check(kind.."-zoom",4/60,1)
    check(kind.."-zoom-lower",0,2)
    check(kind.."-commands")
    battle:tap(40,153)
    assert(battle.mode=="moves")
    check(kind.."-moves")
    battle:tap(40,153)
    check(kind.."-tackle",2.75)
  end
  p.party[2],p.potions=battle:mon(506,3),1
  battle:begin(p,"wild")
  while battle.mode=="message" do finish() end
  battle:tap(40,170)
  assert(battle.mode=="bag")
  check("bag")
  battle:tap(236,172)
  assert(battle.mode=="commands")
  battle:tap(220,179)
  assert(battle.mode=="party")
  check("party")
  battle:tap(160,20)
  assert(battle.hero==p.party[2])
  check("switch")
  check("switch-end",0.1)
  battle:begin(p,"tutorial")
  for i=1,9 do
    local kind=battle.effect and battle.effect.kind
    check("demo-"..i,(kind=="throw" or kind=="hit") and 0.2 or kind=="move" and 0.16 or 0.6)
    if kind=="throw" then
      check("suction",2.44)
      check("shakes",2.10)
    end
    finish()
  end
  assert(battle.result=="caught")
  check("caught",0,1)
  battle:heal(p)
  battle:begin(p,"bianca")
  dual("trainer")
  battle:tap(120,72,true)
  assert(battle.effect.kind=="challenge")
  while battle.mode=="message" do finish() end
  dual("action")
  battle:tap(64,84,true)
  assert(battle.mode=="moves")
  dual("fight")
  battle:tap(218,160,true)
  assert(battle.mode=="commands")
  battle:tap(30,170,true)
  assert(battle.mode=="bag")
  dual("inventory")
  battle:tap(244,161,true)
  assert(battle.mode=="commands")
  battle:tap(222,170,true)
  assert(battle.mode=="party")
  dual("party")
  battle:tap(210,172,true)
  assert(battle.mode=="commands")
  battle:tap(128,86,true)
  battle:tap(62,60,true)
  assert(battle.mode=="message")
  dual("hit")
  local hero,foe=battle.hero,battle.foe
  for _,id in ipairs({22,33,35,39,43,44,45,46,52,55,116,117,165,346}) do
    local move=battle:move(id)
    battle.effect={kind=move.category==0 and "move" or "hit",source=hero,target=foe,old=foe.hp,move=move}
    battle.elapsed=0
    check("move-"..id,require("src.core.game5.battle.Timing").start(battle.effect)+0.12,1)
  end
  battle.effect,battle.elapsed={kind="faint",target=foe},0
  check("faint",1.36,1)
  check("fainted",0.22,1)
  battle:heal(p)
  battle:begin(p,"trainer",{trainerId=6})
  dual("trainer-regular")
  while battle.mode=="message" do finish() end
  dual("trainer-team")
  battle:begin(p,"wild",{area=5,method=1})
  while battle.mode=="message" do finish() end
  dual("wild-regular")
  p.party[3]=battle:mon(535,13)
  for _,id in ipairs({18,506,513}) do
    battle:heal(p)
    battle:begin(p,"trainer",{trainerId=id})
    while battle.mode=="message" do finish() end
    dual("team-"..id)
    battle:tap(120,72,true)
    if battle.format~=3 then battle:tap(62,60,true) end
    assert(battle.picks and #battle.picks>=2)
    dual("pick-"..id)
    check("pick-single-"..id)
    battle:tap(24,159)
    assert(not battle.picks)
  end
  -- #480 targeted checks: form art, shiny/gender, verified alternate backgrounds,
  -- paired trainers, out-of-range portrait safety, Shift command, ally targeting,
  -- and multi-combatant message/shift/reaction frames.
  local formParty = {
    battle:mon(585, 14), battle:mon(550, 14), battle:mon(555, 14),
  }
  formParty[1].form, formParty[1].shiny = 3, true       -- Winter shiny Deerling
  formParty[2].form, formParty[2].gender = 1, 1         -- Blue-Striped female Basculin
  formParty[3].form = 1                                 -- Zen Mode Darmanitan
  local fp = {name="Test", starter=495, party=formParty, balls=5, potions=2}
  battle:begin(fp, "trainer", {trainerId=506, secondTrainerId=18})
  battle.place = {background=4,terrain=0}
  check("paired-challenge", 0.9, 1)
  while battle.mode=="message" do finish() end
  dual("forms-doubles-cave")
  -- Multi-combatant message + shift + ally-targeting selection
  battle.format = 2
  battle.allies = {formParty[1], formParty[2], formParty[3]}
  battle.enemies = {battle.foes[1], battle.foes[2] or battle:mon(506, 12), battle.foes[3] or battle:mon(509, 12)}
  battle.lanes = {
    [formParty[1]]=1, [formParty[2]]=2, [formParty[3]]=3,
    [battle.enemies[1]]=1, [battle.enemies[2]]=2, [battle.enemies[3]]=3,
  }
  battle.hero, battle.foe = formParty[1], battle.enemies[1]
  battle.canShift, battle.count, battle.cursor = true, 5, 5
  battle.mode = "commands"
  dual("triples-shift-cmd")
  battle.picks = {battle.enemies[1], battle.enemies[2], formParty[2]}
  battle.mode, battle.cursor = "target", 3
  dual("triples-ally-target")
  battle.picks = nil
  battle.mode, battle.message = "message", "Deerling shifted!"
  battle.lanes[formParty[1]], battle.lanes[formParty[2]] = 2, 1
  battle.effect = {kind="shift", source=formParty[1], target=formParty[2], from=1, to=2}
  battle.elapsed = 0.2
  check("triples-shift-anim", 0.05, 1)
  -- Seasonal plain, Cynthia's class 100 portrait and the Elite Four scene.
  battle.place = {background=1,terrain=0,season=4}
  battle.season = 4
  battle.opponent = {id=567, class=100, quotes={}}
  battle.partner = nil
  battle.format, battle.allies, battle.enemies = 0, nil, nil
  battle.effect, battle.elapsed = {kind="challenge"}, 0.9
  check("class100-winter-plain", 0.05, 1)
  battle.place = {background=11,terrain=0}
  battle.opponent = {id=560, class=78, quotes={}}
  check("elite-shauntal-bg", 0.05, 1)
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  if not ok then print(err) else print("Black battle rendering passed") end
  love.event.quit(ok and 0 or 1)
end
