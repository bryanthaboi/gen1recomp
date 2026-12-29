-- Play the postgame from a disposable copy of the first clear earned by
-- test_black_progress. All party, training, travel and item choices use input.
local function hometown(g,input)
  local walk,talk,save=input.walk,input.talk,input.save
  local p=g.player
  assert(p.postgame and p.credits==1 and p.flags[0x960] and not p.nationalDex)
  assert(p.map=="bedroom" and p.x==5 and p.y==6 and p.dir=="down")
  walk(9,2)
  assert(p.map=="home" and p.inventory[447]==1 and p.vars[0x4085]==3)
  save()
  walk(5,5)
  talk("right")
  walk(2,2)
  assert(g.player.map=="bedroom")
  walk(9,2)
  assert(g.player.map=="home" and g.player.inventory[447]==1)
  walk(5,10)
  assert(g.player.map=="town" and g.player.nationalDex and g.player.vars[0x4080]==5)
  save()
  walk(782,748)
  assert(g.player.map=="home")
  walk(5,5)
  talk("right")
  local records=g.player.services.postgame.records
  assert(records[0x48]==1)
  talk("right")
  assert(g.player.services.postgame.records[0x48]==1)
  walk(5,10)
  assert(g.player.map=="town" and g.player.nationalDex and g.player.inventory[447]==1)
  walk(777,740)
  assert(g.player.map=="lab")
  save()
  walk(12,8)
  talk("up")
  -- Member 866 entry 2 brings Bianca here after the second ending.
  assert(g.player.flags[0x331] and not g.player.flags[0x15f])
  assert(not next(input.fought))
  walk(3,11)
  assert(g.player.map=="town")
  input.check("Home and lab")
  save()
end

local function east(g,input)
  local walk,talk,save=input.walk,input.talk,input.save
  local press,wait,awaitMode=input.press,input.wait,input.awaitMode
  local function fly(id)
    local field=require("src.core.game5.Services")
    assert(field.canUse(g.player,19))
    press("escape")
    awaitMode("menu")
    assert(g.menu.choice==1)
    press("z")
    awaitMode("party")
    press("tab")
    awaitMode("services")
    for _=1,3 do press("down") end
    assert(g.service.index==4 and g.service.rows[g.service.index]=="Fly")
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
    input.check("Fly")
    assert(g.player.map==g.field:mapName(id))
    save()
  end
  fly(120)
  walk(447,174)
  assert(g.player.map=="zone:133")
  walk(15,5)
  assert(g.player.map=="zone:365")
  save()
  walk(464,174)
  if not input.fought[440] then talk("up") end
  assert(input.fought[440] and g.battle.result=="win")
  save()
  input.fought[440]=nil
  talk("up")
  assert(not input.fought[440])
  walk(456,169)
  local before=g.player.inventory[25] or 0
  talk("up")
  assert(g.player.flags[1201] and g.player.inventory[25]==before+1)
  input.check("Route 11 trainer and pickup")
  walk(454,175)
  assert(g.player.map=="zone:133")
  walk(1,5)
  assert(g.player.map=="zone:120")
  walk(425,172)
  walk(7,12)
  talk("up")
  walk(7,19)
  save()
  fly(136)
  for flag=0x969,0x96c do assert(not g.player.flags[flag],"previous League win after Fly") end
  walk(19,47)
  assert(g.player.map=="zone:146")
  walk(7,12)
  talk("up")
  save()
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

