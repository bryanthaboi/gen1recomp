local function heal(g,input)
  local walk,talk=input.walk,input.talk
  walk(184,195)
  assert(g.player.map=="zone:115")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  input.check("Icirrus Center")
  assert(g.player.map=="zone:113")
  input.save()
end

local function throughMountain(g,input)
  local walk,talk,check,save=input.walk,input.talk,input.check,input.save
  assert(g.player.badges[6] and g.player.vars[0x4099]==3)
  assert(g.player.season==4,"The mountain crossing in this driver requires winter.")
  walk(108,304)
  assert(g.player.map=="zone:109")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  check("Mistralton Center")
  assert(g.player.map=="zone:107")
  save()

  walk(115,287)
  check("Route 7 return")
  assert(g.player.map=="zone:337")
  save()
  walk(129,243)
  walk(136,243)
  check("Route 7 call")
  save()
  assert(g.player.vars[0x40e7]==1)
  walk(146,223)
  check("Mountain entrance")
  assert(g.player.map=="zone:198")
  save()

  walk(146,211)
  walk(144,208)
  check("Mountain rival")
  assert(g.battle.result=="win" and g.battle.opponent.id==539)
  save()
  assert(g.player.vars[0x40b4]==2 and g.player.flags[658])
  walk(140,203)
  walk(140,202)
  check("Twist Mountain")
  assert(g.player.map=="zone:200")
  save()
  walk(4,52)
  check("Mountain workers")
  save()
  assert(g.player.vars[0x4096]==1 and g.player.flags[575])
  walk(5,48)
  walk(17,48)
  check("Mountain courtyard")
  assert(g.player.map=="zone:199")
  save()

  walk(14,43)
  walk(12,43)
  walk(12,37)
  walk(9,37)
  walk(9,24)
  walk(11,24)
  walk(11,18)
  walk(14,18)
  walk(14,13)
  walk(43,13)
  check("Winter crossing")
  save()
  walk(43,14)
  check("North passage")
  assert(g.player.map=="zone:201")
  save()
  walk(56,9)
  check("Mountain tunnel")
  assert(g.player.map=="zone:202")
  save()
  walk(49,5)
  walk(49,6)
  walk(50,6)
  walk(50,13)
  walk(52,13)
  check("Mountain departure")
  save()
  assert(g.player.vars[0x40bb]==1)
  walk(60,13)
  walk(60,14)
  walk(61,14)
  check("Icirrus")
  assert(g.player.map=="zone:113" and g.player.x==171 and g.player.y==208)
  save()
  assert(g.player.vars[0x4097]==2 and g.player.flags[579])

  walk(171,207)
  walk(173,207)
  walk(173,206)
  walk(176,206)
  walk(176,196)
  walk(184,196)
  heal(g,input)
end

local function throughSeventh(g,input)
  local walk,check,save=input.walk,input.check,input.save
  local press,wait=input.press,input.wait
  assert(g.player.map=="zone:113" and g.player.vars[0x4097]==2 and g.player.flags[579])
  walk(171,167)
  check("Icirrus Gym")
  assert(g.player.map=="zone:114" and g.player.x==17 and g.player.y==62)
  save()

  local function slide(keys,x,y)
    for key in keys:gmatch(".") do
      press(({u="up",d="down",l="left",r="right"})[key])
      wait()
    end
    assert(g.player.map=="zone:114" and g.player.x==x and g.player.y==y,"ice movement "..keys)
  end
  local function switch(id)
    save()
    assert(g.player.vars[0x4000+id]==1)
  end

  slide("uu",11,58)
  slide("r",22,58)
  slide("rru",24,57)
  slide("uuuul",23,53)
  switch(1)

  slide("l",22,47)
  slide("rrrrrrr",29,47)
  slide("r",45,47)
  slide("r",46,47)
  slide("drr",52,48)
  slide("urur",55,39)
  slide("drrddl",59,49)
  slide("u",59,41)
  switch(2)

  slide("ulll",48,39)
  slide("ullllll",42,38)
  slide("ll",25,38)
  slide("ul",24,37)
  slide("dllllll",10,37)
  slide("ru",13,40)
  slide("uruuuu",14,30)
  slide("ur",15,29)
  switch(3)

  slide("rr",24,29)
  slide("ld",21,26)
  slide("uuullluul",17,19)
  slide("uuuu",17,15)
  for id=212,217 do assert(g.player.defeatedTrainers[id]) end
  save()

  press("z")
  wait()
  check("Seventh badge")
  assert(g.battle.result=="win" and g.battle.opponent.id==131)
  assert(g.player.badges[7] and g.player.vars[0x4097]==3)
  save()
  assert(g.player.vars[0x4035]==790)

  slide("dddddddllllllll",9,22)
  slide("l",15,61)
  slide("rrd",17,62)
  press("down")
  wait()
  check("Icirrus Gym exit")
  assert(g.player.map=="zone:113" and g.player.vars[0x4097]==4 and g.player.flags[578])
  save()
  assert(g.player.x==171 and g.player.y==169 and g.player.vars[0x4035]==790)
end

