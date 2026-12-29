-- The Wi-Fi Battle Rooms of the Battle Tower, in p.frontier.wifi:
--   rank, streak   the rank, 1 to 10, and the losses in a row at it
--   room           {rank=,room=,trainers=} as the last visit got them. A trainer
--                  is what the server sent or {id=,mons=} of the Tower's own
--   marks          {day=,rooms=} the rooms visited on a day, by UTC
--   result         what the last visit came to, for sending
--   leaders        {rank=,room=,list=}
-- src/frontier_data.c, src/frontier_field_system.c
local Avatar = require("src.core.game4.field.Avatar")
local Binary = require("src.import.gen5.Binary")
local Chat = require("src.core.game4.field.Chat")
local Dialogue = require("src.core.game4.Dialogue")
local Identity = require("src.core.game4.Identity")
local Mail = require("src.core.game4.Mail")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Save = require("src.core.game4.frontier.Save")
local Shiny = require("src.core.game4.battle.Shiny")
local Trainers = require("src.core.game4.frontier.Trainers")
local Wifi = {trainers=7,team=3,ranks=10,rooms=200,leaders=30,level=50}
local floor, max, min = math.floor, math.max, math.min

local ACTIVE = 4
local losses = {[0]=0,5,4,4,3,3,2,2,1,1,0,0}
local points = {[0]=0,3,4,5,6,7,8,9,10,10,10}
-- src/frontier_data.c:18
local templates = {
  {bank=0,number=0,words={Mail.trainer+7}},
  {bank=1,number=0,words={Mail.trainer+33}},
  {bank=2,number=0,words={Mail.feelings+10}},
  {bank=1,number=4,words={Mail.trainer+1}},
}

