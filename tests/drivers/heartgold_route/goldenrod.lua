-- Phases: radio whitney plain bottle park sudowoodo junction ecruteak burned beasts theater candles fog homeward
-- Aside: violet
-- Continue an approved Goldenrod Center save. The win and the Plain Badge
-- deliberately have separate saves: Whitney refuses to hand it over at first.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.EcruteakGym")
local BIKE,BOTTLE,TM45=450,477,372

return function(game,P)
  local p,walk=P.player,P.walk
  local function count(id) return Inventory.count(p,id) end
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id then return true end end
    return false
  end
  -- Answer only the last, fully printed page of a Yes/No question.
  local function talk(dir,answers,reply,phrase)
    local n=0
    P.watch=function(text)
      if reply and n==#answers and not game.prompt and (not phrase or text:find(phrase,1,true)) then
        P.shot(reply)
        reply=nil
      end
      if not game.prompt or game.pressing or game.pages[1] then return end
      n=n+1
      assert(n<=#answers,"Unexpected question on map "..p.map)
      P.refuse=answers:sub(n,n)=="N"
    end
    P.talk(dir)
    P.watch,P.refuse=nil,nil
    assert(n==#answers,"Expected "..#answers.." questions on map "..p.map..", got "..n)
    if phrase then assert(not reply,"Missing dialogue for "..phrase) end
  end
  local function card()
    assert(p.radioCard and p.mapCard and flag(0x8A) and flag(0x318),"Radio Card and Map Card")
    assert(flag(0x89) and count(BIKE)==1,"Bicycle")
  end
  local function refused()
    card()
    assert(P.at(137,13,5) and var(0x410A)==1 and flag(0x84),"Whitney is still crying")
    assert(not flag(0xB7) and not flag(0x85) and count(TM45)==0,"No early TM45")
    assert(p.badges==2 and not Profile.hasBadge(p,2),"No early Plain Badge")
  end
  local function plain()
    card()
    assert(var(0x410A)==2 and not flag(0x84) and flag(0xB7),"Whitney gave in")
    assert(p.badges==3 and Profile.hasBadge(p,2) and flag(0x85) and count(TM45)==1,"Plain Badge and TM45")
  end
  local phases={}
  phases.radio={needs=function()
    assert(p.map==185 and p.spawn==6 and p.badges==2 and Profile.hasBadge(p,1),"Goldenrod Center")
    assert(not p.radioCard and not flag(0x8A) and not flag(0x318),"Before the quiz")
  end,run=function()
    walk(76,366,336)
    P.press("up")
    assert(P.at(76,366,336) and shown(20),"The Gym door is guarded")
    walk(184,4,5,"left")
    assert(count(BOTTLE)==0,"No SquirtBottle before the badge")
    walk(182,8,7)
    talk("up","N")
    assert(count(BIKE)==0 and not flag(0x89),"Declined the Bicycle")
    talk("up","YY")
    talk("up","")
    assert(count(BIKE)==1 and flag(0x89),"One Bicycle before the badge")
    walk(112,13,10)
    talk("down","N")
    assert(shown(7) and not p.radioCard and not flag(0x8A),"Declined the quiz")
    talk("down","YYYY","failed")
    assert(shown(7) and not p.radioCard and not flag(0x8A) and not flag(0x318),"Failed question three")
    talk("down","YYYNYN","correct")
    card()
    assert(not shown(7),"Whitney left the Radio Tower")
    P.shot("card")
    walk(112,13,10)
    talk("down","")
    walk(76,366,336)
  end,after=function()
    card()
    assert(not shown(20) and P.reachable(137,6,24),"Gym open after the quiz")
  end}
  phases.whitney={needs=function()
    card()
    assert(P.at(76,366,336) and var(0x410A)==0 and p.badges==2,"Before Whitney")
  end,run=function()
    walk(137,6,24)
    P.shot("entrance")
    walk(137,13,10,nil,52)
    P.shot("bridge")
    walk(137,13,10,nil,0)
    P.shot("underpass")
    -- Quilava and Bayleef need the extra levels to break through Miltank's
    -- healing. Train against Route 34 Drowzee and walk back to the nurse for PP.
    local function rest() walk(185,8,13,"up") end
    if p.starter~=158 and p.party[1].level<35 then P.train(35,38,366,389,75,rest)
    else rest() end
    walk(137,13,5,"up")
    assert(P.log[#P.log]==30,"Whitney battle")
    P.shot("refusal")
  end,after=refused}
  phases.plain={needs=refused,run=function()
    talk("up","","tears")
    refused()
    walk(137,13,10,nil,0)
    P.press("down")
    assert(P.at(137,13,10,0) and flag(0xB7),"The Lass sends the player back")
    P.shot("lass")
    walk(137,13,5)
    talk("up","","badge","Plain Badge")
    plain()
    P.talk("up")
    assert(#P.log==0,"No second battle")
  end,after=plain}
  phases.bottle={needs=function()
    plain()
    assert(count(BOTTLE)==0,"Before the Flower Shop")
  end,run=function()
    walk(76,366,336)
    walk(184,4,5)
    talk("left","","bottle","SquirtBottle")
    assert(count(BOTTLE)==1,"SquirtBottle")
    P.talk("left")
    walk(185,8,13,"up")
  end,after=function()
    plain()
    assert(count(BOTTLE)==1 and p.spawn==6 and p.hp==p.maxHp,"One bottle and a rested party")
  end}
  -- The gate from Violet reaches the other side of Route 36, even before
  -- the Plain Badge. The man there gives HM06 without a story prerequisite.
  local function rockSmash()
    walk(40,427,246,"left")
    assert(count(425)==1,"HM06 from the man on Route 36")
    P.talk("left")
    assert(count(425)==1,"Only one HM06")
  end
  local function tree()
    assert(p.map==40 and shown(4) and not flag(0x1C2),"Sudowoodo still blocks the junction")
    assert(not flag(0xA4) and not flag(0xB4) and not flag(0xB5),"No battle with Sudowoodo yet")
  end
  phases.violet={needs=function()
    assert(p.map==158 and not Profile.hasBadge(p,2) and count(BOTTLE)==0,"Violet without the bottle")
  end,run=function()
    walk(149,5,7)
    rockSmash()
    walk(40,416,246)
    local n=#P.log
    talk("left","")
    assert(#P.log==n and P.at(40,416,246),"No battle without the bottle")
    P.shot("east")
  end,after=tree}
  phases.park={needs=function()
    plain()
    assert(p.map==185 and count(BOTTLE)==1,"Ready to leave Goldenrod")
  end,run=function()
    walk(101,5,7)
    walk(39,358,315)
    P.shot("route35")
    walk(102,25,7)
    walk(96,40,85)
    P.shot("park")
    walk(104,5,7)
    walk(40,415,247)
    local n=#P.log
    talk("up","N")
    assert(#P.log==n and P.at(40,415,247) and count(BOTTLE)==1,"Declined to water the tree")
    P.shot("south")
  end,after=tree}
  local function cleared()
    assert(not flag(0xA4) and flag(0x1C2) and flag(0xB4) and flag(0xB5),"Junction cleared")
    assert(flag(0x1CF) and not flag(0x1D0),"The flower girl went home")
    assert(count(470)==1 and count(BOTTLE)==1,"Berry Pots and SquirtBottle")
  end
  phases.sudowoodo={needs=function()
    tree()
    assert(P.at(40,415,247) and count(BOTTLE)==1,"South of the tree")
  end,run=function()
    local oran,pecha=count(155),count(151)
    P.catching=true
    talk("up","Y")
    assert(#P.log==1 and P.log[1]=="wild" and P.pictured.foe.species==185 and P.pictured.foe.level==20,
      "One level 20 Sudowoodo battle")
    assert(P.at(40,415,248) and not shown(4) and not shown(5),"South of the open junction")
    assert(var(0x4013)==4 and flag(0x169) and p.caught["185"],"Caught Sudowoodo")
    assert(count(155)==oran+3 and count(151)==pecha+3,"Three Oran and three Pecha Berries")
    P.shot("clear")
  end,after=cleared}
  phases.junction={needs=cleared,run=function()
    local oran,pecha=count(155),count(151)
    walk(40,415,246)
    rockSmash()
    walk(149,5,7)
    walk(40,416,246)
    walk(40,415,247)
    assert(#P.log==0 and count(155)==oran and count(151)==pecha,"No repeat battle or gifts")
  end,after=cleared}
  phases.ecruteak={needs=function()
    cleared()
    assert(P.at(40,415,247) and count(425)==1,"Through the Route 36 junction")
  end,run=function()
    -- Rest in Violet before the two double battles on Route 37.
    walk(158,8,13,"up")
    walk(40,415,245)
    walk(41,390,220)
    P.shot("route37")
    walk(78,397,184)
    assert(P.doubles==2 and P.log[1]==81 and P.log[2]==679,"Both pairs on Route 37")
    P.shot("city")
    walk(81,8,13,"up")
    P.shot("center")
  end,after=function()
    assert(var(0x410D)==1 and flag(0x976) and flag(0x1C5) and not flag(0x23E),"Met Bill")
    assert(p.spawn==8 and p.hp==p.maxHp,"Ecruteak Center")
  end}
  phases.burned={needs=function()
    assert(p.map==81 and p.spawn==8 and var(0x40A6)==0,"Before the Burned Tower rival")
  end,run=function()
    -- The rival's Magnemite paralyzes.
    P.stock(79,4,6,"left",{drinks=6,cures={"paralyze"}})
    walk(78,376,184)
    local gym=game.world:step(p.map,p.x,p.z,"up",p.starter,p.liftUp,p)
    assert(gym and gym.map==80,"The Gym is open")
    P.press("up")
    assert(P.at(78,376,184) and var(0x4079)==0,"Sent outside until Morty returns")
    P.shot("closed")
    P.trigger(7,19,23)
    assert(var(0x40A2)==1,"Met Eusine")
    P.shot("tower")
    P.trigger(7,22,19)
    local rival=({[152]=267,[155]=270,[158]=263})[p.starter]
    assert(P.log[#P.log]==rival,"Burned Tower rival")
    P.shot("rival")
  end,after=function()
    assert(p.map==7 and var(0x40A6)==1 and not shown(0),"The rival left")
  end}
  phases.beasts={needs=function()
    assert(p.map==7 and var(0x40A6)==1 and var(0x40A1)==0,"Before the beasts")
  end,run=function()
    walk(217,21,16)
    assert(shown(0) and shown(1) and shown(2),"All three beasts are here")
    P.shot("beasts")
    P.press("left")
    P.shot("basement")
  end,after=function()
    assert(p.map==217 and var(0x40A1)==1 and var(0x4079)==2 and flag(0x247),"The beasts fled")
    assert(not shown(0) and not shown(1) and not shown(2) and not shown(3),"The beasts and Eusine left")
    for id=0,1 do
      local r=p.roamers[tostring(id)]
      assert(r and r.active and r.species==243+id and r.level==40 and r.hp==r.maxHp
        and r.pid and r.ivs and r.loc and r.map,"Expected active roamer "..id)
    end
  end}
  phases.theater={needs=function()
    phases.beasts.after()
    assert(count(422)==0,"Before HM03")
  end,run=function()
    walk(7,22,19)
    assert(not shown(0) and not shown(2) and #P.log==0,"No rival or Morty")
    walk(81,8,13,"up")
    P.observe=function()
      local focus=game.world.focus
      if p.map==86 and focus and focus.z<9 then
        P.shot("stage")
        P.observe=nil
      end
    end
    walk(86,7,15)
    assert(not P.observe and not game.world.focus and var(0x410C)==1,"The camera returned from the stage")
    P.shot("audience")
    walk(86,7,7,"up")
    assert(P.log[#P.log]==601 and var(0x410C)==2,"Beat the Rocket")
    P.trigger(86,3,8)
    P.shot("surf")
    walk(78,397,174)
  end,after=function()
    assert(count(422)==1 and var(0x410C)==3 and flag(0xA2),"HM03 Surf")
  end}
  phases.candles={needs=function()
    assert(p.map==78 and p.badges==3 and var(0x4079)==2 and count(422)==1,"Before Morty")
  end,run=function()
    local function rest() walk(81,8,13,"up") end
    rest()
    -- Morty's team resists Grass. Train Bayleef against Magmar in the
    -- basement until it evolves, then take extra medicine to the Gym.
    if p.starter==152 then P.train(35,217,18,17,81,rest) end
    P.stock(79,4,6,"left",{drinks=8,cures={"sleep"}})
    walk(80,16,48)
    assert(shown(1),"Morty is back")
    P.press("left")
    assert(P.at(80,16,49),"Falling returns to the start")
    P.shot("fall")
    walk(80,16,40)
    assert(p.ecruteakGym.out[1]==false and Gym.light(game.world,2)==1 and not p.trainers["494"],"First candle lit")
    P.shot("lit")
    P.observe=function()
      local size=Gym.light(game.world,2)
      if size and size<1 then
        P.shot("fading")
        P.observe=nil
      end
    end
    walk(80,16,39)
    assert(not Gym.light(game.world,2) and p.trainers["494"] and not P.observe,"First candle went out")
    P.shot("out")
    walk(80,15,29)
    P.shot("path")
  end,after=function()
    assert(P.at(80,15,29) and p.trainers["494"] and p.trainers["89"],"Past the first two Mediums")
    local out=p.ecruteakGym.out
    assert(out[1] and out[2] and out[3]==false and out[4]==false,"Two candles out")
  end}
  phases.fog={needs=phases.candles.after,run=function()
    P.shot("continued")
    walk(80,10,11)
    P.shot("aisle")
    walk(80,10,9)
    assert(p.trainers["493"] and p.trainers["46"],"Past the last two Mediums")
    assert(p.ecruteakGym.out[3] and p.ecruteakGym.out[4],"Last two candles out")
    P.shot("morty")
    talk("up","","badge","Fog Badge")
    assert(P.log[#P.log]==31 and count(357)==1,"Morty and TM30")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Morty")
  end,after=function()
    assert(p.badges==4 and Profile.hasBadge(p,3) and flag(0xA6) and count(357)==1,"Fog Badge and TM30")
  end}
  phases.homeward={needs=phases.fog.after,run=function()
    -- Route 35 trainers bypassed on the trip north may still challenge us.
    local fought={}
    for id in pairs(p.trainers) do fought[id]=true end
    walk(81,8,13,"up")
    walk(40,415,246)
    walk(185,8,13,"up")
    walk(81,8,13,"up")
    for _,trainer in ipairs(P.log) do
      local id=tostring(trainer)
      assert(not fought[id] and p.trainers[id],"Unexpected rematch or missing victory "..id)
      fought[id]=true
    end
    P.shot("return")
  end,after=function()
    phases.fog.after()
    cleared()
    assert(count(422)==1 and flag(0xA2) and count(425)==1,"Both HMs kept")
    assert(p.map==81 and p.spawn==8 and p.hp==p.maxHp,"Back in Ecruteak")
  end}
  return phases
end