local function enterTower(g,input)
  local walk,check,save=input.walk,input.check,input.save
  assert(g.player.map=="zone:113" and g.player.badges[7] and g.player.vars[0x4097]==4)
  heal(g,input)
  walk(171,169)
  walk(173,169)
  walk(173,170)
  walk(174,170)
  walk(174,171)
  walk(176,171)
  walk(176,168)
  walk(177,168)
  walk(177,160)
  walk(177,159)
  check("Tower approach")
  assert(g.player.map=="zone:205")
  save()

  walk(179,159)
  walk(179,146)
  check("Tower entrance event")
  assert(g.player.vars[0x40a7]==2)
  save()

  walk(179,142)
  check("Tower door")
  save()

  assert(g.player.vars[0x4035]==790)
  walk(179,141)
  check("Tower floor 1")
  assert(g.player.map=="zone:206" and g.player.vars[0x40a7]==2)
  walk(22,35)
  check("Tower stairs")
  save()
  assert(g.player.vars[0x4035]==790)

  assert(g.player.flags[624])
  walk(22,34)
  check("Tower floor 2")
  assert(g.player.map=="zone:207")
  walk(14,25)
  walk(18,25)
  walk(18,21)
  walk(24,21)
  walk(24,20)
  walk(25,20)
  walk(25,2)
  check("Tower floor 2 event")
  save()

  assert(g.player.vars[0x40a7]==3)
  walk(25,0)
  check("Tower floor 3")
  assert(g.player.map=="zone:208")
  save()
end

local function crossColumns(g,input)
  local walk,check,save=input.walk,input.check,input.save
  local press,wait=input.press,input.wait
  walk(15,24)
  check("Tower columns")
  save()

  assert(g.player.vars[0x40a7]==4)
  walk(13,9)
  check("Under the arch")
  save()
  assert(g.player.upper==nil)
  walk(25,9)
  check("East landing")
  save()

  local function cross(x,upper)
    press("left")
    local from=assert(g.motion and g.motion.from)
    assert(from.x==x and from.y==9 and from.upper==upper and not g:quickSaveAllowed())
    wait()
  end
  cross(25,nil)
  assert(g.player.upper==true)
  walk(13,9)
  check("On the arch")
  save()
  assert(g.player.upper==true)
  walk(6,9)
  cross(6,true)
  assert(g.player.upper==nil)
  walk(1,13)
  check("West stairs")
  save()
  walk(0,13)
  check("Tower floor 4")
  assert(g.player.map=="zone:209" and g.player.rail==0 and g.player.x==2 and g.player.y==0)
  save()
  assert(g.player.rail==0 and not g.player.upper)
end

local function directions(g,input)
  local press,wait=input.press,input.wait
  local buttons={U="up",L="left",R="right",D="down"}
  return function(keys)
    for key,count in keys:gmatch("([ULRD])(%d+)") do
      for _=1,tonumber(count) do
        local p=g.player
        local map,x,y,rail=p.map,p.x,p.y,p.rail
        press(buttons[key])
        wait()
        assert(p.map~=map or p.rail~=rail or p.x~=x or p.y~=y,
          ("stopped at %s %d,%d rail %s heading %s"):format(p.map,p.x,p.y,tostring(p.rail),key))
      end
    end
  end
end

local function summit(g,input)
  local walk,check,save=input.walk,input.check,input.save
  local press,wait=input.press,input.wait
  local move=directions(g,input)
  move("U1 L3 U18 L4 D1 L1 D4 L9")
  check("Tower stepping stones")
  save()

  assert(g.player.rail==22 and g.player.x==0 and g.player.y==0)
  move("U2 L3 U20 L5")
  check("Tower floor 5")
  assert(g.player.map=="zone:210" and g.player.rail==nil)
  save()

  walk(22,15)
  check("Tower confrontation")
  assert(g.player.vars[0x40a7]==5)
  save()

  walk(21,15)
  check("Tower passage")
  assert(g.player.vars[0x40a7]==6)
  save()

  walk(20,15)
  walk(20,25)
  walk(18,25)
  walk(18,24)
  -- The trainer moves into the old path. Plan the remaining walk after the battle.
  walk(14,24)
  check("Guard position")
  save()

  walk(11,24)
  walk(11,19)
  walk(6,19)
  walk(6,9)
  walk(14,9)
  walk(14,2)
  walk(15,2)
  check("Tower guards")
  save()

  for _,id in ipairs({303,612,304,312,302}) do assert(g.player.defeatedTrainers[id]) end
  walk(15,1)
  check("Tower floor 6")
  assert(g.player.map=="zone:211" and g.player.rail==26)
  save()

  move("R22 U3 R14 U3 L10 U3 R16 D3 L14 D3 L1 R6 D3 L10")
  check("Tower floor 7")
  assert(g.player.map=="zone:212" and g.player.x==16 and g.player.y==28 and not g.player.rail)
  save()

  walk(16,25)
  check("Tower landing")
  save()

  assert(g.player.vars[0x40a7]==7)
  walk(16,23)
  walk(22,23)
  walk(22,11)
  walk(13,11)
  check("Tower ambush")
  save()

  assert(g.player.vars[0x40a7]==8)
  for _,id in ipairs({305,306,307,313}) do assert(input.fought[id]) end
  walk(9,11)
  walk(9,17)
  walk(8,17)
  walk(8,24)
  walk(9,24)
  check("Tower summit")
  assert(g.player.map=="zone:213")
  save()

  walk(12,23)
  walk(15,23)
  walk(15,21)
  walk(16,21)
  check("Tower return")
  assert(g.player.map=="zone:205" and g.player.vars[0x40a7]==9)
  save()

  local slot="saves/black/slot1.lua"
  local old=assert(love.filesystem.read(slot))
  press("escape")
  assert(g.mode=="menu")
  press("down")
  press("down")
  assert(g.menu.choice==4)
  press("z")
  assert(g.saveWindow)
  wait()
  assert(not g.saveWindow and old~=love.filesystem.read(slot))
  check("Summit menu save")
end

