-- HEARTGOLD_ROM or SOULSILVER_ROM=/path/to/your.nds luajit tests/gen4/duel_test.lua
-- Two games fight each other and only tell each other their choices.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." battles between two players")
local cart=Johto.open()
if not cart then T.finish();return end
local Duel=require("src.core.game4.battle.Duel")
local Pair=require("tests.gen4.support.pair")
local Rules=require("src.core.game4.battle.Rules")
local eq,check=T.eq,T.check

local items={}
for id=135,327 do
  if require("src.core.game4.Inventory").holdable(cart,id) then items[#items+1]=id end
end
local function mon(level)
  local species=math.random(493)
  local out={species=species,level=level,moves={},iv=31,pid=math.random(0,2^31-1),
    item=math.random(4)>1 and items[math.random(#items)] or nil}
  local known={}
  while #out.moves<4 do
    local id=math.random(467)
    if not known[id] and id~=165 then known[id]=true out.moves[#out.moves+1]=id end
  end
  return Duel.entry(cart,{},out,level)
end
local function team(count,level)
  local out={}
  for i=1,count do out[i]=mon(level) end
  return out
end

local ends={}
local first,last=tonumber(os.getenv("DUEL_FROM")) or 1,tonumber(os.getenv("DUEL_TO")) or 40
for seed=first,last do
  math.randomseed(seed)
  local double=seed%2==0
  local count=math.random(double and 2 or 1,6)
  local teams={team(count,seed%3==0 and 100 or 50),team(math.random(double and 2 or 1,6),50)}
  local pair=Pair.new(cart,teams,seed*7919,double)
  local ran,ok=xpcall(Pair.run,debug.traceback,pair)
  check(ran and ok,"battle "..seed.." ends"..(ran and "" or ": "..tostring(ok)))
  local a,b=pair[1],pair[2]
  local want=({won="lost",lost="won",draw="draw"})[a.result]
  if not (want and b.result==want) then
    check(false,("battle %d: %s and %s, %s %s, turn %d and %d"):format(seed,tostring(a.result),tostring(b.result),
      tostring(a.duel.broken),tostring(b.duel.broken),a.turns,b.turns))
    if os.getenv("DUEL_TO") then
      for i=math.max(1,#a.said-14),#a.said do print("  0: "..a.said[i]:gsub("\n"," ")) end
      for i=math.max(1,#b.said-14),#b.said do print("  1: "..b.said[i]:gsub("\n"," ")) end
    end
  end
  if want then ends[a.result]=(ends[a.result] or 0)+1 end
end
check((ends.won or 0)>0 and (ends.lost or 0)>0,"either can win")

-- What the other game says is not believed.
local function lies(change)
  math.randomseed(3)
  local pair=Pair.new(cart,{team(3,50),team(3,50)},99,false)
  local wire=pair.wires[1]
  local send=wire.send
  function wire:send(text) send(self,change(text)) end
  Pair.run(pair)
  return pair[2]
end
local Exchange=require("src.battle.duel.Exchange")
local open=Exchange.take
local function forged(turn)
  math.randomseed(3)
  local pair=Pair.new(cart,{team(3,50),team(3,50)},99,false)
  local exchange=pair[2].duel.exchange
  function exchange:take() local answer,why=open(self) return answer and turn(answer) or nil,why end
  Pair.run(pair)
  return pair[2].duel.broken
end
eq(forged(function() return {turn={{m=9}}} end),"bad","a move that isn't there")
eq(forged(function() return {turn={{w=1}}} end),"bad","the one that is out already")
eq(forged(function() return {turn={}} end),"bad","no command")
eq(forged(function() return {} end),"bad","nothing at all")
eq(forged(function() return {turn={{m=1},{m=1}}} end),"bad","one command too many")
eq(lies(function(text) return "?"..text end).result,"broken","noise")

-- A team the cartridge doesn't allow.
local entry=mon(50)
for key,value in pairs({species=494,level=101,moves={},item=500000,evs={255,255,255,0,0,0},ability=900,form=77}) do
  local bad={}
  for k,v in pairs(entry) do bad[k]=v end
  bad[key]=value
  check(not Duel.team(cart,{bad}),"no team with a bad "..key)
end
check(not Duel.team(cart,{}) and not Duel.team(cart,{entry,entry,entry,entry,entry,entry,entry}),"1 to 6")
T.finish()
