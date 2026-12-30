-- The Pokéathlon Dome: 122 to 124, 611, 712, 724, 725, 740, 741, 743 to 745,
-- 771, 772, 834 and 835. The screens are in src/core/game4/pokeathlon.
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local Shop=require("src.core.game4.pokeathlon.Shop")
local pause=coroutine.yield

-- Opens a screen over the field and waits until it calls done(result).
local function open(s,make)
  local task={}
  function task:update()
    if not self.open then
      self.open=true
      make(function(result) self.over,self.result=true,result end)
    end
    return self.over
  end
  s:flush()
  pause("task",task)
  return task.result
end

-- GetPokeathlonStat: what the scripts ask for, by number.
local stats={[10]="first",[11]="fans",[12]="joined",[13]="instructions",[14]="jumps",[15]="tackles",[16]="dashes",
  [17]="switches"}
for event=0,9 do stats[event]="event"..event end

-- The Aprijuice stand outside. Nobody can bring juice from elsewhere, so it
-- always sells the five of its own (ApricornBox_GetJuice). What a glass does
-- belongs to the Apricorn Box, which another file will add:
--   Aprijuice.pour(game,juice,done)   shows its party screen, done(used)
--   Aprijuice.effect(player,slot)     five changes of -128 to 127 or nil, see Course
local function juice(cart,index)
  local r=Data.reader(cart,"pokeathlon.juices")
  local out={index=index,fans=r.u16(index*8),mildness=r.u8(index*8+2),flavors={}}
  local total,best=0,nil
  for i=0,4 do
    local n=r.u8(index*8+3+i)
    out.flavors[i+1],total=n,total+n
    if n>0 and (not best or n>out.flavors[best]) then best=i+1 end
  end
  out.richness,out.best=math.min(100,total),best or 0
  return out
end

return {ops={
  [122]={"GiveAthletePoints","h",run=function(s,n) Save.addPoints(s.p,s:get(n)) end},
  [123]={"TakeAthletePoints","h",run=function(s,n) Save.addPoints(s.p,-s:get(n)) end},
  [124]={"CheckAthletePoints","hh",run=function(s,to,n) s:set(to,Save.points(s.p)>=s:get(n)) end},
  -- A course with an event that isn't built yet can't be started: it is as if
  -- the player had changed their mind at once.
  [611]={"Pokeathlon","bbhhhhh",run=function(s,_,supreme,course,cancelled,total,points,rank)
    local result=open(s,function(done)
      require("src.core.game4.pokeathlon.Course").open(s.game,{number=s:get(course),supreme=supreme~=0},done)
    end)
    s:set(cancelled,result.cancelled==true)
    s:set(total,result.total or 0);s:set(points,result.points or 0);s:set(rank,result.rank or 0)
    -- The field has its own music back.
    if s.game.audio and not result.cancelled then s.game.audio:play(s.p.map) end
  end},
  [712]={"PokeathlonRecords","b",run=function(s,kind)
    open(s,function(done) require("src.core.game4.pokeathlon.Records").open(s.game,kind,done) end)
  end},
  [724]={"GetPokeathlonStat","hh",run=function(s,stat,to)
    local name=stats[s:get(stat)]
    s:set(to,name and math.min(65535,Save.count(s.p,name)) or 0)
  end},
  [725]={"AdjustPokeathlonFans","bh",run=function(s,less,n) Save.fans(s.p,(less~=0 and -1 or 1)*s:get(n)) end},
  [740]={"LaunchApricornBoxForJuice","hh",run=function(s,index,used)
    local ok,module=pcall(require,"src.core.game4.Aprijuice")
    local drunk=false
    if ok and module.pour then
      drunk=open(s,function(done) module.pour(s.game,juice(s.cart,s:get(index)),done) end)
    end
    s:set(used,drunk and true or false)
  end},
  [741]={"GetApricornJuiceOffer","hhhh",run=function(s,slot,index,price,fans)
    local n=(tonumber(os.date("%w"))+2*s:get(slot))%5
    local offer,text=juice(s.cart,n),s.game.dialogue
    local cost=math.max(100,math.min(5000,math.floor(offer.fans/10)+2*offer.richness))
    s:set(index,n);s:set(price,cost);s:set(fans,offer.fans)
    s.buffers[1],s.buffers[2]=text:message(21,14+n),text:message(21,19+offer.best)
    s.buffers[3],s.buffers[4],s.buffers[5]=tostring(cost),tostring(offer.richness),tostring(offer.mildness)
  end},
  [743]={"ShowPokeathlonRecords","h",run=function(s,page)
    open(s,function(done) require("src.core.game4.pokeathlon.RecordsWindow").new(s.game,s:get(page),done) end)
  end},
  [744]={"CreateFriendshipRoomStatues","",run=function(s) require("src.core.game4.pokeathlon.Statues").set(s.game) end},
  [745]={"BufferPokeathlonCourseName","bh",run=function(s,slot,course)
    s.buffers[slot+1]=s.game.dialogue:message(313,s:get(course))
  end},
  [771]={"PokeathlonDailyMart","",run=function(s) open(s,function(done) Shop.open(s.game,"prizes",done) end) end},
  [772]={"PokeathlonDataCardMart","",run=function(s) open(s,function(done) Shop.open(s.game,"cards",done) end) end},
  [834]={"CheckDailyMartHasStock","h",run=function(s,to) s:set(to,Shop.hasPrizes(s.cart,s.p)) end},
  [835]={"CountDataCardsBought","h",run=function(s,to) s:set(to,Save.nextCard(s.p)) end},
}}