local function fly(g,input,id)
  local press,wait,awaitMode,check,save=input.press,input.wait,input.awaitMode,input.check,input.save
  local field=require("src.core.game5.Services")
  assert(field.canUse(g.player,19))
  press("escape")
  awaitMode("menu")
  assert(g.menu.choice==1)
  press("z")
  awaitMode("party")
  press("tab")
  awaitMode("services")
  press("up")
  assert(g.service.rows[g.service.index]=="Fly")
  press("z")
  local stops=field.destinations(g)
  local listed=false
  for _,stop in ipairs(stops) do listed=listed or stop.zone==id end
  assert(listed)
  for _,place in ipairs(g.service.places) do
    if place.zone==id then g.service.cx,g.service.cy=place.snapX,place.snapY end
  end
  for _=1,8 do g:update(1/60) end
  assert(g.service.place.zone==id)
  press("z")
  wait()
  check("Fly")
  assert(g.player.map==g.field:mapName(id))
  save()
end

-- Neither existing party member can use HM02. Look for Woobat in
-- the mountain, throw a ball from the Bag and teach the caught member.
local function returnToNimbasa(g,input)
  local press,wait,awaitMode=input.press,input.wait,input.awaitMode
  local walk,check,save=input.walk,input.check,input.save
  assert(g.player.badges[7] and g.player.vars[0x40a7]==9)
  walk(177,159)
  walk(177,160)
  check("Icirrus return")
  assert(g.player.map=="zone:113")
  save()

  heal(g,input)

  walk(176,196)
  walk(176,206)
  walk(173,206)
  walk(173,207)
  walk(171,207)
  walk(171,208)
  walk(170,208)
  check("Mountain return")
  assert(g.player.map=="zone:202")
  save()

  local initial=#g.player.party
  assert(g.player.map=="zone:202" and g.player.inventory[421])
  for _=1,2400 do
    press(g.player.x==60 and "left" or "right")
    wait(527)
    assert(g.player.map=="zone:202" and g.player.y==14)
    if #g.player.party>initial then
      assert(g.battle.cave and g.battle.result=="caught")
      break
    end
  end
  local mon=assert(g.player.party[initial+1],"no catch")
  assert(mon.id==527)
  check("Mountain catch")
  save()

  local field=require("src.core.game5.Services")
  press("escape")
  awaitMode("menu")
  press("down")
  assert(g.menu.choice==2)
  press("z")
  awaitMode("bag")
  for _=1,#g.items do
    if g.items[g.cursor]==421 then break end
    press("down")
  end
  assert(g.items[g.cursor]==421)
  press("z")
  if g.bagDetail then press("z") end
  awaitMode("party")
  for _=1,initial do press("down") end
  assert(g.player.party[g.cursor].id==527)
  press("z")
  if #g.player.party[initial+1].moves==4 then
    awaitMode("services")
    press("down")
    press("z")
  end
  wait()
  check("Learn Fly")
  assert(field.canUse(g.player,19))
  save()

  walk(61,14)
  check("Mountain exit")
  assert(g.player.map=="zone:113")
  save()

  fly(g,input,62)
  assert(g.player.x==406 and g.player.y==469 and field.canUse(g.player,19))
end

local function throughCastle(g,input)
  local walk,check,save=input.walk,input.check,input.save
  local useOnLead,wait=input.useOnLead,input.wait
  assert(g.player.map=="zone:62" and g.player.vars[0x40a7]==9)
  walk(429,479)
  check("South gate")
  assert(g.player.map=="zone:90")
  walk(4,14)
  check("Route 4 return")
  assert(g.player.map=="zone:326")
  save()

  walk(403,511)
  check("Desert approach")
  assert(g.player.map=="zone:157")
  save()

  walk(370,488)
  check("Desert gate")
  assert(g.player.map=="zone:159")
  walk(4,1)
  check("Desert Resort")
  assert(g.player.map=="zone:158")
  save()

  walk(61,31)
  check("Castle stairs")
  save()

  walk(61,30)
  check("Castle arrival")
  save()

  assert(g.player.vars[0x409d]==2 and g.player.vars[0x409e]==1)
  walk(61,29)
  check("Relic Castle")
  assert(g.player.map=="zone:160")
  save()

  walk(24,18)
  walk(12,18)
  walk(12,15)
  walk(12,13)
  walk(6,13)
  walk(6,18)
  check("Castle west stairs")
  save()

  assert(g.player.vars[0x409e]==1)
  walk(7,20)
  check("Castle lower stairs")
  assert(g.player.map=="zone:161")
  save()

  walk(20,19)
  check("Castle passage")
  save()

  assert(g.player.vars[0x40bd]==1)
  walk(20,20)
  walk(26,20)
  walk(26,16)
  check("First sand pit")
  assert(g.player.map=="zone:162")
  save()

  walk(22,15)
  walk(9,15)
  walk(9,22)
  walk(11,22)
  check("Second sand pit")
  assert(g.player.map=="zone:163")
  save()

  walk(11,19)
  walk(10,21)
  walk(10,23)
  walk(8,23)
  check("Third sand pit")
  assert(g.player.map=="zone:164")
  save()

  for _=1,3 do
    local p=g.player
    if p.party[1].hp>=p.party[1].maxHp or (p.inventory[155] or 0)<1 then break end
    useOnLead(155)
    wait()
  end
  -- Earlier fights may have used up the berries.
  for _=1,2 do
    local p=g.player
    if p.party[1].hp>=p.party[1].maxHp or (p.inventory[30] or 0)<1 then break end
    useOnLead(30)
    wait()
  end
  check("Castle recovery")
  save()

  walk(9,21)
  check("Castle return")
  assert(input.fought[224] and input.fought[227])
  assert(g.player.map=="zone:158" and g.player.vars[0x409f]==1)
  save()
end