local function whole(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(value,most,check)
  if type(value)~="table" or #value>most then return false end
  local count=0
  for _ in pairs(value) do count=count+1 end
  if count~=#value then return false end
  for _,one in ipairs(value) do if not check(one) then return false end end
  return true
end
local function any() return true end

-- ------- what the save holds

local function line(value)
  return type(value)=="table" and whole(value.bank,0,4) and whole(value.number,0,Mail.sentences-1)
    and every(value.words,2,function(word) return whole(word,0,65535) end)
end
local function person(value)
  return type(value.name)=="string" and whole(value.gender,0,1) and whole(value.look,0,15)
end
local function fighter(mon)
  return type(mon)=="table" and whole(mon.species,1,493) and every(mon.moves,4,function(id) return whole(id,1,467) end)
    and mon.moves[1]~=nil
end
local function made(mon)
  return type(mon)=="table" and whole(mon.species,1,493) and whole(mon.form,0,63) and whole(mon.item,0,65535)
    and every(mon.moves,4,function(id) return whole(id,0,467) end) and whole(mon.pid,0,4294967295)
    and whole(mon.otId,0,4294967295) and whole(mon.iv,0,31) and whole(mon.mask,0,63) and whole(mon.friendship,0,255)
end
local function trainer(value)
  if type(value)~="table" then return false end
  if value.id then return whole(value.id,0,299) and every(value.mons,Wifi.team,made) and #value.mons==Wifi.team end
  return person(value) and every(value.team,Wifi.team,fighter) and #value.team==Wifi.team
    and (value.lines==nil or every(value.lines,3,line) and #value.lines==3)
end
local function place(value) return whole(value.rank,1,Wifi.ranks) and whole(value.room,1,Wifi.rooms) end
local checks = {
  rank=function(v) return whole(v,1,Wifi.ranks) end,
  streak=function(v) return whole(v,0,255) end,
  room=function(v)
    return type(v)=="table" and place(v) and every(v.trainers,Wifi.trainers,trainer) and #v.trainers==Wifi.trainers
  end,
  marks=function(v) return type(v)=="table" and whole(v.day,0,1e7) and type(v.rooms)=="table" end,
  result=function(v)
    return type(v)=="table" and place(v) and whole(v.wins,0,Wifi.trainers) and whole(v.score,v.wins*1000,v.wins*1000+983)
      and every(v.team,Wifi.team,fighter) and #v.team==Wifi.team
  end,
  leaders=function(v)
    return type(v)=="table" and place(v) and every(v.list,Wifi.leaders,function(one)
      return type(one)=="table" and person(one) and (one.line==nil or line(one.line))
    end)
  end,
}
function Wifi.valid(value)
  if type(value)~="table" then return false end
  for key,check in pairs(checks) do if value[key]~=nil and not check(value[key]) then return false end end
  return true
end

function Wifi.of(p)
  local saved=Save.of(p)
  if type(saved.wifi)~="table" then saved.wifi={} end
  return saved.wifi
end

-- ------- ranks

function Wifi.rank(p) return Wifi.of(p).rank or 1 end
function Wifi.points(p) return points[Wifi.rank(p)] end

-- src/frontier_field_system.c:573
function Wifi.won(p)
  local own,rank=Wifi.of(p),Wifi.rank(p)
  own.streak=nil
  Save.setFlag(p,ACTIVE,false)
  if rank==Wifi.ranks then return false,true end
  own.rank=rank+1
  return true,own.rank>=5
end
function Wifi.lost(p)
  local own,rank=Wifi.of(p),Wifi.rank(p)
  own.streak=Save.flag(p,ACTIVE) and min(255,(own.streak or 0)+1) or 1
  Save.setFlag(p,ACTIVE,true)
  if rank==1 or own.streak<losses[rank-1] then return false end
  own.rank,own.streak=rank-1,nil
  Save.setFlag(p,ACTIVE,false)
  return true
end

-- src/frontier_data.c:233
function Wifi.score(battle,tally)
  local spent=10*tally.turns+20*tally.fainted
  return 1000*(battle-1)+(spent>950 and 0 or 950-spent)+(tally.damage>970 and 0 or floor((1000-tally.damage)/30))
end
-- src/frontier_data.c:118
function Wifi.add(tally,more)
  for key,most in pairs({turns=65535,fainted=255,damage=65535}) do
    local sum=tally[key]+more[key]
    if sum<most then tally[key]=sum end
  end
end

-- ------- the Pokémon

local kept={"species","form","item","pid","friendship","ability","gender","nature","nickname","language","iv"}
local function copy(list)
  if type(list)~="table" then return nil end
  local out={}
  for key,value in pairs(list) do out[key]=value end
  return out
end

-- SetFrontierMon
function Wifi.pack(cart,p,record)
  local out={}
  for _,key in ipairs(kept) do out[key]=record[key] end
  out.moves,out.ivs,out.evs,out.ppUps=copy(record.moves),copy(record.ivs),copy(record.evs),copy(record.ppUps)
  out.otId=(record.otId or p.trainerId or 0)%65536
  out.friendship=Roster.friendship(cart,record)
  out.shiny=Shiny.native(p,record) or nil
  return out
end

local function record(entry)
  local out={level=Wifi.level,otId=entry.otId}
  for _,key in ipairs(kept) do out[key]=entry[key] end
  out.moves,out.ivs,out.evs,out.ppUps=copy(entry.moves),copy(entry.ivs),copy(entry.evs),copy(entry.ppUps)
  return out
end

function Wifi.fighter(cart,entry)
  local mon=Roster.mon(cart,record(entry))
  mon.shiny=entry.shiny==true
  return mon
end

-- Whether one that somebody sent can be fought, by the desk's own rules too.
function Wifi.fits(cart,entry)
  if not fighter(entry) then return false end
  local one=record(entry)
  if Trainers.banned(cart,one.species,one.form or 0) then return false end
  for i=1,6 do if one.ivs and not whole(one.ivs[i],0,31) then return false end end
  if one.iv and not whole(one.iv,0,31) or one.pid and not whole(one.pid,0,4294967295) then return false end
  if one.evs and not Identity.validEvs(one.evs) or not require("src.core.game4.SaveCheck").record(cart,one) then return false end
  local plain=Rules.mon(cart,one.species,Wifi.level,nil,one.moves,nil,nil,one.form)
  return one.ability==nil or one.ability==0 or one.ability==plain.ability or one.ability==plain.secondAbility
end

-- The same with nothing else in it, or nil.
function Wifi.clean(cart,entry)
  if not Wifi.fits(cart,entry) then return nil end
  local out=record(entry)
  out.level=nil
  out.otId=whole(entry.otId,0,65535) and entry.otId or 0
  out.shiny=entry.shiny==true or nil
  return out
end

-- ------- the trainers

local words=setmetatable({},{__mode="k"})
local function said(cart,value,fallback)
  words[cart]=words[cart] or Dialogue.new(cart)
  return Chat.text({cart=cart,dialogue=words[cart]},value or fallback)
end
function Wifi.says(cart,entry,which)
  if entry.id then return Trainers.says(cart,entry.id,which) end
  return said(cart,entry.lines and entry.lines[which+1],templates[which+1])
end
function Wifi.greeting(cart,leader) return said(cart,leader.line,templates[4]) end
function Wifi.lines() return {templates[1],templates[2],templates[3]} end

function Wifi.class(cart,entry)
  return entry.id and Trainers.record(cart,entry.id).class or Avatar.classes[entry.look+1]
end

-- As Trainers.opponent makes them.
function Wifi.opponent(cart,entry)
  if entry.id then return Trainers.opponent(cart,entry.id,entry.mons,Wifi.level) end
  local class=Wifi.class(cart,entry)
  local out={id=10000,class=class,name=entry.name,title=Rules.message(cart,730,class),party={},items={},
    wins=Wifi.says(cart,entry,1),loses=Wifi.says(cart,entry,2)}
  for i,mon in ipairs(entry.team) do out.party[i]=Wifi.fighter(cart,mon) end
  return out
end

-- Seven of them: the Tower's own come first where a room isn't full, and the
-- best of the players last.
function Wifi.fill(cart,rank,visitors,roll)
  local brackets,met,out=Binary.reader(cart:table("frontier.brackets")),{},{}
  local round=min(rank-1,6)
  local low,high=brackets.u16(round*4),brackets.u16(round*4+2)
  for i=1,Wifi.trainers-#visitors do
    local id
    repeat id=roll()%(high-low+1)+low until not met[id]
    met[id],out[i]=true,{id=id,mons=(Trainers.team(cart,id,Wifi.team,roll))}
  end
  for i=min(#visitors,Wifi.trainers),1,-1 do out[#out+1]=visitors[i] end
  return out
end

-- ------- rooms

local function today() return floor(os.time()/86400) end
function Wifi.marked(p,rank,room)
  local marks=Wifi.of(p).marks
  return marks~=nil and marks.day==today() and marks.rooms[rank.."/"..room]==true
end
function Wifi.enter(p,rank,room,trainers)
  local own,day=Wifi.of(p),today()
  local rooms=own.marks and own.marks.day==day and copy(own.marks.rooms) or {}
  rooms[rank.."/"..room]=true
  own.marks={day=day,rooms=rooms}
  own.room={rank=rank,room=room,trainers=trainers}
end

-- What the last visit came to. battle counts one more than was won.
function Wifi.record(cart,p,slots,battle,tally)
  local own=Wifi.of(p)
  local score=max(0,min(7983,Wifi.score(battle,tally)))
  local result={rank=own.room.rank,room=own.room.room,wins=floor(score/1000),score=score,team={}}
  for i,slot in ipairs(slots) do result.team[i]=Wifi.pack(cart,p,p.party[slot+1]) end
  own.result=result
end

return Wifi
