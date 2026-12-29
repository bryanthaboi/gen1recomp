-- The Haircut Brothers, the accessories and backdrops of the Fashion Case, the
-- Dress-Up Shop and the pictures on its wall: 154, 155, 255, 256, 383, 403,
-- 404, 406, 492, 494, 516, 531, 828 and 830 to 833.
-- Reference: pokeheartgold's save_fashion.c, fashion_case_gifts.c and
-- scrcmd_party.c.
local DressUp=require("src.core.game4.DressUp")
local Mail=require("src.core.game4.Mail")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")

-- The Case holds nine of each of the first 61 accessories and one of each of
-- the others. The last four of the 18 backdrops are never drawn as a prize.
local stacked,drawn=61,14

local function most(id) return id<stacked and 9 or 1 end
local function count(p,id) return Profile.get(p,"accessories")[tostring(id)] or 0 end
local function room(p,id,more) return count(p,id)+more<=most(id) end
local function give(p,id,more)
  Profile.get(p,"accessories")[tostring(id)]=math.min(most(id),count(p,id)+more)
end

-- Backdrops are listed in the order they were given.
local function owned(p,id)
  for _,had in ipairs(Profile.get(p,"fashion").backdrops) do if had==id then return true end end
  return false
end
local function missing(p)
  local list={}
  for id=0,drawn-1 do if not owned(p,id) then list[#list+1]=id end end
  return list
end

-- What contests judge. Beauty also decides about Feebas, see Evolution.lua.
local values={[0]="cool","beauty","cute","smart","tough","sheen"}

local function name(bank)
  return function(s,slot,id) s.buffers[slot+1]=s.game.dialogue:message(bank,s:get(id)) end
end

return {ops={
  -- The screens lie over the field, and the script goes on when they are gone.
  [154]={"OpenDressUp","hhh",run=function(s,slot,to,explain)
    local mon,kept=s.p.party[s:get(slot)+1],false
    if mon then
      explain=s:get(explain)==1
      s:flush()
      DressUp.open(s.game,mon,explain,function(saved) kept=saved end)
      coroutine.yield("wait",0)
    end
    s:set(to,kept)
  end},
  -- 1 when there is nothing to look at.
  [155]={"OpenAccessoryPortrait","hh",run=function(s,entry,to)
    entry=s:get(entry)
    local empty=not DressUp.saved(s.p,entry)
    s:set(to,empty)
    if empty then return end
    s:flush()
    DressUp.show(s.game,entry)
    coroutine.yield("wait",0)
  end},
  [255]={"FashionEntryIsSaved","hh",run=function(s,entry,to) s:set(to,DressUp.saved(s.p,s:get(entry))~=nil) end},
  [256]={"FashionEntrySetMailWord","h",run=function(s,word)
    local picture=DressUp.saved(s.p,0)
    if picture then picture.word=s:get(word) end
  end},
  -- One word of the word picker names the picture. 0 when there is none.
  [492]={"PromptEasyChatOneWord","hhh",run=function(s,_,to,word)
    s:set(word,Mail.none)
    local picked
    s:flush()
    require("src.core.game4.mail.EasyChat").pick(s.game,{},1,function(words) picked=words end)
    coroutine.yield("wait",0)
    s:set(to,picked~=nil)
    if picked then s:set(word,picked[1] or Mail.none) end
  end},
  [494]={"BufferEasyChatWord","hh",run=function(s,slot,word)
    s.buffers[s:get(slot)+1]=Mail.word(s.cart,s:get(word)) or ""
  end},

  [383]={"MonAddFriendship","hh",run=function(s,points,slot)
    local mon=s.p.party[s:get(slot)+1]
    if mon then Roster.befriend(s.cart,s.p,mon,s:get(points)) end
  end},
  -- Nothing works any more on a coat that shines as much as it can.
  [828]={"MonAddContestValue","hbh",run=function(s,slot,kind,points)
    local mon,key=s.p.party[s:get(slot)+1],values[kind]
    if not mon or not key or (mon.sheen or 0)==255 then return end
    mon[key]=math.min(255,(mon[key] or 0)+s:get(points))
  end},

  [403]={"GiveAccessory","hh",run=function(s,id,more) give(s.p,s:get(id),s:get(more)) end},
  [404]={"CanGiveAccessory","hhh",run=function(s,id,more,to) s:set(to,room(s.p,s:get(id),s:get(more))) end},
  [406]={"GiveContestBackground","h",run=function(s,id)
    id=s:get(id)
    local list=Profile.get(s.p,"fashion").backdrops
    if not owned(s.p,id) then list[#list+1]=id end
  end},
  [516]={"BufferFashionName","bh",run=name(216)},
  [531]={"BufferBackgroundName","bh",run=name(218)},

  -- The drawing. It has 39 accessories, and may come up with one that there
  -- is no room for: the script looks at that.
  [830]={"CheckGiftAccessoriesFull","h",run=function(s,to)
    local full=true
    for i=1,39 do full=full and not room(s.p,s.cart:table("seal.gifts"):byte(i),1) end
    s:set(to,full)
  end},
  [831]={"GetRandomGiftAccessory","h",run=function(s,to)
    s:set(to,s.cart:table("seal.gifts"):byte(math.random(1,39)))
  end},
  [832]={"CheckHasAllBackdrops","h",run=function(s,to) s:set(to,not missing(s.p)[1]) end},
  [833]={"GetRandomMissingBackdrop","h",run=function(s,to)
    local list=missing(s.p)
    s:set(to,list[1] and list[math.random(1,#list)] or 0)
  end},
}}
