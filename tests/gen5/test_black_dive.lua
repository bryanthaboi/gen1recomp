-- Diving, the Abyssal Ruins, building elevators and street musicians.
-- BLACK_ROM adds the real events and tables.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black diving")
local Dive=require("src.core.game5.field.Dive")
local Layers=require("src.core.game5.audio.Layers")
local C=require("src.core.game5.script.Commands")

T.eq(Dive.spot(240,800,275),241,"north entrance")
T.eq(Dive.spot(240,802,309),244,"south entrance")
T.eq(Dive.spot(240,803,275),nil,"open water")
T.eq(Dive.spot(1,800,275),nil,"another zone")
do
  local id=245
  local p={map="ruins",services={}}
  local g={player=p,field={zone=function() return {id=id} end}}
  local heard={}
  for i=1,502 do local event=Dive.step(g) if event then heard[#heard+1]=i..":"..event end end
  T.eq(table.concat(heard," "),"1:10461 101:10462 301:10463 451:10464 501:10465 502:10465","sounds in the ruins")
  T.check(Dive.valid(p.services),"valid step count")
  id=240
  Dive.step(g)
  T.eq(p.services.ruins,nil,"the count ends outside")
  T.check(not Dive.valid({dive={x=1,y=1}}),"invalid dive location")
end
do
  local sent={}
  local song={setTrackVolume=function(_,track,level) sent[track]=level end}
  local record={song=1058,ticks=60,groups={[0]={0},{8},{9},{},{},{},{},{},{}},zones={[255]=true}}
  local audio={id=1058,song=song}
  local g={audio=audio,player={map="bridge"},field={cart={},songLayers={record},zone=function() return {id=255} end}}
  Layers.enter(g)
  Layers.update(audio,0)
  T.eq(sent[8],0,"parts start silent")
  T.eq(sent[0],nil,"the main part is untouched")
  local temp={}
  local s={g=g,word=function() return 0x8010 end,value=function() return 1 end,write=function(_,id,n) temp[id]=n end}
  C[0xa3](s) C[0xa5](s)
  T.eq(temp[0x8010],1,"the musician plays")
  Layers.update(audio,1)
  T.eq(sent[8],63,"fading in")
  Layers.update(audio,1)
  T.eq(sent[8],127,"full volume")
  T.eq(sent[9],0,"other parts stay silent")
  C[0xa4](s) C[0xa5](s) Layers.update(audio,2)
  T.eq(sent[8],0,"stopped again")
  T.eq(temp[0x8010],0,"the musician rests")
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local layers=Layers.load(cart)
T.eq(#layers,3,"songs with musicians")
T.check(layers[2].zones[255] and layers[2].song==1058,"Village Bridge")

local function game(map,x,y)
  local p={map=map,x=x,y=y,dir="up",stage=6,flags={},vars={},party={{id=134,moves={{id=291,pp=5}}}},badges={},
    services={objects={},signs={},warps={}}}
  local g=setmetatable({player=p,field=field,text=text,cart=cart,time=0,said={}},{__index=require("src.core.Game5")})
  g.audio=setmetatable({},{__index=function() return function() end end})
  g.audio.layers=nil
  function g:say(line) self.said[#self.said+1]=line end
  function g:ask(line) self.said[#self.said+1]=line return true end
  function g:choose(_,rows) self.rows=rows return 1 end
  function g:place(target)
    for _,key in ipairs({"map","x","y","dir","rail"}) do p[key]=target[key] end
    self.placed=target
  end
  return g
end
local function drive(g,fn)
  local thread=coroutine.create(fn)
  g.script=thread
  for _=1,4000 do
    local ok,err=coroutine.resume(thread)
    assert(ok,err)
    if coroutine.status(thread)=="dead" then return end
    g.time=g.time+1
    if g.mode=="walkscene" or g.walkScene then field:clearAnimation() end
  end
  error("event did not end")
end

do
  local g=game("zone:240",801,276)
  drive(g,function() Dive.descend(g) end)
  T.eq(g.player.map,"zone:241","under Undella Bay")
  T.eq(g.player.rail,1,"on the arrival path")
  T.check(Dive.valid(g.player.services),"dive location can be saved")
  drive(g,function() Dive.surface(g) end)
  T.eq(g.player.map..":"..g.player.x..","..g.player.y,"zone:240:801,276","back where the dive began")
  T.eq(g.player.services.surf,"zone:240","afloat")
end
do
  local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",888))
  local floors=require("src.core.game5.script.Elevator").floors(r,0x88)
  T.eq(#floors,3,"three floors")
  T.eq(floors[1].zone..","..floors[2].zone..","..floors[3].zone,"44,45,46","office floors")
  local seen
  local s={g=setmetatable({text=text},{}),zone={id=44},bank=261,floors=floors,menu={}}
  C[0x1cc](s)
  seen=s.menu
  T.eq(#seen,2,"the current floor is left out")
  T.eq(seen[1].value,1,"second floor first")
end
T.finish()
