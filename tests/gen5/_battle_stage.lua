-- Battles on made-up data, for rules that don't need a cartridge. Species n
-- has type n%17, moves and items are whatever a test puts in.
local Battle=require("src.core.game5.Battle")
local Data=require("src.core.game5.battle.Data")
local Stage={}

local species=setmetatable({},{__index=function(all,id)
  local exp,kind={},id%17
  for level=1,101 do exp[level]=level^3 end
  all[id]={name="S"..id,base={80,80,80,80,80,80},kind=kind,secondary=kind,tint=0,effort={0,0,0,0,0,0},firstForm=0,forms=1,
    friendship=70,weight=500,abilities={1,1,1},catch=45,items={0,0,0},yield=60,genderRatio=127,hatch=20,groups={1,1},
    exp=exp,learn={{id=33,level=1}},canEvolve=id%2==0}
  return all[id]
end})

-- A move by its effect. Everything else has a plain default.
function Stage.move(data,id,effect,fields)
  local move={id=id,name="M"..id,kind=0,typeName="",category=1,power=60,accuracy=101,pp=10,priority=0,crit=0,flinch=0,flags=8,
    target=0,distant=false,stat=0,change=0,effect=effect or 0,ailment=0,chance=0,class=0,hits=0,minTurns=0,maxTurns=0,drain=0,heal=0,changes={}}
  for key,value in pairs(fields or {}) do move[key]=value end
  if move.category==0 and not (fields and fields.power) then move.power=0 end
  data.moves[id]=move
  return move
end
function Stage.item(data,id,effect,amount,fields)
  local item={id=id,effect=effect,amount=amount or 0,flung=0,fling=30,gift=0}
  for key,value in pairs(fields or {}) do item[key]=value end
  data.items[id]=item
  return item
end

-- Messages come out as <bank:number> with what was put into them.
function Stage.data()
  local text={get=function(_,bank,id) return "<"..bank..":"..id..">" end,open=function() return {} end}
  local data=setmetatable({cart={},text=text,species=species,items={},areas={},
    moves={}},{__index=Data})
  setmetatable(data.items,{__index=function(all,id) return Stage.item(data,id,0) and rawget(all,id) end})
  Stage.move(data,165,0,{power=50,kind=0})
  Stage.move(data,33,0,{power=50})
  return data
end

function Stage.mon(data,id,moves,fields)
  local mon={id=id,level=50,iv=31,exp=50^3,nature=0,ability=1,moves={},friendship=70,metLevel=5,gender=0}
  for i,move in ipairs(moves) do mon.moves[i]={id=move,pp=data:move(move).pp} end
  for key,value in pairs(fields or {}) do mon[key]=value end
  mon.maxHp=data:stat(mon,1)
  mon.hp=mon.hp or mon.maxHp
  return mon
end

function Stage.battle(data)
  local b=setmetatable({cart=data.cart,data=data,said={},lines={}},{__index=Battle})
  function b:msg(bank,id,...)
    self.lines[#self.lines+1]={bank=bank,id=id,...}
    return Battle.msg(self,bank,id,...)
  end
  return b
end

-- Starts a battle and stands still at the first choice. options are those of
-- Battle:begin. format 0 is a single battle.
function Stage.start(data,mine,theirs,options)
  options=options or {}
  local b=Stage.battle(data)
  local p={name="A",gender="boy",party=mine,noScene=true,money=1000,bag={}}
  if options.wild then
    options.mon=theirs[1]
    b:begin(p,"wild",options)
  else
    options.facilityTrainer={id=1,name="B",class=2,quotes={},party=theirs,format=options.format or 0,ai=0,items={},prize=10}
    b:begin(p,"trainer",options)
  end
  return Stage.run(b)
end

-- On to the next choice, or the end.
function Stage.run(b)
  for _=1,5000 do
    if b.result or b.mode~="message" then return b end
    b:advance()
  end
  error("the battle never asks for anything")
end

-- One turn of a single battle with the numbers of both moves.
function Stage.turn(b,mine,theirs)
  b.lines={}
  for i,slot in ipairs(b.foe.moves) do if i==theirs then b.pick=slot end end
  b:advance(1)
  Stage.run(b)
  if b.mode=="moves" then
    b:advance(mine)
    Stage.run(b)
  end
  return b
end

-- Whether a line came up since the last turn began.
function Stage.told(b,bank,id,last)
  for _,line in ipairs(b.lines) do if line.bank==bank and line.id>=id and line.id<=(last or id) then return line end end
  return false
end

return Stage