return function(g,input)
  hometown(g,input)
  east(g,input)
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

  -- Trade the Lucky Egg through the party menu. Each trip starts and
  -- finishes at the Center, with the same cave access as the first League.
  local function egg(from,to)
    lead(from)
    assert(g.player.party[1].item==231)
    selectMon(1)
    press("tab")
    awaitMode("services")
    press("down")
    press("down")
    press("z")
    wait()
    lead(to)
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
  end
  local function train(level)
    local bug=g.player.party[1].id==632
    input.battleKeys(function(b)
      if b.mode=="learn" then
        local slot=({[406]=1,[242]=2,[126]=3,[551]=3})[b.candidate.id]
        if slot and not bug then return b.cursor==slot and "z" or "right" end
      elseif b.kind=="wild" then
        if bug and b.foe.id~=525 and b.foe.id~=527 and b.foe.id~=632 then return end
        if b.mode=="commands" then return b.cursor==1 and "z" or "right" end
        if b.mode=="moves" then
          local order=bug and {b.foe.id==525 and 4 or 3,1,2,3,4}
              or b.foe.hp==1 and {2,3,1,4} or b.foe.id==632 and {4,3,1,2}
              or b.foe.id==527 and {2,1,4,3} or {1,4,2,3}
          for _,slot in ipairs(order) do
            if b:canUse(b.hero,b.hero.moves[slot]) then return b.cursor==slot and "z" or "right" end
          end
        end
      end
    end)
    for _=1,360 do
      if g.player.party[1].level>=level then break end
      cave()
      for _=1,3600 do
        local m=g.player.party[1]
        assert(m.hp>0)
        if m.level>=level or m.status and m.status~=0 then break end
        if bug then
          if m.hp<m.maxHp*0.55 or m.moves[4].pp<=2 or m.moves[3].pp<=2 then break end
        elseif m.hp<m.maxHp*0.52 or m.moves[1].pp<=1 or m.moves[4].pp<=1 then break end
        pace()
      end
      retreat()
    end
    input.battleKeys(nil)
    assert(g.player.party[1].level>=level)
  end
  egg(632,643)
  train(100)
  assert(g.player.party[1].moves[1].id==406 and g.player.party[1].moves[2].id==242)
  egg(643,632)
  train(92)
  check("League training")
  lead(643)
  approach(49)
  move("U1")
  assert(g.player.vars[0x40a1]==1)
  move("U3")
  assert(g.player.map=="zone:137" and g.player.x==31 and g.player.y==50)
  for flag=0x969,0x96c do assert(not g.player.flags[flag]) end
  save()
  move("U5")
  press("z")
  wait()
  assert(g.player.map=="zone:137" and g.player.y==45)
  move("D3")
  save()

  input.battleKeys(function(b)
    if b.mode=="party" then
      for _,id in ipairs({643,632,497,525,527,506}) do
        local i=party(id)
        local m=g.player.party[i]
        if m.hp>0 and m~=b.hero then return b.cursor==i and "z" or "right" end
      end
    elseif b.mode=="moves" then
      local foe=b.foe.id
      local slot
      if b.hero.id==643 then
        local fire=foe==286 or foe==625 or foe==584 or foe==589 or foe==617 or foe==376 or foe==437
        slot=fire and 4 or (g.player.map=="zone:140" or g.player.map=="zone:143") and 2 or 1
      elseif b.hero.id==632 then
        slot=(foe==452 or foe==560 or foe==625 or foe==561 or foe==376) and 4 or 1
      elseif b.hero.id==497 then slot=1
      elseif b.hero.id==525 then slot=3
      elseif b.hero.id==527 then slot=2 end
      for _,i in ipairs({slot or 1,1,4,3,2}) do
        if b.hero.moves[i] and b:canUse(b.hero,b.hero.moves[i]) then return b.cursor==i and "z" or "right" end
      end
    end
  end)

  local function room(id,keys,trainer,pad)
    local flag=0x969+id-140
    assert(not g.player.flags[flag])
    move(keys)
    assert(g.player.map=="zone:"..id and g.player.y==29)
    move("U4")
    assert(g.player.vars[0x4000]==1 and g.player.y==(id%2==0 and 13 or 12))
    if id==143 then
      local actor=assert(g.field:objectAt(g.player,15,8))
      assert(actor.id==0 and actor.dir=="down")
    end
    move(id==142 and "U2" or id==140 and "U4" or "U3")
    save()
    press("z")
    wait()
    check("League trainer "..trainer)
    assert(input.won[trainer],tostring(g.battle.opponent.id).." "..g.battle.result)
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
    for _=1,3 do
      if m.hp==m.maxHp then break end
      input.useOnLead(m.hp==0 and 29 or 25)
      wait()
    end
    assert(m.hp==m.maxHp)
  end
  room(140,"L8 U9",563,"R3 U1")
  healLead()
  room(142,"R8 U9",564,"R2 U3")
  healLead()
  lead(632)
  room(143,"U3 R2 U6 R4 U7",566,"R3")
  healLead()
  room(141,"U3 L2 U6 L4 U7",565,"R3 U1")
  healLead()
  lead(643)
  for flag=0x969,0x96c do assert(g.player.flags[flag]) end
  move("U3")
  press("z")
  wait()
  assert(g.player.map=="zone:138")
  walk(31,2)
  assert(g.player.map=="zone:144")
  walk(16,12)
  check("Champion")
  save()
  press("up")
  wait()
  input.battleKeys(nil)
  check("Champion rematch")
  assert(input.won[407])
end
