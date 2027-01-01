-- Every move, Ability and battle item of the cartridge in link battles whose
-- two games have to agree, and the numbers that the effects go by.
package.path="./?.lua;./?/init.lua;"..package.path
love=require("tests.love_stub")
local T=require("tests.harness")
local rom=os.getenv("BLACK_ROM")
local f=rom and io.open(rom,"rb")
if not f then print("[skip] BLACK_ROM is not set") os.exit(0) end
local cart=require("src.import.gen5.Cart").open(f:read("*a")) f:close()
local Battle=require("src.core.game5.Battle")
local Rules=require("src.core.game5.battle.Rules")
local Pair=require("tests.gen5._black_duel")
local data=Battle.new(cart).data

-- ------- rows
for id,stage in pairs({[163]=1,[75]=1,[348]=1,[480]=6,[524]=6,[33]=0}) do T.eq(data:move(id).crit,stage,"critical stage of move "..id) end
for id,effect in pairs({[389]=248,[264]=170,[200]=27,[14]=50,[504]=308,[476]=172,[507]=311,[495]=300,[501]=306}) do
  T.eq(data:move(id).effect,effect,"effect of move "..id)
end
T.check(Rules.flag(data:move(33),"contact") and not Rules.flag(data:move(89),"contact"),"contact")
T.check(Rules.flag(data:move(8),"punch") and Rules.flag(data:move(45),"sound"),"punches and sounds")
T.check(Rules.flag(data:move(14),"snatch") and Rules.flag(data:move(86),"reflect"),"Snatch and Magic Coat")
for id,effect in pairs({[158]=13,[201]=36,[214]=49,[221]=56,[230]=65,[232]=67,[253]=88,[269]=97,[211]=46}) do
  T.eq(data:item(id).effect,effect,"effect of item "..id)
end

-- ------- battles
local function numbers(seed)
  return function(n) seed=seed*48271%2147483647 return seed%n+1 end
end
-- Moves and Abilities come up in turn, so that none is left out.
local nextMove,nextAbility,nextItem=0,0,0
local items={}
for id=112,329 do items[#items+1]=id end
for id=538,564 do items[#items+1]=id end
local function team(any,size)
  local out={}
  for i=1,size do
    math.randomseed(any(1e6))
    local mon=data:mon(any(649),50,any(32)-1)
    mon.moves={}
    while #mon.moves<4 do
      nextMove=nextMove%559+1
      if nextMove~=165 then mon.moves[#mon.moves+1]={id=nextMove,pp=data:move(nextMove).pp} end
    end
    nextAbility,nextItem=nextAbility%164+1,nextItem%#items+1
    mon.ability,mon.item=nextAbility,items[nextItem]
    mon.gender=i%2
    out[i]=mon
  end
  return out
end
local function state(b,mine,theirs)
  local out={b.turn,tostring(b.weather)}
  for _,party in ipairs({mine,theirs}) do
    for _,mon in ipairs(party) do
      out[#out+1]=mon.id..":"..mon.hp..":"..tostring(mon.status)..":"..tostring(mon.item)
      for _,move in ipairs(mon.moves) do out[#out+1]=move.id.."/"..move.pp end
    end
  end
  return table.concat(out," ")
end
local names={[0]="single","double","triple","rotation"}
local opposite={win="lose",lose="win",draw="draw"}
for format=0,3 do
  local broken,turns,sizes=nil,0,({[0]=3,4,6,4})[format]
  for n=1,tonumber(os.getenv("DUELS")) or 40 do
    local any=numbers(n*6967+format)
    local teams={team(any,sizes),team(any,sizes)}
    local pair=Pair.new(cart,teams,n*37+1,format)
    for _,b in ipairs(pair) do b.p.noScene=true end
    local picks={numbers(n*3+1),numbers(n*5+2)}
    local ok,steps=pcall(Pair.run,pair,function(b,seat)
      local roll=picks[seat+1]
      if b.mode=="commands" then return roll(100)<=12 and 3 or 1 end
      if b.mode=="ask" then return 2 end
      if roll(25)==1 then return nil end
      return roll(math.max(1,b.count))
    end)
    local one,two=pair[1],pair[2]
    if not ok then broken="battle "..n..": "..tostring(steps)
    elseif not steps then broken="battle "..n.." never ends"
    elseif opposite[one.result]~=two.result then broken="battle "..n..": "..tostring(one.result).." and "..tostring(two.result)
    elseif state(one,one.p.party,one.foes)~=state(two,two.foes,two.p.party) then broken="battle "..n.." ends in two ways" end
    if broken then break end
    turns=turns+one.turn
  end
  T.check(not broken,names[format].." battles: "..(broken or turns.." turns"))
end

T.finish()