local function throughBridge(g,input)
  local walk,talk,press,wait=input.walk,input.talk,input.press,input.wait
  local check,save=input.check,input.save
  -- Follow the same ice stops as a tap, one ordinary directional input
  -- per step or slide. Wait for encounters and scripts after each input.
  local function iceWalk(x,y)
    local p=g.player
    local target={map=p.map,x=x,y=y}
    local route=require("src.core.game5.field.Route").plan(g,target)
    assert(route and not route.short,"unreachable "..x..","..y.." in "..p.map)
    for i=2,#route.nodes do
      local node=route.nodes[i]
      press(node.dir)
      wait()
      assert(p.map==target.map and p.x==node.x and p.y==node.y,
        ("unexpected stop in %s at %d,%d"):format(p.map,p.x,p.y))
    end
  end

  assert(g.player.vars[0x409f]==1)
  walk(82,83)
  check("Desert exit")
  assert(g.player.map=="zone:159")
  walk(4,14)
  check("Route 4 approach")
  assert(g.player.map=="zone:157")
  save()

  fly(g,input,16)

  assert(g.player.vars[0x4092]==6)
  walk(637,597)
  check("Nacrene Center")
  assert(g.player.map=="zone:20")
  walk(7,12)
  talk("up")
  assert(g.player.party[1].hp==g.player.party[1].maxHp)
  walk(7,19)
  check("Nacrene return")
  assert(g.player.map=="zone:16")
  save()

  walk(644,587)
  check("Museum approach")
  walk(644,586)
  check("Museum meeting")
  save()

  assert(g.player.x==644 and g.player.y==585)
  assert(g.player.vars[0x4092]==7 and g.player.flags[614] and g.player.flags[739])
  assert(g.player.inventory[616]==1)

  fly(g,input,113)

  assert(g.player.season==4)
  iceWalk(210,192)
  press("up")
  wait()
  check("Route 8")
  assert(g.player.map=="zone:345")
  save()

  iceWalk(242,180)
  check("Route 8 gate")
  save()

  walk(243,180)
  check("Route 8 rival")
  assert(g.battle.result=="win" and g.battle.opponent.id==494)
  save()

  assert(g.player.vars[0x40cb]==1)
  walk(244,180)
  check("Tubeline gate")
  assert(g.player.map=="zone:347")
  walk(15,8)
  check("Tubeline Bridge")
  assert(g.player.map=="zone:254")
  save()

  walk(16,50)
  check("Bridge meeting")
  save()

  assert(g.player.vars[0x40a4]==1)
  walk(16,32)
  check("East gate")
  assert(g.player.map=="zone:349")
  walk(14,8)
  check("Route 9")
  assert(g.player.map=="zone:348")
  save()
end

local function throughCity(g,input)
  local walk,talk,check,save=input.walk,input.talk,input.check,input.save
  walk(361,175)
  check("Route 9 approach")
  save()

  walk(362,175)
  check("Route 9 trainer")
  assert(g.battle.result=="win" and g.battle.opponent.id==181)
  save()

  walk(377,175)
  check("Opelucid gate")
  assert(g.player.map=="zone:131")
  walk(15,5)
  check("Opelucid City")
  assert(g.player.map=="zone:120")
  save()

  walk(395,175)
  check("Opelucid gathering")
  assert(g.player.vars[0x40a8]==1)
  save()

  walk(418,167)
  check("Opelucid escort")
  assert(g.player.vars[0x40a8]==2)
  save()

  walk(418,162)
  check("Opelucid house")
  assert(g.player.vars[0x40a8]==3)
  walk(418,159)
  check("Gym access")
  assert(g.player.map=="zone:123" and g.player.vars[0x40a8]==4 and g.player.flags[620])
  save()

  walk(8,14)
  check("Opelucid return")
  assert(g.player.map=="zone:120")
  walk(425,172)
  assert(g.player.map=="zone:122")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  assert(g.player.x==425 and g.player.y==173)
  check("Opelucid Center")
  assert(g.player.map=="zone:120")
  save()
end

