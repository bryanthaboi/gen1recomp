-- Prepared profiles only. The optional cartridge fixture uses the field Bag
-- and ordinary cave steps with in-memory slots and no captures.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black Repel")
local Repel=require("src.core.game5.Repel")
local Inventory=require("src.core.game5.Inventory")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local p=Profile.new()
p.name="Test"
local g={player=p,field={tile=function() return "floor" end}}
local fs=love.filesystem
local path="saves/black/slot1.lua"
assert(Persistence.write(g,"slot1"))
local old=assert(fs.read(path))
T.eq(assert(Persistence.read(g,"slot1")).repelSteps,nil,"older slot has no active effect")
for _,bad in ipairs({0,-1,251,1.5,true,"100",{}}) do
  p.repelSteps=bad
  T.check(not Persistence.write(g,"slot1") and fs.read(path)==old and not fs.getInfo(path..".bak"),
    "invalid duration cannot rotate the slot")
  T.check(not Profile.restore(p,g.field,g.battle),"invalid duration cannot resume")
end
p.repelSteps=nil
T.check(not Repel.use(g,79) and not p.repelSteps,"empty stack")
T.check(not Repel.isItem(78),"Escape Rope is distinct")
T.check(Repel.allow(g,{}) and not Repel.step(g),"inactive effect requires no encounter draw")

-- Supply just the slot levels. A rejected slot must never create a battler.
local function candidates(first,second)
  local draws=0
  local function slot()
    draws=draws+1
    return 500+draws,assert(({first,second})[draws]),draws
  end
  g.battle={data={wildSlot=slot,mon=function(_,id,level,iv,form)
    assert(iv==nil)
    return {id=id,level=level,form=form}
  end}}
  local options={method=second and 2 or 1,paired=second~=nil}
  local pass=Repel.allow(g,options)
  T.eq(draws,second and 2 or 1,"one draw per candidate")
  return pass,options
end
p.repelSteps=10
p.party={{hp=0,level=1},{hp=1,egg=true,level=1},{hp=10,level=20},{hp=10,level=5}}
T.check(not candidates(19),"skip fainted members and eggs")
T.check(candidates(20),"equal level allowed")
T.check(candidates(21),"higher level allowed")
T.check(not candidates(19,18),"both weak")
local pass,options=candidates(19,20)
T.check(pass and options.species==502 and options.form==2 and not options.secondWild and options.paired==false,
  "second survivor becomes sole opponent")
pass,options=candidates(20,19)
T.check(pass and options.species==501 and not options.secondWild and options.paired==false,"first survivor only")
pass,options=candidates(20,21)
T.check(pass and options.species==501 and options.secondWild.id==502 and options.secondWild.level==21,
  "both survivors retained")
p.party[3].hp=0
T.check(candidates(5),"re-evaluate the lead for each encounter")

local source=os.getenv("BLACK_ROM")
if not source then return T.finish() end
require("src.core.GameVersion").set("black")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
p=g.player
p.name,p.stage,p.starter,p.season="Test",5,495,4
p.party[1]=g.battle:mon(497,80,20)
g:place({map="zone:202",x=60,y=14,dir="left"})
local function use(id)
  g:event(require("src.core.game5.Apps").open,2,function() end)
  for i,item in ipairs(g.items) do if item==id then g.cursor=i end end
  assert(g.items[g.cursor]==id)
  g:press("a")
  assert(g.bagDetail=="use")
  g:press("a")
  assert(g.mode=="dialogue")
  local message=table.concat(g.page," ")
  while g.mode=="dialogue" do g:press("a") end
  return message
end
for _,item in ipairs({{76,200},{77,250},{79,100}}) do
  local id,duration=unpack(item)
  assert(Inventory.add(p,id))
  T.check(use(id):find(g.text:get(54,id),1,true),"field use names the item")
  T.check(p.repelSteps==duration and Inventory.count(p,id)==0,"consume one stack unit")
  assert(Inventory.add(p,77))
  T.check(use(77):find("still linger",1,true) and p.repelSteps==duration and Inventory.count(p,77)==1,
    "no replacement while active")
  assert(Inventory.remove(p,77))
  assert(Persistence.write(g,"slot2"))
  p=assert(Persistence.read(g,"slot2"))
  g.player=p
  T.check(p.repelSteps==duration and Inventory.count(p,id)==0,"duration and spent item persist")
  if id~=79 then p.repelSteps=nil end
end
local checks,draws=0,0
local rate,slot=g.battle.rate,g.battle.data.wildSlot
function g.battle:rate(...)
  checks=checks+1
  return rate(self,...)
end
function g.battle.data:wildSlot(...)
  draws=draws+1
  return slot(self,...)
end
-- Fix the ordinary random stream so this small walk always rolls a slot.
math.randomseed(12345)
for i=1,100 do
  g:walk(i%2==1 and "left" or "right")
  assert(g.motion)
  for _=1,15 do
    g:step(1/60)
    if not g.motion then break end
  end
  assert(not g.motion and not g.encounter)
  if i<100 then assert(p.repelSteps==100-i and g.mode=="field") end
  if i==50 then
    assert(Persistence.write(g,"slot2"))
    p=assert(Persistence.read(g,"slot2"))
    g.player=p
    T.eq(p.repelSteps,50,"mid-effect Continue")
  end
end
T.check(draws>0 and checks==97 and g.steps==100 and not next(p.seen),"weak rolls preserve cadence and seen list")
T.check(not p.repelSteps and g.mode=="dialogue" and g.page[1]==g.text:get(263,0,true),"final step expires once")
while g.mode=="dialogue" do g:press("a") end
T.check(not Repel.step(g) and Inventory.add(p,79) and use(79) and p.repelSteps==100,"reuse after expiry")
local battle=require("src.core.game5.Battle").new(cart)
T.check(battle:begin(p,"wild",{species=504,level=2}) and battle.foe.level==2,"scripted wild unaffected")
-- An allowed cave opponent must get through Battle.begin without any new
-- slot draw, even if the personal data and battle presentation need setup.
p.party[1]=g.battle:mon(495,5,20)
local encounter={area=46,method=1,season=4,cave=true}
local before=draws
assert(Repel.allow(g,encounter))
assert(g.battle:begin(p,"wild",encounter))
T.check(draws==before+1 and g.battle.foe.id==encounter.species and g.battle.foe.level==encounter.level
  and g.battle.foe.form==encounter.form,"use the accepted slot exactly once")
T.finish()
