package.path="./?.lua;./?/init.lua;"..package.path
love=require("tests.love_stub")
local T=require("tests.harness")
local rom=os.getenv("BLACK_ROM")
local f=rom and io.open(rom,"rb")
if not f then print("[skip] BLACK_ROM is not set") os.exit(0) end
local cart=require("src.import.gen5.Cart").open(f:read("*a")) f:close()
local Battle=require("src.core.game5.Battle")
local Pair=require("tests.gen5._black_duel")
local data=Battle.new(cart).data

local function numbers(seed)
  return function(n) seed=seed*48271%2147483647 return seed%n+1 end
end

local function team(any,size,moves)
  local out={}
  for i=1,size do
    math.randomseed(any(1e6))
    local mon=data:mon(any(649),50,any(32)-1)
    local ids={}
    if moves then
      mon.moves={}
      while #mon.moves<4 do
        local id=any(559)
        if not ids[id] and id~=165 then ids[id]=true mon.moves[#mon.moves+1]={id=id,pp=math.min(data:move(id).pp,1+any(12))} end
      end
    end
    mon.item=any(3)>1 and ({135,234,275,268,270,158,157,149,217,213,220,265,287,297,272,273,541,564})[any(18)] or nil
    out[i]=mon
  end
  return out
end

local function state(b,mine,theirs)
  local out={b.turn,tostring(b.weather)}
  for _,party in ipairs({mine,theirs}) do
    for _,mon in ipairs(party) do
      out[#out+1]=mon.id..":"..mon.hp..":"..tostring(mon.status)..":"..tostring(mon.item)
      for _,move in ipairs(mon.moves) do out[#out+1]=move.pp end
    end
  end
  return table.concat(out," ")
end

local names={[0]="single","double","triple","rotation"}
local opposite={win="lose",lose="win",draw="draw"}
local seen={}
local turns5=0
for format=0,3 do
  local sizes=({[0]=3,4,6,4})[format]
  local broken,turns,ends=nil,0,{}
  for n=1,tonumber(os.getenv("DUELS")) or 60 do
    local any=numbers(n*7919+format)
    local teams={team(any,sizes,n%3>0),team(any,sizes,n%3>0)}
    local pair=Pair.new(cart,teams,n*31+1,format)
    local picks={numbers(n*3+1),numbers(n*5+2)}
    local steps=Pair.run(pair,function(b,seat)
      local roll=picks[seat+1]
      seen[b.mode]=true
      if b.mode=="commands" then
        local k=roll(100)
        return k<=2 and n%5==0 and 4 or k<=15 and 3 or k==21 and nil or 1
      end
      if b.mode=="ask" then return roll(2) end
      if roll(25)==1 then return nil end
      if b.mode=="moves" and (b.canShift or b.canTurn) and roll(5)==1 then
        turns5=turns5+1
        return b.canTurn and not b.canTurn[2] and 6 or 5
      end
      return roll(b.count)
    end)
    local a,c=pair[1],pair[2]
    turns=turns+a.turn
    ends[a.result or "?"]=(ends[a.result or "?"] or 0)+1
    if not steps or opposite[a.result]~=c.result or state(a,a.p.party,a.foes)~=state(c,c.foes,c.p.party) then
      broken=broken or ("%d: %s %s turn %d %d"):format(n,tostring(a.result),tostring(c.result),a.turn,c.turn)
    end
  end
  T.eq(broken,nil,names[format].." battles come out the same on both sides")
  local list={}
  for key,count in pairs(ends) do list[#list+1]=key.."="..count end
  table.sort(list)
  print(names[format],turns,table.concat(list," "))
end
for _,mode in ipairs({"commands","moves","party","target","ask"}) do T.check(seen[mode],mode.." was asked") end
T.check(turns5>0,"battlers shift and turn")


-- ------- what the other game may not send

local Json=require("src.link.Json")
local function meet(change,format)
  local any=numbers(77)
  local teams={}
  for i=1,2 do
    teams[i]={data:mon(500,50,31),data:mon(503,50,31),data:mon(497,50,31),data:mon(505,50,31)}
    teams[i][2].hp=0
  end
  local pair=Pair.new(cart,teams,5,format or 0)
  local wire=pair.wires[2]
  local send=wire.send
  wire.send=function(self,text) send(self,change(text,self.sent)) end
  Pair.run(pair,function(b) return b.mode=="commands" and 1 or any(b.count) end,5000)
  return pair[1].result,pair[1].turn
end
local function turn(choice)
  return function(text,sent)
    if sent>0 then return text end
    local said=Json.decode(text)
    said.choice={turn=choice}
    return Json.encode(said)
  end
end
local refused={
  ["an empty turn"]={},["no turn"]=false,["two actions in a single"]={{k="move",i=1,lane=1},{k="move",i=1,lane=1}},
  ["an unknown action"]={{k="win"}},["a move that isn't there"]={{k="move",i=9,lane=1}},
  ["Struggle with moves left"]={{k="move",i=0,lane=1}},["a target that isn't there"]={{k="move",i=1,lane=2}},
  ["a fainted Pokémon"]={{k="switch",i=2}},["the one that is out"]={{k="switch",i=1}},
  ["a Pokémon of no team"]={{k="switch",i=7}},["half a Pokémon"]={{k="switch",i=1.5}},
  ["a shift in a single"]={{k="shift"}},["a forced move without one"]={{k="forced"}},
}
for what,choice in pairs(refused) do
  local result,at=meet(turn(choice or nil))
  T.check(result=="bad" and at==1,"refused: "..what.." ("..tostring(result)..")")
end
T.eq((meet(turn({{k="move",i=1,lane=1}}),1)),"bad","one action for two Pokémon")
T.eq((meet(turn({{k="run"}}))),"win","giving up")
T.eq((meet(function() return "{" end)),"bad","no message at all")
T.eq((meet(function(text) return text..(" "):rep(3000) end)),"bad","a message without end")
T.eq((meet(function(text) local said=Json.decode(text) said.n=2 return Json.encode(said) end)),"bad","out of order")
T.eq((meet(function(text,sent)
  if sent<2 then return text end
  local said=Json.decode(text) said.sum=said.sum+1 return Json.encode(said)
end)),"differs","a battle that came out otherwise")

local pair=Pair.new(cart,{team(numbers(3),2),team(numbers(4),2)},9,0)
pair.wires[1].closed="gone"
for _=1,500 do
  local b=pair[1]
  if b.result then break end
  if b.mode=="wait" then b:update(1/60) elseif b.mode=="message" then b:advance() else b:advance(1) end
end
T.eq(pair[1].result,"gone","the other game leaves")

T.finish("Black duel")
