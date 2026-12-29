-- The story lesson and the two solo counters share performer selection
-- and placement. Only the show counter updates the Appeal record.
local Outfit=require("src.core.game5.activities.Outfit")
local Records=require("src.core.game5.activities.MusicalRecords")
local Lifecycle=require("src.core.game5.Lifecycle")
local Scenes=require("src.core.game5.Scenes")
local Binary=require("src.import.gen5.Binary")
local Musical={}

function Musical.title(g,show) return g.text:get(286,28+show,true) end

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
  local selected=require("src.core.game5.menu.Services").choose(g,"",names)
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

-- Bank 286, the texts of member 892.
local function line(g,id)
  return (g.text:get(286,id,true):gsub("{be01:0}\n?","\f"):gsub("{be00:0}",""):gsub("\f$",""))
end
local function choose(g,ids)
  local rows={}
  for i,id in ipairs(ids) do rows[i]=line(g,id) end
  local index=require("src.core.game5.menu.Services").choose(g,"",rows)
  return index and index<#rows and index or nil
end

-- +0x083d: Yes, No and Info, which explains one topic after another.
local function join(g,welcome,again)
  g:say(line(g,welcome))
  while true do
    local answer=require("src.core.game5.menu.Services").choose(g,"",{line(g,35),line(g,36),line(g,37)})
    if answer~=3 then return answer==1 end
    while true do
      g:say(line(g,59))
      local topic=choose(g,{60,62,64,66,68,34})
      if not topic then break end
      g:say(line(g,59+topic*2))
    end
    g:say(line(g,again))
  end
end

-- +0x0a60
local function performer(g)
  local able,err=Musical.available(g.cart,g.player)
  if err then return nil,err end
  if not able then return nil,line(g,44) end
  g:say(line(g,4))
  local index
  index,err=Musical.select(g)
  return index or nil,err
end

-- Member 892 +0x0b88 and +0x0bb4: the receptionist leads the way
-- through the door behind the counter.
local ways={show={id=0,guide=0xb88,player=0xb92},practice={id=16,guide=0xbb4,player=0xbbe}}
local function enter(g,way)
  local p=g.player
  local at={p.x,p.y,p.dir}
  Scenes.field(g,{script=Binary.reader(g.cart:member("a/0/5/7",892)),
    commands={{id=way.id,at=way.guide},{id=255,at=way.player}}})
  if way==ways.show then g.audio:effect(0x559) end
  Scenes.cover(g,"field",8)
  p.x,p.y,p.dir=at[1],at[2],at[3]
  g.field:clearAnimation()
end

-- +0x0802
local function goodbye(g) g:say(line(g,2)) end

-- Event 10441, the counter for Musicals with friends.
function Musical.together(g)
  if join(g,43,54) then g:say("Musicals with friends are not available yet.") end
  goodbye(g)
end

function Musical.play(g,state,practice)
  if not join(g,practice and 56 or 0,practice and 58 or 54) then return goodbye(g) end
  local index,err=performer(g)
  if err then g:say(err) end
  if not index then return goodbye(g) end
  local show
  if not practice then
    g:say(line(g,3))
    show=choose(g,{29,30,31,32,34})
    if not show then return goodbye(g) end
  end
  g:say(line(g,practice and 57 or 1))
  enter(g,practice and ways.practice or ways.show)
  local outfit,reason=dress(g,index)
  if not outfit then
    Scenes.reveal(g,8)
    return g:say(reason)
  end
  if practice then
    Scenes.reveal(g,8)
    goodbye(g)
  else
    local performance=require("src.core.game5.activities.MusicalPerformance")
    local result,stage=performance.play(g,state,show,Musical.title(g,show),g.player.party[index],outfit)
    Scenes.reveal(g,8)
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
  end
end

return Musical
