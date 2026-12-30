-- The Vs. Recorder: the player's own Battle Video and three of others. Labels
-- come from system bank 5.
local Recording=require("src.core.game5.battle.Recording")
local Recorder={places=3}
local trains={[67]=126,[68]=131,[69]=127,[70]=132,[71]=128,[72]=133,[73]=129}

local function label(g,id,name)
  return (g.text:get(5,id):gsub("{0100:0}",function() return name end):gsub("{.-}",""):gsub("\n"," "))
end
Recorder.label=label

-- A line with the number of a video, 2, 5 and 5 digits.
function Recorder.numbered(g,id,number)
  local parts={["{0201:0}"]=number:sub(1,2),["{0204:1}"]=number:sub(3,7),["{0204:2}"]=number:sub(8)}
  return (g.text:get(5,id):gsub("{%x+:%d}",parts):gsub("{.-}",""))
end

local function choose(g,title,rows,at)
  return require("src.core.game5.menu.Services").choose(g,title,rows,at)
end
Recorder.choose=choose

local function store(g)
  local s=g.player.services
  return s and s.activities
end

function Recorder.play(g,video)
  if video.version~=Recording.version then return g:say(label(g,277)) end
  if not Recording.check(g.battle.data,video) then return g:say(label(g,264)) end
  local p,options=Recording.options(g.battle.data,video)
  p.speed,p.noScene,p.season=g.player.speed,g.player.noScene,g.player.season
  options.player=p
  if g:fight("trainer",options)=="corrupted" then g:say(label(g,264)) end
end

-- Which train and car, from a video or from a row of a list.
function Recorder.line(g,one)
  return label(g,trains[one.platform or one.type]).."   "..(one.car or one.streak)
end

-- subject is a video, or a row of a list that may not have its video yet.
function Recorder.profile(g,subject)
  local video=subject.log and subject or subject.video
  local rows={Recorder.line(g,video or subject)}
  if subject.number then rows[2]=Recorder.numbered(g,12,subject.number) end
  if video then
    for _,team in ipairs({video.party,video.partner and video.partner.party or {}}) do
      for _,mon in ipairs(team) do rows[#rows+1]=g.battle:label(mon) end
    end
  else
    for side=1,subject.four and 2 or 1 do
      for _,mon in ipairs(subject.cast[side]) do rows[#rows+1]=g.text:get(70,mon.species) end
    end
  end
  choose(g,label(g,14,subject.name),rows)
end

local function write(g) return require("src.core.game5.Lifecycle").write(g) end

-- slot 0 is the player's own.
local function delete(g,slot,name)
  if not g:ask(label(g,321,name),true) then return end
  local s=store(g)
  local own,others=s.video,s.others
  if slot==0 then s.video=nil
  else
    s.others={}
    for key,one in pairs(others) do if key~=tostring(slot) then s.others[key]=one end end
    if not next(s.others) then s.others=nil end
  end
  if write(g) then
    g:say(g.text:get(5,324):match("^[^\n]+"))
    return true
  end
  s.video,s.others=own,others
  g:say(label(g,315))
end

local function places(g)
  local s,rows=store(g),{}
  for i=1,Recorder.places do
    local one=s and s.others and s.others[tostring(i)]
    rows[i]=one and label(g,26,one.name).."   "..Recorder.line(g,one.video) or label(g,9)
  end
  return rows
end

-- Puts a video of somebody else in one of the places. True when it's there.
function Recorder.save(g,row)
  local s=require("src.core.game5.activities.MusicalRecords").state(g.player)
  local others=s.others or {}
  for _,one in pairs(others) do
    if one.number==row.number then
      g:say(label(g,316))
      return false
    end
  end
  while true do
    local slot=choose(g,label(g,84),places(g))
    if not slot then return false end
    local key=tostring(slot)
    if not others[key] or g:ask(label(g,94,others[key].name),true) then
      local after={}
      for k,one in pairs(others) do after[k]=one end
      after[key]={name=row.name,number=row.number,video=row.video}
      s.others=after
      if write(g) then
        g:say(g.text:get(5,320):match("^[^\n]+"))
        return true
      end
      s.others=next(others) and others or nil
      g:say(label(g,268))
      return false
    end
  end
end

-- What the save may have in these places.
function Recorder.valid(others,battle)
  if type(others)~="table" then return false end
  for key,one in pairs(others) do
    if key~="1" and key~="2" and key~="3" or type(one)~="table" or type(one.name)~="string" or #one.name>48
      or type(one.number)~="string" or #one.number~=12 or one.number:find("%D")
      or not Recording.valid(one.video,battle) then return false end
  end
  return true
end

local function show(g,slot,name,subject)
  local video=subject.video or subject
  while true do
    local pick=choose(g,label(g,26,name),{label(g,95),label(g,113),label(g,slot==0 and 27 or 28),label(g,4)})
    if pick==1 then Recorder.play(g,video)
    elseif pick==2 then Recorder.profile(g,subject)
    elseif pick==3 then if delete(g,slot,name) then return end
    else return end
  end
end

function Recorder.open(g)
  local at
  while true do
    local s=store(g)
    local video=s and s.video
    at=choose(g,label(g,0),{label(g,5)..": "..(video and label(g,26,video.name) or label(g,9)),label(g,6),label(g,4)},at)
    if at==1 and video then show(g,0,video.name,video)
    elseif at==2 then
      local slot
      repeat
        slot=choose(g,label(g,6),places(g),slot)
        local one=slot and store(g) and store(g).others and store(g).others[tostring(slot)]
        if one then show(g,slot,one.name,one) end
      until not slot
    elseif at~=1 then return end
  end
end

return Recorder
