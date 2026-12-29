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
  local able={}
  for _,index in ipairs(indices) do able[g.player.party[index]]=true end
  return require("src.core.game5.menu.Member").pick(g,{action=117,banned=function(mon) return not able[mon] end}) or false
end

local function dressUp(g,outfit,mon)
  local track=g.track
  g:music(1108)
  require("src.core.game5.activities.Dressing").open(g,outfit,mon)
  g:music(track)
end

local function dress(g,index)
  local mon=g.player.party[index]
  local outfit,err=Outfit.new(g.cart,mon,Records.owned(Records.state(g.player)))
  if not outfit then return nil,err or "This Pokémon can't play Dress Up." end
  dressUp(g,outfit,mon)
  return outfit
end

function Musical.dress(g,index)
  local outfit,err=dress(g,index)
  if not outfit then return nil,err end
  -- Bank 82 messages 5 and 8 distinguish an undecorated performer.
  return outfit.count>0 and 1 or 0
end

-- The room behind the stage, zone 78 and member 156 of a/0/5/7. Overlay 10
-- +0x1678 puts the player two tiles further right for each place.
local room=78
local function act(g,stage,entry)
  local p=g.player
  local at={map="zone:"..room,x=8+2*stage.player,y=12,dir="up",swift=true}
  g.staging,g.blackHold=stage,true
  if p.map~=at.map or p.x~=at.x or p.y~=at.y then require("src.core.game5.Story").warp(g,at) end
  local ok,err=require("src.core.game5.script.Script").run(g,g.field:zone(at.map),entry)
  g.blackHold=true
  assert(ok,err)
end

-- +0x16c4 leads back to the lobby.
local function lobby(g)
  g.staging,g.blackHold=nil,true
  require("src.core.game5.Story").warp(g,{map="zone:77",x=14,y=12,dir="up",swift=true})
  g.blackHold=nil
  g.field:clearAnimation()
  Scenes.reveal(g,8)
end

local function photograph(g,state,stage,result)
  local taken=Records.photo(stage,result,require("src.core.game5.Clock").date(g.player))
  g.blackHold=nil
  require("src.core.game5.activities.MusicalPhoto").open(g,taken)
  if g:ask((g.text:get(78,3):gsub("\n"," "))) then state.photo=taken end
end

-- +0xaac: the owner's welcome, the Prop Case, the call to the stage,
-- the show, its photo and the owner's review.
function Musical.perform(g,state,show,index,company)
  local mon=g.player.party[index]
  local outfit,err=Outfit.new(g.cart,mon,Records.owned(state))
  if not outfit then return err or "This Pokémon can't play Dress Up." end
  local Performance=require("src.core.game5.activities.MusicalPerformance")
  local stage,result
  stage,err=Performance.new(g,state,show,Musical.title(g,show),mon,outfit,company)
  if not stage then return err end
  act(g,stage,3)
  g.blackHold=nil
  dressUp(g,outfit,mon)
  if company and not company:dressed(g,outfit) then return company:trouble(g) end
  act(g,stage,4)
  g.blackHold=nil
  result,err=Performance.play(g,state,stage)
  if not result then return err end
  stage=err or stage
  photograph(g,state,stage,result)
  stage.result=result
  act(g,stage,5)
end

-- Bank 286, the texts of member 892.
local function line(g,id)
  return (g.text:get(286,id,true):gsub("{be01:0}\n?","\f"):gsub("{be00:0}",""):gsub("{be02:%d+}",""):gsub("\f$",""))
end
local function choose(g,question,ids)
  local rows={}
  for i,id in ipairs(ids) do rows[i]=line(g,id) end
  local index=require("src.core.game5.menu.Services").ask(g,line(g,question),rows)
  return index and index<#rows and index or nil
end

-- +0x083d: Yes, No and Info, which explains one topic after another.
local function join(g,welcome,again)
  local question=welcome
  while true do
    local answer=require("src.core.game5.menu.Services").ask(g,line(g,question),{line(g,35),line(g,36),line(g,37)})
    if answer~=3 then return answer==1 end
    while true do
      local topic=choose(g,59,{60,62,64,66,68,34})
      if not topic then break end
      g:say(line(g,59+topic*2))
    end
    question=again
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

local function perform(g,state,index,title,company)
  local ok,trouble=pcall(Musical.perform,g,state,title,index,company)
  lobby(g)
  if trouble then
    assert(ok or type(trouble)~="table",trouble)
    g:say(tostring(trouble))
  end
end

-- Event 10441, the counter for Musicals with friends.
function Musical.together(g)
  if not join(g,43,54) then return goodbye(g) end
  local index,err=performer(g)
  if err then g:say(err) end
  if not index then return goodbye(g) end
  local Company=require("src.core.game5.activities.MusicalCompany")
  local company=Company.meet(g,Records.state(g.player),g.player.party[index],{
    role=function() return choose(g,51,{38,39,40}) end,
    show=function() return choose(g,3,{29,30,31,32,34}) end})
  if not company then return goodbye(g) end
  g:say(line(g,53))
  g.company=company
  enter(g,ways.show)
  perform(g,Records.state(g.player),index,company.group.show,company)
  g.company=nil
  company:leave()
end

function Musical.play(g,state,practice)
  if not join(g,practice and 56 or 0,practice and 58 or 54) then return goodbye(g) end
  local index,err=performer(g)
  if err then g:say(err) end
  if not index then return goodbye(g) end
  local show
  if not practice then
    show=choose(g,3,{29,30,31,32,34})
    if not show then return goodbye(g) end
  end
  g:say(line(g,practice and 57 or 1))
  enter(g,practice and ways.practice or ways.show)
  if practice then
    local outfit,reason=dress(g,index)
    Scenes.reveal(g,8)
    if not outfit then return g:say(reason) end
    return goodbye(g)
  end
  perform(g,state,index,show)
end

return Musical