local function restock(g,input)
  local walk,press,wait=input.walk,input.press,input.wait
  local awaitMode,tick=input.awaitMode,input.tick
  walk(9,16)
  press("right")
  press("z")
  local function advance(mode)
    for _=1,2000 do
      if g.mode==mode and not (mode=="field" and g.script) then return end
      if g.mode=="dialogue" then press("z") elseif g.mode=="services" then press("x") else tick() end
    end
    error("expected "..mode.." at the counter")
  end
  advance("services")
  press("z")
  awaitMode("services")
  local name=g.text:get(54,25)
  for _=1,#g.service.rows do
    if g.service.rows[g.service.index]:sub(1,#name)==name then break end
    press("down")
  end
  assert(g.service.rows[g.service.index]:sub(1,#name)==name)
  press("z")
  local n=g.player.inventory[25] or 0
  for _=1,11 do press("down") end
  press("z")
  awaitMode("confirm")
  if g.cursor==2 then press("up") end
  press("z")
  advance("services")
  advance("field")
  wait()
  input.check("Restock")
  assert(g.player.inventory[25]==n+12)
  input.save()
end

local function throughEighth(g,input)
  local walk,talk,press,wait=input.walk,input.talk,input.press,input.wait
  local check,save=input.check,input.save
  local useOnLead=input.useOnLead
  local move=directions(g,input)
  local function gym()
    walk(405,144)
    check("Opelucid Gym")
    assert(g.player.map=="zone:121" and g.player.x==27 and g.player.y==49)
    save()
  end
  local function potion()
    local lead=g.player.party[1]
    if lead.hp<lead.maxHp then
      useOnLead(25)
      wait()
      assert(lead.hp==lead.maxHp)
    end
  end
  local function pad(path,x,y,upper)
    move(path)
    local p=g.player
    assert(p.map=="zone:121" and p.x==x and p.y==y and p.upper==upper and p.rail==nil)
    save()
    assert(g.player.upper==upper)
  end

  -- Defeat the first two trainers, then return to the Center. Entering
  -- the Gym again resets the arms, so press the first switch again.
  local arms={
    "U10 R7 D5 R11 U24 R6 U7 L6",
    "L4 U10 L12 D1 L1 D5 R3 D3 R1 D1 R2",
    "R5 U26 R11 D20 L13 D7 L7",
    "L4 U1 D9 L18 U7 R6",
    "R5 U10 R11 U1 R1 U8 L6 U1 L9 U1 D23 L6",
    "L4 D1 U36 R14 D22 L6",
    "L4 D10 L12 U1 L1 U9 R6",
    "R5 U36 R14 D22 L6",
    "L4 D10 R11 U1 R6 D1 R5 D5 R11 U24 R6 U7 L6",
    "L4 U1 D9 R6 U7 L6",
    "L4 U26 R11 D20 L13 D7 L7",
    "L4 U27",
  }
  local first=arms[1]
  gym()
  pad(first,47,22)
  assert(input.fought[270] and input.fought[265])
  move("L4 U1 D33 L12 U5 L5 D1 L1 D7 L1 D2")
  assert(g.player.x==27 and g.player.y==49)
  press("down")
  wait()
  check("Opelucid supplies")
  assert(g.player.map=="zone:120")
  walk(425,172)
  assert(g.player.map=="zone:122")
  walk(7,12)
  talk("up")
  assert(g.player.party[1].hp==g.player.party[1].maxHp)
  save()

  restock(g,input)
  walk(7,19)
  check("Return from supplies")
  assert(g.player.map=="zone:120")
  gym()
  pad(first,47,22)
  pad(arms[2],37,22)
  potion()
  pad(arms[3],32,27,true)
  potion()
  pad(arms[4],22,27,true)
  g=input.reopen()
  move=directions(g,input)
  assert(g.player.map=="zone:121" and g.player.x==22 and g.player.y==27 and g.player.upper)
  local actor=assert(g.player.services.objects[g.player.map][9])
  assert(actor.rail==40 and actor.x==3 and actor.y==0 and actor.dir=="up")
  potion()
  pad(arms[5],17,29)

  -- The trainer walks into the next tile after the battle. Turn back
  -- there. A loss returns us to the Center and resets the puzzle.
  local function eastTrainer()
    potion()
    move("L4 D1 U36 R23 D1 R6 D9 L11 D32")
    for _=1,16 do
      press("right")
      wait()
      -- At (38,41) one more Right can start the encounter.
      if g.player.map~="zone:121" then break end
    end
    assert(g.battle.opponent and g.battle.opponent.id==275)
    check("East trainer")
    save()
  end
  eastTrainer()
  if g.battle.result=="lose" then
    assert(g.player.map=="zone:122")
    walk(7,19)
    gym()
    for i=1,5 do move(arms[i]) end
    save()
    eastTrainer()
  end
  assert(g.battle.result=="win" and g.player.map=="zone:121")
  if g.player.x==39 then move("L1") end
  assert(g.player.x==38 and g.player.y==41)
  potion()
  move("L14 U13 L18 U7 R6")
  move("R5 D9 L18 U7 R6")
  pad(arms[5],17,29)
  pad(arms[7],7,29)
  potion()
  pad(arms[8],17,29)
  for i=9,#arms do move(arms[i]) end
  assert(g.player.x==27 and g.player.y==3)
  save()

  -- Recover PP via the return warp behind the leader.
  local function leave()
    move("R1 U2 L1 U1")
    assert(g.player.map=="zone:121" and g.player.x==26 and g.player.y==46)
    walk(27,49)
    press("down")
    wait()
    check("Opelucid exit")
    assert(g.player.map=="zone:120")
    save()
  end
  leave()
  walk(425,172)
  assert(g.player.map=="zone:122")
  walk(7,12)
  talk("up")
  walk(7,19)
  gym()
  for _,path in ipairs(arms) do move(path) end
  check("Return to leader")
  assert(g.player.x==27 and g.player.y==3)
  save()
  math.randomseed(5)
  talk("up")
  check("Opelucid leader")
  assert(g.battle.result=="win" and g.battle.opponent.id==133 and g.player.badges[8])
  save()
  g=input.reopen()
  move=directions(g,input)
  assert(g.player.badges[8])
  leave()
end

local function throughRoad(g,input)
  local walk,talk,press,wait=input.walk,input.talk,input.press,input.wait
  local check,save,awaitMode=input.check,input.save,input.awaitMode
  local move=directions(g,input)
  local function recover()
    walk(425,172)
    assert(g.player.map=="zone:122")
    walk(7,12)
    talk("up")
    for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
    save()
  end
  local function approach()
    walk(7,19)
    walk(430,134)
    assert(g.player.map=="zone:132")
    if g.player.vars[0x40b8]==2 then walk(5,11) end
    walk(5,1)
    assert(g.player.map=="zone:355" and g.player.vars[0x40b8]==3)
  end

  recover()
  approach()
  walk(446,120)
  walk(460,120)
  walk(467,120)
  assert(input.fought[158] and input.fought[179])
  local function potion()
    local lead=g.player.party[1]
    if lead.hp<lead.maxHp then
      input.useOnLead(25)
      wait()
      assert(lead.hp==lead.maxHp)
    end
  end
  potion()
  walk(476,118)
  save()

  -- Give the Lucky Egg through the party menu and train west of the rival.
  if g.player.party[1].item~=231 then
    press("escape")
    awaitMode("menu")
    assert(g.menu.choice==1)
    press("z")
    awaitMode("party")
    press("tab")
    awaitMode("services")
    press("down")
    press("z")
    local name=g.text:get(54,231)
    for _=1,#g.service.rows do
      if g.service.rows[g.service.index]:sub(1,#name)==name then break end
      press("down")
    end
    assert(g.service.rows[g.service.index]:sub(1,#name)==name)
    press("z")
    wait()
  end
  assert(g.player.party[1].item==231)
  walk(438,119)
  walk(438,118)
  local function refresh(shop)
    walk(431,127)
    assert(g.player.map=="zone:132")
    walk(5,14)
    assert(g.player.map=="zone:120")
    recover()
    if shop then restock(g,input) end
    approach()
    walk(438,119)
    walk(438,118)
    save()
  end
  local function trainForRival(level)
    for _=1,16 do
      if g.player.party[1].level>=level then break end
      input.setTraining(true)
      for _=1,2400 do
        local m=g.player.party[1]
        if m.level>=level or m.hp<110 or m.moves[1].pp<=2 or m.status and m.status~=0 then break end
        press(g.player.x==438 and "left" or "right")
        wait()
        assert(m.hp>0 and g.player.map=="zone:355" and g.player.y==118)
      end
      input.setTraining(false)
      refresh(false)
    end
    assert(g.player.party[1].level>=level and g.player.party[1].moves[3].id==437)
    walk(438,119)
    walk(446,120)
    walk(460,120)
    walk(467,120)
    walk(476,118)
    save()
  end
  refresh(true)
  trainForRival(63)
  for attempt=1,3 do
    walk(477,118)
    check("Route 10 rival")
    assert(g.battle.opponent and g.battle.opponent.id==588)
    if g.battle.result~="lose" or attempt==3 then break end
    assert(g.player.map=="zone:122")
    press("f2")
    wait()
    assert(g.hint=="Game loaded" and g.player.map=="zone:355"
      and g.player.x==476 and g.player.y==118)
  end
  if g.battle.result=="lose" then
    -- Walk back from the Center and train further if the rival still wins.
    assert(g.player.map=="zone:122")
    approach()
    walk(438,119)
    walk(438,118)
    save()
    trainForRival(67)
    walk(477,118)
    check("Route 10 rematch after training")
  end
  assert(g.player.map=="zone:355" and g.battle.result=="win" and g.battle.opponent.id==588)
  save()
  assert(g.player.vars[0x40b8]==4 and g.player.flags[594])
  potion()
  walk(498,107)
  assert(g.player.map=="zone:356" and input.fought[99])
  save()
  for i=1,8 do
    assert(g.player.map=="zone:"..(355+i) and g.player.badges[i])
    walk(15,8)
    check("Gate "..i)
    assert(g.player.flags[135+i] and g.player.map=="zone:"..(356+i))
  end
  walk(15,3)
  assert(g.player.map=="zone:214" and g.player.rail==0)
  save()

  local function leg(keys,zone)
    move(keys)
    check("Victory Road "..zone)
    assert(g.player.map=="zone:"..zone)
    save()
  end
  leg("U4",215)
  leg("U8 R1 U7 R3",216)
  leg("D2 L5 D1 L3 D5",214)
  assert(g.player.rail==13 and g.player.x==5 and g.player.y==-1)
  move("R1")
  assert(g.player.vars[0x40cf]==1)
  -- Walk around the demonstration landing and slide down the next slope.
  leg("R2 D1 R5 D3 R16 U1",220)
  leg("U2 R5 U3 R2 U1 R1 U1 R2 U6 L11 D5 L1",219)
  leg("U2 L1 U8 L2",221)
  potion()
  leg("D3 R2 D3",214)
  assert(input.fought[246])
  potion()
  leg("L18 U1",223)
  leg("U2 L4 U1 L1 U1 L2 U2 L1 U3 R4 D2 R1",224)
  leg("U1 R1 U4 L2 U1 L1 U1 L5 U5 R2 U4 R7 D2 R1 D2 R1",225)
  leg("U1 R2 U7 L1",226)
  leg("D2 R6 D4",214)
  assert(g.player.rail==54)
  leg("R6 D4 R6 U1",227)
  leg("U8 R6 U1 R1 U6 L3 U11 L1 U2 L2",228)
  leg("L3 D6",214)
  assert(g.player.rail==61 and g.player.x==3 and g.player.y==-1)
  leg("L5 U2",136)
end

-- Build a team on the summit side before accepting the one-way challenge.
-- The two new party slots can arrive in either order.
local function throughLeague(g,input)
  local move=directions(g,input)
  local walk,press,wait,talk=input.walk,input.press,input.wait,input.talk
  local check,save,awaitMode=input.check,input.save,input.awaitMode
  local function center()
    walk(32,51)
    walk(21,51)
    walk(19,47)
    assert(g.player.map=="zone:146" and g.player.returnPoint==12)
    walk(7,12)
    talk("up")
    for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
    save()
  end
  local function approach(y)
    walk(7,19)
    walk(21,51)
    walk(32,51)
    walk(32,y)
  end
  local function cave()
    approach(57)
    walk(32,58)
    assert(g.player.map=="zone:214" and g.player.rail==60)
    move("R1 D1 R4 U1")
    assert(g.player.map=="zone:228" and g.player.x==9 and g.player.y==9)
    save()
  end
  local function retreat()
    walk(9,9)
    move("D1 L5 U2")
    assert(g.player.map=="zone:136")
    center()
  end
  local function party(id)
    for i,m in ipairs(g.player.party) do if m.id==id then return i end end
  end
  local function selectMon(i)
    press("escape")
    awaitMode("menu")
    for _=1,6 do
      if g.menu.choice==1 then break end
      press("up")
    end
    assert(g.menu.choice==1)
    press("z")
    awaitMode("party")
    for _=2,i do press("down") end
    assert(g.cursor==i)
  end
  local function lead(id)
    local i=assert(party(id))
    if i==1 then return end
    selectMon(i)
    press("z")
    wait()
    assert(g.player.party[1].id==id)
  end
  local function pace()
    press(g.player.x==9 and "left" or "right")
    wait()
    assert(g.player.map=="zone:228" and g.player.y==9)
  end
  center()
  cave()
  input.battleKeys(function(b)
    if b.kind~="wild" or party(b.foe.id) or b.foe.id~=525 and b.foe.id~=632 then return end
    if b.mode=="commands" and b.hero.hp>=60 and (g.player.inventory[2] or 0)>0 then
      local weak=b.foe.hp<=b.foe.maxHp*(b.foe.id==525 and 0.9 or 0.48)
      return b.cursor==(weak and 2 or 1) and "z" or "left"
    elseif b.mode=="bag" then return b.ballId==2 and "z" or "right" end
  end)
  for _=1,3200 do
    if party(525) and party(632) then break end
    assert((g.player.inventory[2] or 0)>0,"out of Ultra Balls")
    local m=g.player.party[1]
    if m.hp<60 or m.moves[1].pp<=1 then retreat() cave() end
    pace()
  end
  assert(party(525) and party(632))
  check("Summit catches")
  retreat()

  -- Move the Lucky Egg from Serperior to Durant.
  assert(g.player.party[1].item==231)
  selectMon(1)
  press("tab")
  awaitMode("services")
  press("down")
  press("down")
  press("z")
  wait()
  lead(632)
  selectMon(1)
  press("tab")
  awaitMode("services")
  press("down")
  press("z")
  local name=g.text:get(54,231)
  for _=1,#g.service.rows do
    if g.service.rows[g.service.index]:sub(1,#name)==name then break end
    press("down")
  end
  assert(g.service.rows[g.service.index]:sub(1,#name)==name)
  press("z")
  wait()
  assert(g.player.party[1].item==231)
  input.battleKeys(function(b)
    if b.mode=="learn" and b.candidate.id==404 then return "z" end
    if b.kind=="wild" and (b.foe.id==525 or b.foe.id==527) then
      if b.mode=="commands" then return "z" end
      if b.mode=="moves" then
        local slot=b.foe.id==527 and 3 or 4
        return b.cursor==slot and "z" or "right"
      end
    end
  end)
  for _=1,24 do
    if g.player.party[1].level>=55 then break end
    cave()
    for _=1,2400 do
      local m=g.player.party[1]
      assert(m.hp>0)
      if m.level>=55 or m.hp<math.max(60,m.maxHp*0.55) or m.moves[4].pp<=2
          or m.moves[3].pp<=2 or m.status and m.status~=0 then break end
      pace()
    end
    retreat()
  end
  assert(g.player.party[1].level>=55 and g.player.party[1].moves[1].id==404)
  lead(497)
  approach(49)
  move("U1")
  assert(g.player.vars[0x40a1]==1)
  move("U3")
  assert(g.player.map=="zone:137" and g.player.x==31 and g.player.y==50)
  save()
  move("U5")
  press("z")
  wait()
  assert(g.player.map=="zone:137" and g.player.y==45,"statue opened before victories")
  move("D3")

  input.battleKeys(function(b)
    if b.mode=="party" then
      for _,id in ipairs({525,632,497,527,506}) do
        local i=party(id)
        local m=g.player.party[i]
        if m and m.hp>0 and m~=b.hero then return b.cursor==i and "z" or "right" end
      end
    end
    if b.mode~="moves" then return end
    local slot
    if b.hero.id==632 then
      if g.player.map=="zone:142" then slot=4
      elseif g.player.map=="zone:140" or b.foe.id==561 then slot=3
      else slot=b.hero.moves[1].pp>0 and 1 or 2 end
    elseif b.hero.id==525 then slot=3
    elseif b.hero.id==497 and (b.foe.id==609 or b.hero.moves[1].pp==0) then slot=3 end
    if slot and b.hero.moves[slot].pp>0 then return b.cursor==slot and "z" or "right" end
  end)
  local function room(id,keys,trainer,pad)
    local flag=0x969+id-140
    assert(not g.player.flags[flag])
    move(keys)
    assert(g.player.map=="zone:"..id and g.player.y==29)
    move("U4")
    assert(g.player.vars[0x4000]==1 and g.player.y==(id%2==0 and 13 or 12))
    move(id==142 and "U2" or id==140 and "U4" or "U3")
    save()
    press("z")
    wait()
    check("League trainer "..trainer)
    assert(g.battle.result=="win" and g.battle.opponent.id==trainer)
    save()
    assert(g.player.flags[flag] and g.player.vars[0x400a]==555)
    move(pad)
    assert(g.player.map=="zone:137" and g.player.x==31 and g.player.y==48)
    assert(g.player.flags[flag] and (g.player.vars[0x400a] or 0)==0)
    save()
  end
  local function healLead()
    local m=g.player.party[1]
    if m.hp==m.maxHp then return end
    input.useOnLead(m.hp==0 and 29 or 25)
    wait()
    assert(m.hp==m.maxHp)
  end
  room(140,"L8 U9",228,"R3 U1")
  healLead()
  room(142,"R8 U9",229,"R2 U3")
  healLead()
  lead(632)
  healLead()
  room(143,"U3 R2 U6 R4 U7",231,"R3")
  healLead()
  room(141,"U3 L2 U6 L4 U7",230,"R3 U1")
  input.battleKeys(nil)
  g=input.reopen()
  assert(g.player.map=="zone:137" and g.player.x==31 and g.player.y==48 and g.player.returnPoint==12)
  for flag=0x969,0x96c do assert(g.player.flags[flag]) end
  move=directions(g,input)
  move("U3")
  press("z")
  wait()
  check("League stairs")
  assert(g.player.map=="zone:138" and g.player.x==30 and g.player.y==83 and g.player.dir=="down")
  save()
end

local function throughCastleStairs(g,input)
  local walk,talk,check,save=input.walk,input.talk,input.check,input.save
  assert(g.player.x==30 and g.player.y==83 and g.player.dir=="down")
  walk(31,2)
  assert(g.player.map=="zone:144")
  walk(16,12)
  check("Castle rise")
  save()
  assert(g.player.vars[0x40a2]==1 and g.player.vars[0x4032]==548)
  walk(16,9)
  walk(14,9)
  walk(14,1)
  walk(14,0)
  assert(g.player.map=="zone:139")
  walk(30,11)
  assert(g.player.map=="zone:264")
  save()
  walk(43,4)
  assert(g.player.map=="zone:265")
  walk(16,16)
  assert(g.player.vars[0x40a6]==1)
  walk(22,8)
  assert(g.player.map=="zone:267")
  walk(8,17)
  talk("up")
  check("Castle attendant")
  for _,mon in ipairs(g.player.party) do
    assert(mon.hp==mon.maxHp)
    for _,m in ipairs(mon.moves) do assert(m.pp==g.battle:move(m.id).pp) end
  end
  save()
  walk(9,20)
  assert(g.player.map=="zone:265")
  walk(42,8)
  assert(g.player.map=="zone:269")
  walk(4,13)
  assert(g.player.vars[0x40d4]==1)
end

local function throne(g,input)
  local walk=input.walk
  walk(6,8)
  assert(g.player.map=="zone:273")
  walk(42,8)
  assert(g.player.map=="zone:277")
  if (g.player.vars[0x40dc] or 0)==0 then walk(24,9) end
  assert(g.player.vars[0x40dc]==1)
  walk(24,8)
  assert(g.player.map=="zone:278")
  if (g.player.vars[0x40b6] or 0)==0 then walk(16,47) end
  walk(16,43)
  input.check("Throne room")
  input.save()
end

local function firstClear(g,input)
  local walk,talk,press,wait=input.walk,input.talk,input.press,input.wait
  if g.player.map=="zone:138" then
    throughCastleStairs(g,input)
    throne(g,input)
  end
  assert(g.player.vars[0x40b6]==1 and g.player.inventory[1]==1 and #g.player.party==5)
  press("up")
  wait()
  assert(g.player.vars[0x40b6]==2 and g.player.x==16 and g.player.y==40)
  input.save()
  local rematch=false
  input.battleKeys(function(b)
    if b.kind=="wild" and b.foe.id==643 then
      if b.mode=="commands" then return b.cursor==2 and "z" or "left" end
      if b.mode=="bag" then return b.ballId==1 and "z" or "right" end
    end
    if b.mode=="party" then
      local order=rematch and {643,632,497,525,527,506} or {497,632,525,527,506,643}
      for _,id in ipairs(order) do
        for i,m in ipairs(g.player.party) do
          if m.id==id and m.hp>0 and m~=b.hero then return b.cursor==i and "z" or "right" end
        end
      end
    end
    if b.mode~="moves" then return end
    local hero,foe=b.hero.id,b.foe.id
    local slot
    if hero==643 then slot=(foe==644 or rematch and foe==635) and 1 or 4
    elseif hero==632 then
      slot=(foe==563 or foe==609) and 3 or (foe==584 or foe==567) and 4 or 1
    elseif hero==525 then slot=3
    elseif hero==497 and (foe==625 or foe==635 or foe==601) then slot=3
    elseif hero==527 then slot=2 end
    if slot and b:canUse(b.hero,b.hero.moves[slot]) then return b.cursor==slot and "z" or "right" end
  end)
  press("z")
  wait()
  assert(g.player.flags[0x133] and g.player.caught["643"] and #g.player.party==6)
  assert(input.fought[587] and input.fought[232])
  if g.battle.result=="lose" then
    local p=g.player
    assert(p.map=="zone:146" and p.x==7 and p.y==12 and p.returnPoint==12)
    assert(p.vars[0x40b6]==5 and p.party[1].id==643 and p.party[1].ball==1)
    input.save()
    g=input.reopen()
    walk(4,15)
    talk("up")
    assert(g.player.map=="zone:272" and g.player.x==9 and g.player.y==8)
    walk(9,20)
    assert(g.player.map=="zone:269")
    throne(g,input)
    assert(g.player.vars[0x40b6]==5)
    -- Lead with Serperior and keep Reshiram for the second half.
    press("escape")
    input.awaitMode("menu")
    assert(g.menu.choice==1)
    press("z")
    input.awaitMode("party")
    for _=1,#g.player.party do
      if g.player.party[g.cursor].id==497 then break end
      press("down")
    end
    press("z")
    wait()
    assert(g.player.party[1].id==497)
    input.save()
    rematch=true
    press("up")
    wait()
  end
  input.battleKeys(nil)
  input.check("First clear")
  assert(g.battle.result=="win" and g.battle.opponent.id==232 and g.player.postgame)
end

return function(g,input)
  if g.player.map=="zone:138" or g.player.map=="zone:278" then return firstClear(g,input) end
  if g.player.map=="zone:136" then return throughLeague(g,input) end
  if g.player.map=="zone:120" and g.player.badges[8] then return throughRoad(g,input) end
  if g.player.map=="zone:158" then throughBridge(g,input) end
  if g.player.map=="zone:348" then throughCity(g,input) end
  if g.player.map=="zone:120" then return throughEighth(g,input) end
  if g.player.map=="zone:205" then returnToNimbasa(g,input) end
  if g.player.map=="zone:62" then return throughCastle(g,input) end
  if g.player.map=="zone:107" then throughMountain(g,input) end
  if not g.player.badges[7] then throughSeventh(g,input) end
  enterTower(g,input)
  crossColumns(g,input)
  summit(g,input)
end
