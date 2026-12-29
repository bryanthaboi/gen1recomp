-- The story lesson and the two solo counters share performer selection
-- and placement. Only the show counter updates the Appeal record.
local Outfit=require("src.core.game5.activities.Outfit")
local Records=require("src.core.game5.activities.MusicalRecords")
local Lifecycle=require("src.core.game5.Lifecycle")
local Musical={}
Musical.shows={"Stardom","Forest Stroll","A Sweet Soirée","Exciting Nimbasa"}

function Musical.eligible(cart,mon)
  local outfit,err=Outfit.new(cart,mon)
  if err then return nil,err end
  return not not outfit
end

local function candidates(cart,p)
  if type(p)~="table" or type(p.party)~="table" or #p.party>6 then return nil,"Invalid party." end
  local indices={}
  for i=1,#p.party do
    local eligible,err=Musical.eligible(cart,p.party[i])
    if err then return nil,err end
    if eligible then indices[#indices+1]=i end
  end
  return indices
end

-- A missing archive must stop the invitation before any rewards or
-- flags change. An egg-only party takes the script's normal refusal.
function Musical.available(cart,p)
  local indices,err=candidates(cart,p)
  if err then return nil,err end
  return #indices>0
end

function Musical.select(g)
  local indices,err=candidates(g.cart,g.player)
  if err then return nil,err end
  if #indices==0 then return false end
  local names={}
  for i,index in ipairs(indices) do names[i]=g.battle:label(g.player.party[index]) end
  local selected=require("src.core.game5.menu.Services").choose(g,"Choose a performer",names)
  return indices[selected] or false
end

local function dress(g,index)
  local mon=g.player.party[index]
  local outfit,err=Outfit.new(g.cart,mon,Records.owned(Records.state(g.player)))
  if not outfit then return nil,err or "This Pokémon can't play Dress Up." end
  local track=g.track
  g:music(1108)
  require("src.core.game5.activities.Dressing").open(g,outfit,mon)
  g:music(track)
  return outfit
end

function Musical.dress(g,index)
  local outfit,err=dress(g,index)
  if not outfit then return nil,err end
  -- Bank 82 messages 5 and 8 distinguish an undecorated performer.
  return outfit.count>0 and 1 or 0
end

-- Member 156 entry 5. The owner reads one comment per performer, from
-- the last place to the first.
function Musical.review(g,result,stage)
  local top,low=0,255
  for i=0,3 do
    top,low=math.max(top,result.scores[i]),math.min(low,result.scores[i])
  end
  local function say(id,...)
    local words={...}
    local line=g.text:get(83,id,true):gsub("{(%x+):(%d+)}",function(kind,key)
      if kind=="be01" then return "\f" end
      if kind=="be00" then return "\n" end
      return assert(words[tonumber(key)+1],"unsupported message token "..kind)
    end)
    g:say((line:gsub("%s+$","")))
  end
  say(top>=100 and 8 or low>=70 and 5 or low>=30 and 6 or 7)
  for rank=4,1,-1 do
    local i=result.order[rank]
    local name=i==result.player and g.player.name or stage.trainers[i]
    local style,score=result.styles[i],result.scores[i]
    local word=g.text:get(75,style+4)
    say(style==4 and 10 or 9,name,word)
    say(score>=100 and 11 or score>=70 and 12 or score>=40 and 13 or score>=30 and 14
      or score>=20 and 15 or 16,name,word)
  end
  say(17)
end

-- Member 156 +0x7ff hides the empty places among the visitors and lets
-- the stylist comment again.
local seats={670,671,672,673,674,752,753,754,755,756}
function Musical.seat(g,state)
  for i,flag in ipairs(seats) do Lifecycle.setFlag(g,flag,Records.fan(state,i-1).type==4) end
  Lifecycle.setFlag(g,0x146,false)
end

-- Event 10441, the counter for Musicals with friends.
function Musical.together(g)
  local prompt=g.text:get(286,43,true):gsub("{be01:0}\n?","\f")
  if g:ask(prompt) then g:say("Musicals with friends are not available yet.") end
end

function Musical.play(g,state,practice)
  if require("src.core.game5.Inventory").count(g.player,578)==0 then
    return g:say("You need the Prop Case.")
  end
  local choose=require("src.core.game5.menu.Services").choose
  local index,err=Musical.select(g)
  if err then return g:say(err) end
  if not index then return end
  local show
  if not practice then
    show=choose(g,"Choose a Musical",Musical.shows)
    if not show then return end
  end
  local outfit,reason=dress(g,index)
  if not outfit then return g:say(reason) end
  if practice then
    g:say(outfit.count.." Props equipped, including "..#outfit.hands.." hand Props.")
  elseif g:ask("Begin "..Musical.shows[show].."?") then
    local performance=require("src.core.game5.activities.MusicalPerformance")
    local result,stage=performance.play(g,state,show,Musical.shows[show],g.player.party[index],outfit)
    if not result then
      if stage then g:say(stage) end
      return
    end
    Musical.seat(g,state)
    Musical.review(g,result,stage)
    local Photo=require("src.core.game5.activities.MusicalPhoto")
    local taken=Records.photo(stage,result,require("src.core.game5.Clock").date(g.player))
    Photo.open(g,taken)
    if g:ask((g.text:get(78,3):gsub("\n"," "))) then state.photo=taken end
    local lines={}
    for rank,i in ipairs(result.order) do
      local name=stage.names[i]..(i==result.player and " (you)" or "")
      lines[rank]=rank..". "..name.."  "..result.scores[i]
    end
    g:say(lines[1].."\n"..lines[2].."\f"..lines[3].."\n"..lines[4]
      .."\fAppeals used "..stage.appeals.."\nBest "..state.shows[show])
  end
end

return Musical
