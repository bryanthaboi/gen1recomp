-- Trade partners, the starter's box, the catching lesson, the save a common
-- event asks for and the pose with a found item.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black records")
local C=require("src.core.game5.script.Commands")
local Records=require("src.core.game5.script.Records")
local Services=require("src.core.game5.Services")

local function call(op,g,args,temp,zone)
  local at=0
  local function word() at=at+1 return args[at] end
  local s={g=g,slots={},word=word,byte=word,read=function(_,id) return temp[id] end,
    write=function(_,id,n) temp[id]=n end,zone=zone or {id=1}}
  s.value=function() local n=word() return n>=0x4000 and temp[n] or n end
  assert(C[op],("no command 0x%X"):format(op))(s)
  return s
end

local temp={}
local p={map="zone:1",party={{id=495,hp=20,maxHp=20},{id=1,hp=3,maxHp=20},{id=2,hp=0,maxHp=20,egg=true}},
  services={visited={},claimed={},care={},objects={}}}
local g={player=p,field={}}
call(0x239,g,{0x8010},temp)
T.eq(temp[0x8010],0,"nobody to trade with yet")
Records.traded(p,"BIANCA") Records.traded(p,"CHEREN") Records.traded(p,"BIANCA")
call(0x239,g,{0x8010},temp)
T.eq(temp[0x8010],2,"two people")
T.eq(Records.valid(p.services.partners),true,"partners can be saved")
T.eq(Records.valid({1}),false,"a partner without a name")
call(0x24c,g,{0x8010},temp) T.eq(temp[0x8010],1,"on foot")
p.services.surf="zone:1"
call(0x24c,g,{0x8010},temp) T.eq(temp[0x8010],0,"afloat")
p.services.surf=nil
for i,want in ipairs({1,0,1}) do
  call(0x101,g,{0x8010,i-1},temp) T.eq(temp[0x8010],want,"unhurt "..i)
end
call(0x21c,g,{8,3},temp)
T.eq(p.services.answers["8"],3,"survey answer")
T.eq(Records.answers(p.services.answers),true,"answers can be saved")
T.eq(Records.answers({["30"]=1}),false,"no question 30")
call(0x75,g,{16},temp) T.eq(g.field.heldItem,true,"item held up")
call(0x75,g,{8},temp) T.eq(g.field.heldItem,nil,"item away")
local fought
g.fight=function(_,kind) fought=kind return "win" end
call(0x17d,g,{},temp) T.eq(fought,"tutorial","catching lesson")
local Lifecycle=require("src.core.game5.Lifecycle")
local write=Lifecycle.write
for _,ok in ipairs({true,false}) do
  Lifecycle.write=function() return ok end
  call(0x137,g,{0x8010},temp)
  T.eq(temp[0x8010],ok and 1 or 0,"save result")
end
Lifecycle.write=write
T.check(require("src.core.game5.field.Movement").supports(0x9a),"lifting an item")

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local text=require("src.core.game5.Text").new(cart)
g.text=text
local s=call(0x5a,g,{0,1},temp)
T.eq(s.slots[0],"BULBASAUR","a word in a message")
local field=require("src.core.game5.Field").new(cart)
-- The Escape Rope in Wellspring Cave, taken on foot.
local Game5=require("src.core.Game5")
g=setmetatable({cart=cart,text=text,field=field,time=0,battle=require("src.core.game5.Battle").new(cart),said={},poses={},
  player={name="Test",gender="boy",map="zone:324",x=17,y=25,dir="up",stage=6,season=1,flags={},vars={},badges={},
    inventory={},party={},money=0,balls=0,potions=0,services={visited={},claimed={},care={},objects={}}}},{__index=Game5})
g.audio=setmetatable({fanfarePlaying=function() return false end},{__index=function() return function() end end})
function g:say(line) self.said[#self.said+1]=line self.poses[#self.poses+1]=self.field.heldItem or false end
local ball
for _,a in ipairs(field:zone("zone:324").list) do if a.script==7146 then ball=a end end
local thread=coroutine.create(function() assert(require("src.core.game5.script.Script").run(g,field:zone("zone:324"),7146,ball)) end)
g.script=thread
for _=1,2000 do
  assert(coroutine.resume(thread))
  if coroutine.status(thread)=="dead" then break end
  g.time=g.time+1/60
  if field.animation then
    field.animation:update(g.player,1/60)
    if field.animation.time>=field.animation.duration then field:clearAnimation() end
  end
end
T.eq(coroutine.status(thread),"dead","the item event ends")
T.check(g.said[1]:find("Escape Rope"),"found an item")
T.eq(g.poses[1],true,"held up while it is named")
T.eq(g.poses[2],false,"put away in the Bag")
T.eq(field.heldItem,nil,"walking again")
T.eq(field.models[136],136,"the boy's pose") T.eq(field.models[137],137,"the girl's pose")
T.finish()
