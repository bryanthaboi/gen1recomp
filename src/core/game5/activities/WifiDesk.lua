-- The Wi-Fi Train's attendant, its connection and the Performance Monitor.
-- Member 882 of a/0/5/7 with bank 9. The connection's lines are those of bank
-- 206, its number pad's of bank 25 and the monitor's of bank 57.
local Link=require("src.core.game5.global.Link")
local Pad=require("src.core.game5.global.Pad")
local Phrases=require("src.core.game5.script.Phrases")
local Rooms=require("src.online.global.Rooms")
local Services=require("src.core.game5.menu.Services")
local Standing=require("src.online.global.Standing")
local Train=require("src.core.game5.activities.WifiTrain")
local Wait=require("src.core.game5.global.Wait")
local Desk={}
local attendant,net,pad,monitor=9,206,25,57

local function words(g,bank,id,...)
  return require("src.core.game5.activities.Subway").fill(g,g.text:get(bank,id,bank==attendant),...)
end
local function flat(s) return (s:gsub("%s*[\n\f]%s*"," ")) end
local function station(g) return g.text:get(71,21,true) end

local function remote(g)
  return Rooms.new(Link.terminal(g),5,g,function(mon) return Train.clean(g.battle.data,mon) end,function(one)
    if one.number>=Phrases.sentences(g.text,one.bank) then return false end
    return (pcall(Phrases.text,g.text,{kind=one.bank,id=one.number,one.words[1],one.words[2]}))
  end)
end

local function ask(g,text,work) return Wait.run(g,station(g),text,work) end

local function trouble(g,why)
  g:say(words(g,net,why=="offline" and 16 or 13))
  return false
end

local function keep(g,state,change)
  local before=state.wifi
  local after={}
  for key,value in pairs(before or {}) do after[key]=value end
  state.wifi=after
  change(after)
  if Link.write(g) then return true end
  state.wifi=before
  return false
end

-- A number from 1 to most, or nil for Back.
local function number(g,kind,most)
  local digits=math.max(2,#tostring(most))
  while true do
    local typed=Pad.open(g,flat(words(g,pad,kind,("%0"..digits.."d"):format(most))),words(g,pad,3),words(g,pad,4),digits)
    if not typed then return end
    local n=tonumber(typed)
    if n>=1 and n<=most then return n end
    g:say(words(g,pad,kind+4,most))
  end
end

local function room(g,rooms,rank)
  local count,why=ask(g,words(g,net,26),function() return rooms:count(rank) end)
  if not count then return nil,why or "offline" end
  return number(g,1,count)
end

-- Overlay 21 command 0x68. True once a train of the player's rank is here.
function Desk.enter(g,state)
  local rooms,rank=remote(g),Train.rank(state)
  while true do
    local pick,why=room(g,rooms,rank)
    if why then return trouble(g,why) end
    if not pick then
      if g:ask(words(g,net,4)) then return false end
    elseif Standing.marked(state.wifi or {},rank,pick) then g:say(words(g,net,2))
    else
      local visitors
      visitors,why=ask(g,words(g,net,1,pick,rank),function() return rooms:enter(rank,pick) end)
      if visitors then
        if not keep(g,state,function(own) Standing.enter(own,rank,pick,Train.fill(rank,visitors)) end) then
          return trouble(g,"offline")
        end
        g:say(words(g,net,3))
        return true
      elseif why=="already" then g:say(words(g,net,2))
      elseif why~="no_room" then return trouble(g,why) end
    end
  end
end

-- Command 0x67.
function Desk.send(g,state)
  local result=state.wifi and state.wifi.result
  if not result then return trouble(g) end
  local p=g.player
  local body={look=Train.look(p),lines={},line=Train.line(p,4)}
  for i=1,3 do body.lines[i]=Train.line(p,i) end
  for key,value in pairs(result) do body[key]=value end
  local rooms=remote(g)
  local sent,why=ask(g,words(g,net,7),function() return rooms:send(body) end)
  -- One that the server will never take isn't offered again.
  local useless=why=="not_entered" or why=="bad_record"
  if not sent and not useless then return trouble(g,why) end
  if not keep(g,state,function(own) own.result=nil end) then return trouble(g,"offline") end
  if useless then return trouble(g,why) end
  g:say(words(g,net,8))
  return true
end

-- Command 0x69.
local function leaders(g,state)
  local rooms=remote(g)
  while true do
    local rank=number(g,2,Train.ranks)
    if not rank then
      if g:ask(words(g,net,9)) then return end
    else
      while true do
        local pick,why=room(g,rooms,rank)
        if why then return trouble(g,why) end
        if not pick then break end
        local list
        list,why=ask(g,words(g,net,1,pick,rank),function() return rooms:leaders(rank,pick) end)
        if list then
          if not keep(g,state,function(own) own.leaders={rank=rank,room=pick,list=list} end) then
            return trouble(g,"offline")
          end
          g:say(words(g,net,3))
          return g:say(words(g,attendant,60,rank,pick))
        elseif why~="no_room" then return trouble(g,why) end
      end
    end
  end
end

local function sendNow(g,state)
  if Desk.send(g,state) then g:say(words(g,attendant,59)) end
end

-- +0x475 to +0x7e0. Answers true to ride for the rank, false to ride the
-- train downloaded before, and nil to leave.
function Desk.welcome(g,state)
  g:say(words(g,attendant,4))
  if state.wifi and state.wifi.result and g:ask(words(g,attendant,58)) then return sendNow(g,state) end
  g:say(words(g,attendant,57,nil,Train.rank(state)))
  while true do
    g:say(words(g,attendant,24))
    local rows,acts={words(g,attendant,47),words(g,attendant,50)},{"board","leaders"}
    if state.wifi and state.wifi.room then rows[3],acts[3]=words(g,attendant,51),"earlier" end
    rows[#rows+1],acts[#acts+1]=words(g,attendant,48),"info"
    rows[#rows+1],acts[#acts+1]=words(g,attendant,49),"cancel"
    local act=acts[Services.choose(g,"",rows)]
    if act=="board" then return true
    elseif act=="earlier" then return false
    elseif act=="leaders" then return leaders(g,state)
    elseif act=="info" then
      g:say(words(g,attendant,19))
      g:say(words(g,attendant,20))
    else return end
  end
end

-- +0x159d.
function Desk.ready(g)
  while true do
    if g:ask(words(g,attendant,35)) then return "board" end
    if g:ask(words(g,attendant,39)) then return "rest" end
  end
end

-- +0x17d8.
function Desk.after(g,state,run)
  if not run.scored then return end
  if run.demoted then g:say(words(g,attendant,87,Train.rank(state))) end
  if g:ask(words(g,attendant,101)) then sendNow(g,state) end
end

function Desk.monitor(g,saved)
  local at=1
  while true do
    local rows={}
    for i,one in ipairs(saved.list) do rows[i]=("%2d  %s"):format(i,one.name) end
    at=Services.choose(g,words(g,monitor,1,saved.rank).."  "..words(g,monitor,2,nil,saved.room),rows,at)
    if not at then return end
    local one=saved.list[at]
    local said=one.line and {kind=one.line.bank,id=one.line.number,one.line.words[1],one.line.words[2]}
    g:say(g.text:get(191,Train.class(one.look)).." "..one.name.."\f"..Phrases.text(g.text,said or Phrases.saved({},4)))
  end
end

return Desk
