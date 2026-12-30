-- Prepared puzzle and travel fixtures. Only the in-memory slot is used.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black cave stone saves")
local Services=require("src.core.game5.Services")

local TownMap=require("src.core.game5.menu.TownMap")
TownMap.places=function() return {{zone=389,fly=true,flag=2480}} end
TownMap.name=function() return "Nuvema Town" end

-- Escape Rope and Fly place the player directly, outside Script.enter.
do
  local stones={map="zone:195",[0]={x=12,y=39}}
  local p={map=stones.map,flags={[25]=true,[100]=true},vars={[0x4001]=2,[0x401f]=3},
    inventory={[78]=1},party={{moves={{id=19}}}},
    services={stones=stones,escape={zone=194,anchor=0},visited={[389]=true}}}
  local g={player=p,field={}}
  function g.field.warp() return g.open and {map="zone:194"} or nil end
  function g.field.zone() return {id=389,matrix={owners=true},fly=true,escape=true} end
  function g.field.mapName() return "town" end
  function g.field.tile() return g.blocked and "wall" or "floor" end
  function g:place(target) self.player.map=target.map end
  function g:say() end
  g.battle={msg=function() return "" end}
  g.text={get=function() return "" end}
  T.check(not Services.escape(g) and p.services.stones==stones and p.inventory[78]==1,
    "a refused escape keeps puzzle and item")
  g.open=true
  T.check(Services.escape(g) and p.map=="zone:194" and not p.services.stones and not p.inventory[78],
    "an escape clears the active puzzle")
  T.check(not p.flags[25] and not p.vars[0x4001] and p.flags[100] and p.vars[0x401f]==3,
    "escape resets only map locals")
  p.vars[0x4001],g.blocked=2,true
  T.check(not Services.fly(g,389) and p.vars[0x4001]==2,"blocked flight preserves locals")
  g.blocked=false
  T.check(Services.fly(g,389) and not p.vars[0x4001],"flight to another map resets locals")
  p.vars[0x4001]=1
  T.check(Services.fly(g,389) and p.vars[0x4001]==1,"same-map flight keeps locals")
end

local source=os.getenv("BLACK_ROM")
if not source then T.finish() return end
require("src.core.GameVersion").set("black")
local Save=require("src.core.SaveData")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local fs=love.filesystem
assert(Save.persistenceFs()==fs)
Save.setActiveSlot("black","slot1")
local path="saves/black/slot1.lua"
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=g.player
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,50)
g:place({map="zone:195",x=16,y=39,dir="left"})

local function step(dir)
  g:walk(dir)
  for _=1,600 do
    assert(not g.scriptError,g.scriptError)
    if g:quickSaveAllowed() then return end
    g:step(1/60)
  end
  error("busy after "..dir.." on "..g.player.map)
end
local function stone(x)
  local a=g.field:objectAt(g.player,x,39)
  return a and a.model==253
end
T.check(stone(15),"initial stone")
g:quickSave()
local original=assert(fs.read(path))
step("left")
T.check(stone(12) and not stone(15),"stone moved before save")
g:quickSave()
local moved=fs.read(path)
T.check(moved~=original and fs.read(path..".bak")==original,"backup precedes push")
local copy=assert(Persistence.read(g,"slot1"))
T.same(copy.services.stones,p.services.stones,"Continue preserves active stone records")
T.check(copy.services.stones.map==p.map and copy.services.stones[0].x==12,"stone zero retained")
p.services.stones=nil
g:quickLoad()
T.check(g.player~=p and stone(12) and not stone(15),"reload rebuilds moved stone")
p=g.player

local valid=p.services.stones
local function reject(value,label)
  p.services.stones=value
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not ok and reason=="invalid",label)
end
reject(false,"false record")
reject({map="zone:196",[0]=valid[0]},"record from another map")
reject({map=p.map,[12]=valid[0]},"unknown stone index")
reject({map=p.map,[0]={x=-1,y=39}},"invalid position")
T.check(fs.read(path)==moved and fs.read(path..".bak")==original,"bad records preserve both copies")
fs.write("saves/black/slot2.lua",Serializer.encode(p))
local bad,found,_,reason=Persistence.read(g,"slot2")
T.check(not bad and found and reason=="damaged","refuse malformed stone on disk")
p.services.stones=valid

-- Start the exit check at the paired stair with the restored puzzle.
g:place(assert(g.field:warp(p,195,2)))
T.check(stone(12),"same-map placement preserves the current puzzle")
step("left")
T.check(p.map=="zone:196" and not p.services.stones,"exit clears the previous floor")
step("right")
T.check(p.map=="zone:195" and stone(15) and not stone(12),"fresh entry restores original positions")
T.eq(fs.read(path),moved,"travel does not change the stored puzzle")
g:quickLoad()
T.check(g.player.map=="zone:195" and stone(12) and not stone(15),"reload after re-entry restores the push")
T.finish()
