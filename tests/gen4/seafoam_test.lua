-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/seafoam_test.lua
-- Route 20 and the Seafoam Islands: every script, what lies about, Cameron,
-- the boulders and the ice, and the whole way down to Articuno by real keys
-- with Strength and Surf. The maps are opened for this test even while the
-- region file keeps them shut. Blaine and Cinnabar are in blaine_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Seafoam Islands")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
local mine={}
for id in pairs(Maps.all) do
  if Maps.region[id]=="cinnabar" then mine[#mine+1]=id;Maps[id]=Maps.all[id] end
end
table.sort(mine)
local ROUTE,FIRST,B1F,B2F,B3F,B4F=92,146,453,454,455,456
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Theme=require("src.core.game4.battle.Theme")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local order={"up","down","left","right"}
local compass={U="up",D="down",L="left",R="right"}
local SURF,STRENGTH,ACTIVE=57,70,2402
local ARTICUNO,HIDDEN,ENGAGED,CAUGHT=144,774,0x998,0x16C

-- Sunday noon, until a test says otherwise.
local date,weekday=os.date,1
os.date=function(format,time)
  local now=date(format,time)
  if type(now)=="table" and not time then now.wday,now.hour=weekday,12 end
  return now
end

local function start(change)
  local p=goldenrod(0,155)
  for b=2,7 do Profile.giveBadge(p,b) end
  for _,id in ipairs({686,687,688}) do p.trainers[tostring(id)]=true end
  p.party[1].moves={SURF,STRENGTH}
  p.party[1].pp={[tostring(SURF)]=15,[tostring(STRENGTH)]=15}
  p.map,p.x,p.z,p.dir=ROUTE,1113,496,"up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(_,b,i,text)
    if trace then print("",b.."/"..i,(text:gsub("%s"," "))) end
  end})
  r.wild={}
  local begin=r.game.startBattle
  function r.game.startBattle(game,species,level,after,...)
    r.wild[#r.wild+1]=species..":"..level
    r.theme=Theme.wild(r.p,species)
    if r.real then return begin(game,species,level,after,...) end
    if after then after(r.result or "won") end
  end
  -- Continue begins with a game that knows no save yet, and only that leaves
  -- somebody on the water.
  function r:continue()
    self.game.adopted=nil
    return Run.continue(self)
  end
  function r:float(map,x,z,wet)
    if wet then self.game.adopted,self.p.travel=nil,"surf" end
    return self:go(map,x,z)
  end
  -- As in the game: a slide goes on to its end.
  function r:press(dir)
    local game,p=self.game,self.p
    local map,x,z=p.map,p.x,p.z
    game:walk(dir)
    for _=1,900 do
      if game.motion then game:updateMotion(1/30)
      elseif game.slide then game:slideOn()
      else break end
      self:drain()
    end
    return p.map~=map or p.x~=x or p.z~=z
  end
  return r
end
local function said(r,bank,...)
  for _,n in ipairs({...}) do if not r.messages[bank.."/"..n] then return false end end
  return true
end
-- A known way: a small letter pushes a boulder, which leaves the player where
-- he is, and a capital is a step or a slide.
local function keys(r,way)
  for letter in way:gmatch("%a") do
    local dir=compass[letter:upper()]
    if letter:upper()~=letter then r.p.dir=dir end
    r:press(dir)
    if trace then print(letter,r.p.map,r.p.x,r.p.z) end
  end
end
-- Over water by the shortest way, with Surf asked for where it begins.
local function swim(r,x,z,face)
  local p,w=r.p,r.w
  local map=p.map
  local function key(s) return s.x..","..s.z..(s.travel or "") end
  local first={x=p.x,z=p.z,y=p.y,travel=p.travel}
  local queue,from,at,goal={first},{[key(first)]={}},1,nil
  while queue[at] and not goal do
    local s=queue[at];at=at+1
    if s.x==x and s.z==z then goal=s;break end
    for _,dir in ipairs(order) do
      local d=w:step(map,s.x,s.z,dir,true,nil,{y=s.y,travel=s.travel})
      local n=d and d.map==map and not d.warp and {x=d.x,z=d.z,y=d.y,travel=not d.land and s.travel or nil}
      local on=not d and not s.travel and w:canSurf(map,s.x,s.z,dir,s.y)
      if on then n={x=on.x,z=on.z,y=on.y,travel="surf"} end
      if n and not from[key(n)] then
        from[key(n)]={prev=s,dir=dir,asks=on}
        queue[#queue+1]=n
      end
    end
  end
  if not goal then return false end
  local way,s={},goal
  while from[key(s)].dir do table.insert(way,1,from[key(s)]);s=from[key(s)].prev end
  for _,step in ipairs(way) do if step.asks then r:talk(step.dir) else r:press(step.dir) end end
  if face then r:talk(face) end
  return r:at(map,x,z)
end
-- Beside somebody, on land or on the water. Returns whether it was water.
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,dir in ipairs(order) do
    local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
    local wet=not r.w:canStand(map,x,z) and r.w:canStand(map,x,z,nil,{travel="surf"})
    if wet or r.w:canStand(map,x,z) then
      r:float(map,x,z,wet)
      r.messages={}
      r:talk(dir)
      return wet
    end
  end
  error("Nobody can stand next to person "..id.." of map "..map)
end

-- 1. No script of the whole region asks for a command that isn't there. Those
-- who only work with another DS or over Wi-Fi don't answer.
do
  local online={[9001]=true,[9003]=true,[9202]=true,[9203]=true,[10201]=true}
  local world,unknown=require("src.core.game4.World").new(cart),{}
  for _,map in ipairs(mine) do
    for _,one in ipairs(Scripts.of(world,cart,map)) do
      if one.id>0 and one.id<65535 and not online[one.id] then
        local ops,missing=Scripts.read(cart,map,one.id)
        check(ops,"script "..one.id.." of map "..map)
        for op in pairs(missing or {}) do unknown[#unknown+1]=op.." on map "..map..", "..one.what end
      end
    end
  end
  eq(table.concat(unknown,", "),"","unknown commands")
  eq(#mine,10,"maps of the region")
end

-- 2. What lies around, each once. Articuno sits on the last hidden item.
do
  local balls={{57,2},{B1F,6},{B1F,7},{B2F,3},{B3F,7},{B3F,8},{B4F,0},{B4F,1}}
  local r=start()
  for _,b in ipairs(balls) do
    r:go(b[1],1,1)
    local o=r.w:object(b[1],b[2])
    local item,n=o.item,0
    check(item,"map "..b[1].." person "..b[2].." is an item")
    n=r:count(item)
    meet(r,b[1],b[2])
    check(r:count(item)>n and not r:shown(b[2]),"item "..tostring(item).." of map "..b[1])
    check(r:continue() and not r:shown(b[2]),"stays taken")
  end
  local found=0
  r=start(function(p) p.flags[tostring(HIDDEN)]=true;p.flags[tostring(ENGAGED)]=true end)
  for _,map in ipairs(mine) do
    r:go(map,1,1)
    for _,sign in ipairs(r.ev:mapData(map).background) do
      local item=sign.id>=8000 and sign.id<8800 and HiddenItems[sign.id]
      if item then
        found=found+1
        local x,z,dir,wet
        for _,d in ipairs(order) do
          local a,b=sign.x-delta[d][1],sign.z-delta[d][2]
          if not x and r.w:canStand(map,a,b) then x,z,dir=a,b,d
          elseif not x and r.w:canStand(map,a,b,nil,{travel="surf"}) then x,z,dir,wet=a,b,d,true end
        end
        check(x,"somewhere to stand by hidden item "..sign.id)
        local n=r:count(item)
        if x then
          r:float(map,x,z,wet)
          r:talk(dir)
          check(r:count(item)>n,"hidden item "..sign.id)
          n=r:count(item)
          r:talk(dir)
          eq(r:count(item),n,"only once")
        end
      end
    end
  end
  eq(found,13,"hidden items")
end

-- 3. The signs of Route 20 and its swimmers, who fight on the water.
do
  local r=start()
  local fights,swimmers,signs=0,0,0
  r:go(ROUTE,1113,496)
  for _,o in ipairs(r.w:allObjects(ROUTE)) do
    if o.trainer then
      r=start()
      r:go(ROUTE,1113,496)
      local wet=meet(r,ROUTE,o.id)
      swimmers=swimmers+(wet and 1 or 0)
      check(r.battles[o.trainer]==1,"trainer "..o.trainer.." fights"..(wet and " on the water" or ""))
      eq(r.p.travel,wet and "surf" or nil,"and leaves the player where he was")
      r:talk()
      check(r.battles[o.trainer]==1 and r.p.trainers[tostring(o.trainer)],"only once")
      check(r:continue(),"Continue after trainer "..o.trainer)
      fights=fights+1
    end
  end
  for _,sign in ipairs(r.ev:mapData(ROUTE).background) do
    if sign.id<100 then
      r:go(ROUTE,sign.x,sign.z+1,"up")
      signs=signs+1
    end
  end
  check(said(r,742,0,1),"both signs")
  eq(fights.." "..swimmers.." "..signs,"12 8 2","trainers, those met on the water, and signs")
end

-- 4. Cameron, on Tuesdays and Saturdays.
for day=1,7 do
  weekday=day
  local r=start()
  r:go(B1F,33,14)
  eq(r:shown(8),day==3 or day==7,"Cameron on day "..day)
  if r:shown(8) then
    r:talk("up")
    check(next(r.messages),"he offers a picture")
  end
end
weekday=1

-- 5. The way down. Two pools on the lowest floor, and only the second leads to
-- Articuno: from the west door over B1F's boulders, B2F's ice, past the blocks
-- of B3F, over the water, back up to the bridge of B2F, across it and down.
local function descend(r)
  r:go(ROUTE,1113,496)
  r:press("up")
  check(r:at(FIRST,8,12),"in by the western door")
  r:walk(B1F,2,8)
  keys(r,"DDDDRDRRDRRRRURr")
  check(not r:flag(ACTIVE),"a boulder stands in the way")
  local x=r.w:object(B1F,3).x
  r:talk("right")
  check(r:flag(ACTIVE) and r.w:object(B1F,3).x==x,"Strength")
  keys(r,"rRrRDDDRRRRRRRRRRRRRRRRRRRRRRUUUUUUULLLL")
  r:talk("left") -- a ball lies on the ledge
  keys(r,"LLLLLLLLLLLLL")
  check(r:at(B2F,18,13),"past the boulders to B2F")
  check(not r:flag(ACTIVE),"where Strength ends")
  keys(r,"ULLLLLLDDLLURRRRRURDRRRRRRDRURRRR")
  check(r:at(B3F,43,14),"over the ice to B3F")
  keys(r,"LLLLDDDDLLLDULLDRDLLULDLLLLLLLDLLLLL")
  check(r:at(B4F,12,20),"past the blocks of ice to B4F")
  check(not swim(r,27,23),"this water doesn't lead to Articuno")
  check(swim(r,28,14) and not r.p.travel,"but to the other shore")
  keys(r,"UU")
  check(r:at(B3F,27,12),"back up to B3F")
  keys(r,"LDDLLLD")
  check(r:at(B2F,23,13),"and B2F")
  r:walk(B2F,42,22);r:press("down")
  check(r:at(B3F,42,26),"over the bridge and down")
  keys(r,"URUUUR")
  check(r:at(B4F,45,23),"to the other water")
  check(r:shown(2),"Articuno is there")
end
do
  local r=start()
  descend(r)
  check(swim(r,27,23) and not r.p.travel,"on its island")
  check(r:continue() and r:shown(2),"Continue in front of it")
  local cries={}
  r.game.audio.cry=function(_,species) cries[#cries+1]=species end
  r.result="caught"
  r:talk("up")
  eq(cries[1],ARTICUNO,"it cries")
  eq(table.concat(r.wild),"144:50","Articuno at level 50")
  check(not r:shown(2) and r:flag(HIDDEN) and r:flag(CAUGHT),"and is caught")
  check(r:continue() and not r:shown(2),"for good")
  r:talk("up")
  eq(#r.wild,1,"it does not come back")
end
-- However it ends, but for a loss, it is gone.
for _,result in ipairs({"won","fled","caught","lost"}) do
  local r=start()
  r:go(B4F,27,23)
  r.result=result
  r:talk("up")
  eq(#r.wild,1,"a battle that is "..result)
  eq(r:flag(CAUGHT),result=="caught","counts as caught after "..result)
  eq(r.blackouts,result=="lost" and 1 or 0,"blackouts after "..result)
  r:go(B4F,27,23)
  eq(r:shown(2),result=="lost","there again after "..result)
  check(not r:flag(ENGAGED) and r:flag(HIDDEN)==(result~="lost"),"flags after "..result)
end


-- 6. Boulders and blocks stay where they were pushed for as long as the player
-- does, also over Continue, and are back on the next visit.
do
  local r=start()
  r.p.flags[tostring(ACTIVE)]=true
  r:go(B1F,40,18)
  r.p.flags[tostring(ACTIVE)]=true -- a warp ends Strength
  local function lie(id) local o=r.w:object(r.p.map,id);return o.x..","..o.z..(o.dir=="up" and "u" or "") end
  keys(r,"Uu")
  check(r:at(B1F,40,17) and lie(2):find("^40,15"),"a boulder one tile on")
  check(r:continue() and r:flag(ACTIVE) and lie(2):find("^40,15"),"Continue keeps it and Strength")
  r:go(B1F,40,18)
  check(lie(2):find("^40,16") and not r:flag(ACTIVE),"another visit has neither")
  r:go(B3F,43,14)
  local before=lie(1)..lie(2)..lie(3)
  keys(r,"LLLLDDDDLLLDULLDRDLLULDL")
  local after=lie(1)..lie(2)..lie(3)
  check(after~=before and r:continue() and lie(1)..lie(2)..lie(3)==after,"blocks of ice over Continue")
  r:go(B3F,43,14)
  eq(lie(1)..lie(2)..lie(3),before,"and back again")
end

-- 7. A trainer stops a slide over the ice and stays in its way.
do
  local r=start(function(p) p.trainers["686"]=nil end)
  r:go(B2F,18,13)
  keys(r,"ULLLLLLDDLLURRRRRURDRRRRR")
  check(not r.battles[686],"Bryce looks the other way")
  keys(r,"RD")
  eq(r.battles[686],1,"until somebody slides towards him")
  local him=r.w:object(B2F,0)
  check(r:at(B2F,33,12) and him.x==33 and him.z==13,"and he comes up, which ends the slide")
end


-- 8. The bridge of B2F has wild Pokémon like the floor around it.
do
  local r=start()
  r:go(B2F,42,22)
  r:walk(B2F,37,19)
  eq(r.p.y,64,"up on the bridge")
  r.w.random=function() return 1 end
  check(r.w:tile(B2F,33,19)%256==114 and r.w:encounter(B2F,33,19,12),"with something wild")
  for _=1,5 do r:press("left") end
  check(#r.wild>0,"while walking over it")
end

T.finish()
