-- The Vs. Recorder's own Battle Video. Labels come from system bank 5.
-- Its online lists need a network service and are left out.
local Recording=require("src.core.game5.battle.Recording")
local Recorder={}
local trains={[67]=126,[68]=131,[69]=127,[70]=132,[71]=128,[72]=133}

local function label(g,id,name)
  return (g.text:get(5,id):gsub("{0100:0}",function() return name end):gsub("{.-}",""):gsub("\n"," "))
end

local function choose(g,title,rows)
  return require("src.core.game5.menu.Services").choose(g,title,rows)
end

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

local function profile(g,video)
  local rows={label(g,trains[video.platform]).."   "..video.car}
  for _,team in ipairs({video.party,video.partner and video.partner.party or {}}) do
    for _,mon in ipairs(team) do rows[#rows+1]=g.battle:label(mon) end
  end
  choose(g,label(g,14,video.name),rows)
end

local function delete(g,video)
  if not g:ask(label(g,321,video.name),true) then return end
  local s=store(g)
  s.video=nil
  if require("src.core.game5.Lifecycle").write(g) then g:say(g.text:get(5,324):match("^[^\n]+"))
  else
    s.video=video
    g:say(label(g,315))
  end
end

function Recorder.open(g)
  while true do
    local s=store(g)
    local video=s and s.video
    if not video then
      choose(g,label(g,0),{label(g,9)})
      return
    end
    local pick=choose(g,label(g,26,video.name),{label(g,95),label(g,113),label(g,27),label(g,4)})
    if pick==1 then Recorder.play(g,video)
    elseif pick==2 then profile(g,video)
    elseif pick==3 then delete(g,video)
    else return end
  end
end

return Recorder
