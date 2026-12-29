local T=require("tests.harness").suite("Black shared commands")
local Script=require("src.core.game5.script.Script")
local Common=require("src.core.game5.script.Common")
local Field=require("src.core.game5.Field")
local Services=require("src.core.game5.menu.Services")
local FieldServices=require("src.core.game5.Services")

local function words(...)
  local out={}
  for i=1,select("#",...) do
    local n=select(i,...)
    out[i]=string.char(n%256,math.floor(n/256)%256)
  end
  return table.concat(out)
end

local rows={[1]="Yes",[2]="No",[3]="Coffee",[4]="Tea",[5]="Nothing",[9]="Which one?",
  [10]="1, {be02:20}2, and{be02:20}... Ta-da!{be05:3}{be05:5}"}
local function run(body,options)
  options=options or {}
  local p={stage=5,flags={},vars={},map="zone:7",x=1,y=1,dir="up",money=options.money or 0,
    party=options.party or {},boxes=options.boxes or {},name="A"}
  local g={time=0,player=p,said={},asked={},fights={},audio={effect=function() end},
    text={get=function(_,_,id) return rows[id] end},
    battle={label=function(_,mon) return mon.name end},
    field={clearAnimation=function() end},
    cart={member=function() return words(2,0,0xfd13)..body end}}
  function g:say(text) self.said[#self.said+1]=text end
  function g:ask(text,negative)
    self.asked[#self.asked+1]={text=text,negative=negative}
    return options.answer
  end
  function g:fight(kind,o)
    self.fights[#self.fights+1]={kind=kind,o=o}
    return options.result
  end
  local zone={id=7,script=14,init=15,text=22,warps={[0]={x=5,y=6,width=1,height=1,zone=8,anchor=0}}}
  local ok,err
  local co=coroutine.create(function() ok,err=Script.run(g,zone,1) end)
  assert(coroutine.resume(co))
  for _,key in ipairs(options.keys or {}) do
    if coroutine.status(co)=="dead" then break end
    if g.mode=="services" then
      g.resume=function(_,v) assert(coroutine.resume(co,v)) end
      Services.press(g,key)
    end
  end
  g.pending=coroutine.status(co)~="dead"
  return g,p,ok,err
end
local function byte(...) return string.char(...) end

-- Encounter flags 0x20 and 8 with a level held in a variable.
local start=words(0x28,0x8021,20,0x178,638,0x8021,0x28,0x17b,0x4001,0x17c,0x4002,2)
for result,want in pairs({caught={1,0},run={1,1},win={1,2}}) do
  local g,p,ok,err=run(start,{result=result})
  T.check(ok,err)
  local fight=g.fights[1]
  T.check(fight and fight.kind=="wild" and fight.o.species==638 and fight.o.level==20,"static encounter")
  T.check(fight and fight.o.hidden and fight.o.gender==0,"encounter ability and gender")
  T.eq(p.vars[0x4001],want[1],result.." survives")
  T.eq(p.vars[0x4002],want[2],result.." outcome")
end
do
  local g,p,ok,err=run(words(0x178,638,42,1,0x17b,0x4001,2),{result="lose"})
  T.check(ok,err)
  T.eq(p.vars[0x4001],0,"defeat is reported")
  T.check(not g.fights[1].o.hidden and not g.fights[1].o.gender,"ordinary encounter")
end

-- Command 6 reads a value and changes nothing.
do
  local _,p,ok,err=run(words(0x28,0x4001,7,6,0x4001,2))
  T.check(ok,err)
  T.eq(p.vars[0x4001],7,"observed variable is kept")
end

local function menu(cancel,cursor)
  return words(0xb2)..byte(31,1)..words(cursor or 0)..byte(cancel)..words(0x4001)
    ..words(0xaf,3,0xffff,10,0xaf,4,0xffff,11,0xaf,5,0xffff,12,0xb0,2)
end
do
  local _,p,ok,err=run(menu(1),{keys={"down","a"}})
  T.check(ok,err)
  T.eq(p.vars[0x4001],11,"list choice")
  _,p=run(menu(1,2),{keys={"a"}})
  T.eq(p.vars[0x4001],12,"list opens on its cursor")
  _,p=run(menu(1),{keys={"b"}})
  T.eq(p.vars[0x4001],0xfffe,"cancelled list")
  _,p=run(menu(0),{keys={"b","a"}})
  T.eq(p.vars[0x4001],10,"list without cancel")
  local g=run(words(0x34,9,2)..menu(1),{keys={"a"}})
  T.eq(g.said[1],"Which one?","list question")
  local yes=words(0x34,9,2,0xb2)..byte(31,1)..words(0)..byte(1)..words(0x4001)
    ..words(0xaf,1,0xffff,0,0xaf,2,0xffff,1,0xb0,2)
  g,p,ok,err=run(yes,{answer=true})
  T.check(ok,err)
  T.check(g.asked[1] and g.asked[1].text=="Which one?" and not g.asked[1].negative,"question starts on yes")
  T.eq(p.vars[0x4001],0,"yes value")
end

do
  local body=words(0x40,31,1,0xfb,0x4001,300,0xfa,300,0x42,0xfb,0x4002,300,0x41,2)
  local _,p,ok,err=run(body,{money=500})
  T.check(ok,err)
  T.check(p.money==200 and p.vars[0x4001]==1 and p.vars[0x4002]==0,"price and balance")
end

do
  local party={{name="Pip",level=5},{name="Bud",level=9}}
  local body=words(0x107,0x4001,0x4002,0,0x54)..byte(3)..words(0x4002,2)
  local _,p,ok,err=run(body,{party=party,keys={"down","a"}})
  T.check(ok,err)
  T.check(p.vars[0x4001]==1 and p.vars[0x4002]==1,"party choice")
  _,p=run(body,{party=party,keys={"b"}})
  T.eq(p.vars[0x4001],0,"party choice cancelled")
end

do
  local boxes={{{id=1},{id=2,egg=true}},{[4]={id=3}}}
  for mode,want in pairs({[0]=3,2,2,1,0,717}) do
    local _,p,ok,err=run(words(0x121,0x4001,mode,2),{boxes=boxes})
    T.check(ok,err)
    T.eq(p.vars[0x4001],want,"box count "..mode)
  end
end

do
  local _,p,ok,err=run(words(0x1eb,0,23,0xfffa,50,2))
  T.check(ok,err)
  local z={id=7,matrix=1,warpCount=1,warps={[0]={x=5,y=6,width=1,height=1,zone=8,anchor=0}},triggers={}}
  local r=require("src.import.gen5.Binary").reader(("\0"):rep(8*32*32))
  local field=setmetatable({gridCell=function() return 1,7 end,mapName=function(_,id) return "zone:"..id end,
    block=function() return {r=r,grid=0,width=32,height=32} end,zone=function() return z end,
    objectAt=function() end,curtains=function() end,
    warp=function(_,_,zone) return {map="zone:"..zone} end},{__index=Field})
  local away=field:tile(p,23,50)
  T.check(type(away)=="table" and away.map=="zone:8","moved door leads out")
  T.eq(field:tile(p,5,6),"floor","old doorway is closed")
  T.check(FieldServices.valid({services=p.services},{},nil),"moved door is saved")
  Script.resetLocal(p,z)
  T.eq(p.services.warps,nil,"a new visit restores the doors")
end

T.eq(select(1,Common.resolve(2260)),859,"shared event member")
T.eq(select(2,Common.resolve(10406)),2,"shared event entry")
T.raises(function() Common.resolve(1999) end,"unsupported common event","unknown shared event")
do
  local g,_,ok=run(words(0x34,10,0,2))
  T.check(ok,"message with pauses and sounds")
  T.eq(g.said[1],"1, 2, and... Ta-da!","timing and sound tokens stay out of the text")
end
T.finish()
