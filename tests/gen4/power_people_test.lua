-- Set SOULSILVER_ROM or HEARTGOLD_ROM before running this test.
-- Everybody and everything else of Lavender, the Rock Tunnel, Cerulean and the
-- Routes around them, with the real maps, scripts and messages: every script
-- is played in several states of the story, and the shops, gifts, the trade
-- and Bill's grandfather in full. The story itself is in power_story_test.
-- TRACE=1 lists every message by bank and number.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." people from Cerulean to Lavender")
local cart=Johto.open()
if not cart then return T.finish() end
local silver=cart.version=="soulsilver"
local Maps=require("src.core.game4.Maps")
local shut={}
for id,row in pairs(Maps.all) do if not Maps[id] then shut[id]=true end end
local mine={}
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="lavender" or Maps.region[id]=="cerulean" then Maps[id]=row;mine[#mine+1]=id end
end
table.sort(mine)
local Index=require("src.core.game4.field.ops.Index")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Mart=require("src.core.game4.Mart")
local Opcodes=require("src.core.game4.field.Opcodes")
local Profile=require("src.core.game4.Profile")
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- Commands other pieces make: the Gym's music over the water (KantoRadio) and
-- the Name Rater's (Services). They only get stand-ins as long as they lack.
local lent={
  [814]={"SetFlag99A","",run=function() end},
  [355]={"PartyMonIsMine","hh",run=function(s,mon,to) s:set(to,s.traded and 1 or 0) end},
  [173]={"NicknameInput","hh",run=function(s,mon,to) s:set(to,1) end},
}
for op,entry in pairs(lent) do
  if Index.ops[op] or Opcodes[op] and op~=355 then lent[op]=nil else Index.ops[op]=entry end
end

local date,day,weekday,hour=os.date,20270104,2,12
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end

local function start(map,x,z,change)
  local p=goldenrod(0,155)
  p.version=cart.version
  for i=2,7 do Profile.giveBadge(p,i) end
  p.flags["2404"]=true
  p.map,p.x,p.z,p.dir=map,x,z,"up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),text:sub(1,60)) end
    s.question=b.."/"..i
    s.order=s.order or {}
    s.order[#s.order+1]=s.question
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  r.menu=function(_,menu)
    if menu.clerk then r.clerk=menu.clerk;menu.onClose();return end
    if r.pick then menu.cursor=r.pick;r.pick=nil;menu:keypressed("z") else menu:keypressed("x") end
  end
  function r.game.startBattle(_,_,_,after) after("won") end
  return r
end
local function forget(r) r.messages,r.order,r.sounds={},{},{} end
local function said(r) return table.concat(r.order or {}," ") end
local function saved(r,name) r.game.adopted=nil;check(r:continue(),"Continue keeps everything: "..name) end
local sides={{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"},{0,2,"up"},{0,-2,"down"},{2,0,"left"},{-2,0,"right"}}
-- From whichever side is free, or across a counter, or swimming. No walking
-- there.
local function beside(r,map,o)
  for _,travel in ipairs({"foot","surf"}) do
    for _,s in ipairs(sides) do
      if r.w:canStand(map,o.x+s[1],o.z+s[2],nil,{travel=travel}) then
        r:go(map,o.x+s[1],o.z+s[2])
        forget(r)
        r.p.dir,r.p.travel=s[3],travel=="surf" and travel or nil
        if r.ev:ahead(r.p) then return s[3] end
      end
    end
  end
end

-- 1. No script asks for a command the port doesn't have.
local first=start(12,1214,120)
local world=first.w
for _,map in ipairs(mine) do
  for _,s in ipairs(Scripts.of(world,cart,map)) do if s.id>0 and s.id<65535 then
    local ops,unknown=Scripts.read(cart,map,s.id)
    check(ops,"no such script on map "..map..": "..s.id)
    -- 9001 to 9203 and 10201 are the desks and the Mystery Gift man, who ask for the network.
    local desk=s.id>=9001 and s.id<=9203 or s.id==10201
    for op in pairs(unknown or {}) do check(desk,("map %d, %s, script %d: command %d"):format(map,s.what,s.id,op)) end
  end end
end

-- 2. Everybody answers, before the story, during it, and at its end, saying
-- yes and no. The trainers have their own test.
local function finished(p)
  for _,id in ipairs({0x118,0x11F,0x120,0x138,0x8A}) do p.flags[tostring(id)]=true end
  for id,at in pairs({[0x411C]=2,[0x4087]=4,[0x4088]=2,[0x40FF]=1}) do p.vars[tostring(id)]=at end
  for id,hidden in pairs({[595]=false,[600]=true,[601]=false}) do p.flags[tostring(id)]=hidden end
  Profile.giveBadge(p,9)
end
local states={
  before=function() end,
  search=function(p) p.vars[tostring(0x411C)],p.vars[tostring(0x4087)]=2,3;p.flags["777"]=false end,
  after=finished,
}
local heard,people,signs=0,0,0
for name,state in pairs(states) do
  for _,map in ipairs(mine) do
    local list=world:allObjects(map)
    for _,o in ipairs(list) do
      local id=o.script
      local desk=id>=9001 and id<=9203 or id==10201
      if id>0 and id<65535 and not o.item and not o.trainer and id<10000 and not desk and id~=2800
          and o.sprite<1000 and (map~=18 or o.id~=1) then
        for _,no in ipairs({false,true}) do
          local r=start(map,o.x,o.z,state)
          local person=r.w:object(map,o.id)
          if r:shown(o.id) then
            local dir=beside(r,map,person)
            check(dir,("nobody can stand by person %d of map %d"):format(o.id,map))
            if dir then
              if no then r.no=setmetatable({},{__index=function() return true end}) end
              r:talk(dir)
              check(#r.order>0,("person %d of map %d says nothing, %s"):format(o.id,map,name))
              people,heard=people+1,heard+#r.order
              check(not r.game.dialog and not r.game.menu and not r.ev.thread,"the end of person "..o.id.." of map "..map)
            end
          end
        end
      end
    end
  end
end
check(people>250,"people heard: "..people)

-- 3. The signs, the Pokémon that aren't anybody's partner, and hidden items.
for _,map in ipairs(mine) do
  local r=start(map,1,1,finished)
  r:go(map,Maps[map].matrix==0 and 1400 or 1,1)
  for i,b in ipairs(r.ev.data.background) do
    if b.id>=8000 and b.id<8400 then
      signs=signs+1
      local item=HiddenItems[b.id]
      check(item,"a hidden item on map "..map)
      forget(r)
      local had=r:count(item)
      r.ev:begin(b.id);r:drain()
      check(r:count(item)>had and r:flag(b.id-7200),("item %d hidden at %d,%d"):format(item,b.x,b.z))
    elseif b.id>0 and b.id<65535 then
      signs=signs+1
      forget(r)
      r.ev:begin(b.id);r:drain()
      check(#r.order==1,("the sign %d of map %d: %s"):format(b.id,map,said(r)))
    end
  end
  for _,o in ipairs(r.w:allObjects(map)) do
    if o.item then
      forget(r)
      local had=r:count(o.item)
      r.ev:begin(o.script,o);r:drain()
      check(r:count(o.item)==had+o.quantity and r:flag(o.flag),("item %d on map %d"):format(o.item,map))
    elseif o.sprite>=990 and o.script>0 and (map~=18 and map~=29) then
      forget(r)
      r.ev:begin(o.script,o);r:drain()
      check(#r.order>0,"the Pokémon "..o.id.." of map "..map)
    end
  end
end
print(people.." conversations, "..heard.." messages, "..signs.." signs and hidden items")

-- 4. Bill's grandfather wants to see five kinds, one after the other. He takes
-- none of them and gives a stone for each.
do
  local wants=silver and {{108,229},{43,85},{120,84},{37,82},{172,83}} or {{43,85},{58,82},{39,229},{172,83},{183,84}}
  local r=start(440,7,9,function(p) p.party[2]={species=16,level=5} end)
  local function visit(species)
    forget(r)
    r.p.party[2]={species=species,level=5,hp=nil}
    require("src.core.game4.battle.Roster").prepare(cart,r.p)
    r.pick=2
    r:go(440,7,8,"up")
    return said(r)
  end
  for i,row in ipairs(wants) do
    local line=silver and i+5 or i
    local hello=(i==1 and "364/0 " or "")..("364/%d 364/11 364/12"):format(line)
    -- The wrong one, and then one that isn't there.
    eq(visit(16),hello.." 364/14","somebody he doesn't want, "..i)
    hello=("364/%d 364/11 364/12"):format(line)
    r.p.inventory[tostring(row[2])]=999
    eq(visit(row[1]):find(hello.." 364/15",1,true),1,"the right one, "..i)
    check(r:var(0x412D)==i-1 and not said(r):find("364/16"),"but no room for the stone, "..i)
    r.p.inventory[tostring(row[2])]=nil
    eq(visit(row[1]),hello.." 364/15 40/25 40/89 364/16","and again, "..i)
    check(r:count(row[2])==1 and r:var(0x412D)==i and r.p.party[2].species==row[1],"stone "..row[2])
    saved(r,"after stone "..i)
  end
  eq(visit(16),"364/17","he has seen them all")
end
do
  local r=start(440,7,9)
  r.no["364/11"]=true
  r:go(440,7,8,"up")
  local first=silver and "364/6" or "364/1"
  eq(said(r),"364/0 "..first.." 364/11 364/13","No to him")
  r.no={}
  forget(r)
  r:talk("up")
  eq(said(r),first.." 364/11 364/12 364/13","and nobody chosen")
end

-- 5. The Dugtrio for a Magneton in the Power Plant.
do
  local r=start(467,6,5,function(p)
    finished(p)
    p.party[2]={species=16,level=5}
    p.party[3]={species=51,level=37,item=17}
    p.caught["82"],p.seen["82"]=nil,nil
  end)
  local function visit(pick)
    forget(r)
    r.pick=pick
    r:talk("up")
    return said(r)
  end
  r.no["344/9"]=true
  eq(visit(),"344/9 344/12","No to the trade")
  r.no={}
  eq(visit(),"344/9 344/12","nobody chosen")
  eq(visit(2),"344/9 344/11","not a Dugtrio")
  check(r.p.party[2].species==16 and not r:flag(0x121),"which stays")
  eq(visit(3),"344/9 344/10","the trade")
  local mon=r.p.party[3]
  check(mon.species==82 and mon.level==37 and r:flag(0x121),"a Magneton of the same level")
  local record=require("src.import.gen5.Binary").reader(cart:member("a/1/1/2",8))
  check(record.u32(0)==82 and record.u32(76)==51,"entry 8 of the table")
  check(mon.otId==record.u32(32) and mon.pid==record.u32(56) and (mon.item or 0)==record.u32(60) and mon.nickname and mon.ot,
    "with an owner, a name and an item of its own")
  check(#r.p.party==3 and r.p.caught["82"],"known to the Pokédex")
  saved(r,"after the trade")
  eq(visit(3),"344/13","once only")
end

-- 6. Kevin's Nugget and his battle, on Route 25.
do
  local r=start(29,1391,45,function(p) p.inventory["92"]=999 end)
  local lost
  local function visit() forget(r);r:go(29,1391,45,"right");return said(r) end
  check(visit():find("^363/11") and not r:flag(0x122),"no room for the Nugget: "..said(r))
  check(not next(r.battles),"and no battle")
  r.p.inventory["92"]=nil
  r.lose=setmetatable({},{__index=function() return lost end})
  lost=true
  check(visit():find("^363/11 .*363/13") and r.blackouts==1,"he wants to test the player")
  check(r:count(92)==1 and r:flag(0x122),"after the Nugget, even if the player loses")
  lost=false
  eq(visit(),"363/14","and that's it")
  saved(r,"with the Nugget")
end

-- 7. The shops: the ordinary clerk and the one with letters and Balls.
for _,row in ipairs({{426,17},{433,16}}) do
  local map,number=row[1],row[2]
  local r=start(map,4,6,finished)
  local clerks={}
  for _,o in ipairs({0,1}) do
    r.clerk=nil
    local dir=beside(r,map,r.w:object(map,o))
    r:talk(dir)
    clerks[#clerks+1]=tostring(r.clerk)
  end
  table.sort(clerks)
  check(clerks[1]==tostring(number),"the special counter of map "..map..": "..table.concat(clerks," "))
  check(#Mart.stock(r.p,number)>=2,"which sells something")
end

-- 8. Cameron, twice a week, and the guard of the Cerulean Cave.
for d=1,7 do
  weekday=d
  local r=start(52,1325,110)
  check(r:shown(6)==(d==1 or d==5),"Cameron on day "..d)
  if r:shown(6) then
    r.no=setmetatable({},{__index=function() return true end})
    r:go(52,1325,109,"up")
    check(#r.order==2,"No to Cameron: "..said(r))
    r.no={}
    for _,s in ipairs({{0,1,"up"},{1,0,"left"},{-1,0,"right"}}) do
      r:go(52,1325,110)
      forget(r)
      if r.w:canStand(52,1325+s[1],108+s[2]) then
        r:go(52,1325+s[1],108+s[2],s[3])
        check(#r.order>=2,"Cameron from "..s[3]..": "..said(r))
        check(not r:flag(0x189) and r.p.x>=1323 and r.p.x<=1327,"all done, from "..s[3])
      end
    end
  end
end
weekday=2
do
  local r=start(52,1290,110)
  check(r:shown(7),"the guard is there")
  check(not r.w:step(52,1290,109,"up"),"and in the way")
  check(not r:reaches(145,0,0),"nobody gets into the cave")
end

-- 9. Name Rater. His two commands belong to ops/Services.lua.
if not lent[355] then
  local r=start(437,5,5,function(p) p.party[2]={species=16,level=5};p.party[3]={species=95,level=9,ot="Rudy",otId=48926} end)
  local function visit(pick,no) forget(r);r.pick=pick;r.no=no or {};r:go(437,5,5,"up");return said(r) end
  eq(visit(1,{["480/0"]=true}),"480/0 480/5","No to him")
  check(visit():find("480/5$"),"nobody chosen")
  check(visit(3):find("480/7$"),"not one with another owner")
  check(visit(2,{["480/2"]=true}):find("480/2 480/5$"),"No to a new name")
  check(visit(2):find("480/2 480/3"),"a new name: "..said(r))
end

-- 10. Every trainer sees the player, fights, and remembers it.
do
  local count=0
  for _,map in ipairs(mine) do
    for _,o in ipairs(world:allObjects(map)) do if o.trainer then
      local r=start(map,o.x,o.z,function(p) finished(p);p.party[2]={species=16,level=20} end)
      local lines,say=0,r.game.say
      function r.game.say(...) lines=lines+1;return say(...) end
      local person=r.w:object(map,o.id)
      local dir=beside(r,map,person)
      check(dir,"beside trainer "..o.trainer)
      if dir and not r.p.trainers[tostring(o.trainer)] then
        forget(r)
        r:talk(dir)
        check(r.battles[o.trainer],("trainer %d of map %d fights"):format(o.trainer,map))
      end
      check(r.p.trainers[tostring(o.trainer)],("trainer %d of map %d is beaten"):format(o.trainer,map))
      count=count+1
      if dir then
        lines=0
        r:talk(dir)
        check(lines>0,"and talks afterwards, "..o.trainer)
      end
    end end
  end
  print(count.." trainers")
end

-- 11. The ways in and out. The other end of three of them is in a region of
-- its own: Mt. Moon, Saffron's gate and the Cerulean Cave.
do
  local away={[107]=true,[390]=true,[145]=true}
  local count=0
  for _,map in ipairs(mine) do
    world:allObjects(map)
    for _,w in ipairs(world.events[map].warps) do
      local d=world:warp(map,w.x,w.z,{})
      if away[w.map] then away[w.map]="seen"
      else
        check(d and d.map==w.map,("the way from %d at %d,%d to %d"):format(map,w.x,w.z,w.map))
        count=count+1
      end
    end
  end
  check(count>50 and away[107]=="seen" and away[390]=="seen" and away[145]=="seen","warps: "..count)
end

-- 12. Something lives in the grass, the caves and the water at every hour.
do
  local places={}
  for _,map in ipairs(mine) do if Maps[map].land then
    local x0,x1,z0,z1=0,95,0,95
    if Maps[map].matrix==0 then x0,x1,z0,z1=1184,1439,32,255 end
    for z=z0,z1 do for x=x0,x1 do
      local cell=world:cell(map,x,z)
      if cell and cell.map==map then
        local tile=world:tile(map,x,z)
        local Wild=require("src.core.game4.battle.Wild")
        for _,surf in ipairs({false,true}) do
          local key=map..(surf and " water" or " land")
          if not places[key] and Wild.eligible(tile,surf) then places[key]={map,x,z,surf} end
        end
      end
    end end
  end end
  local names={}
  for key,at in pairs(places) do
    names[#names+1]=key
    for _,h in ipairs({6,12,23}) do
      local species
      for i=1,100 do
        world.random=function(n,m) return m and n or (i-1)%n+1 end
        species=species or world:encounter(at[1],at[2],at[3],h,at[4] and {surf=true} or nil)
      end
      check(species and species>0,("wild ones on %s at %d"):format(key,h))
    end
  end
  table.sort(names)
  check(#names>=14,"places: "..table.concat(names,", "))
end
os.date=date
T.finish()
