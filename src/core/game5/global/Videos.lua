-- Battle Videos at the counter of the Global Terminal. Labels come from system
-- bank 5, as those of the Vs. Recorder.
local Link=require("src.core.game5.global.Link")
local Pad=require("src.core.game5.global.Pad")
local Recorder=require("src.core.game5.Recorder")
local Remote=require("src.online.global.Videos")
local Wait=require("src.core.game5.global.Wait")
local Videos={}
local label,choose=Recorder.label,Recorder.choose
local function sentence(g,id) return g:say(label(g,id)) end
local troubles={gone=276,corrupted=264,same=119,offline=268}

local function trouble(g,why) sentence(g,troubles[why] or 268) end

local function ask(g,remote,title,line,work)
  return Wait.run(g,label(g,title),label(g,line),function() return work(remote) end)
end

local function details(g,remote,row)
  while true do
    local pick=choose(g,label(g,26,row.name),{label(g,85),label(g,113),label(g,84),label(g,4)})
    if pick==2 then Recorder.profile(g,row)
    elseif pick==1 or pick==3 then
      if not row.video then
        local got,why=ask(g,remote,0,109,function(r) return r:get(row.number) end)
        if got then row.video=got.video else trouble(g,why) end
      end
      if row.video and pick==1 then Recorder.play(g,row.video)
      elseif row.video and Recorder.save(g,row) then return end
    else return end
  end
end

local function browse(g,remote,title,none,query)
  local rows,why=ask(g,remote,title,331,function(r) return r:list(query) end)
  if not rows then return trouble(g,why) end
  if #rows==0 then return sentence(g,none) end
  local at=1
  while true do
    local names={}
    for i,row in ipairs(rows) do names[i]=i..". "..row.name.."   "..Recorder.line(g,row) end
    at=choose(g,label(g,title),names,at)
    if not at then return end
    details(g,remote,rows[at])
  end
end

-- The seven of the Subway, a line and its Super line together.
local facilities={{184,{67,68,73}},{185,{69,70}},{186,{71,72}}}

local function facility(g)
  local rows={}
  for i,one in ipairs(facilities) do rows[i]=label(g,one[1]) end
  return facilities[choose(g,label(g,36),rows)]
end

-- One the player has seen, by its first letter.
local function species(g,title)
  title=label(g,title or 37)
  local groups,rows={},{}
  for i=1,9 do groups[i],rows[i]={},label(g,57+i) end
  for id=1,649 do
    local key=tostring(id)
    if g.player.seen[key] or g.player.caught[key] then
      local name=g.text:get(70,id)
      local group=groups[math.floor((name:byte()-65)/3)+1]
      if group then group[#group+1]={id=id,name=name} end
    end
  end
  local at
  while true do
    at=choose(g,title,rows,at)
    if not at then return end
    local group,names=groups[at],{}
    table.sort(group,function(a,b) return a.name<b.name end)
    for i,one in ipairs(group) do names[i]=one.name end
    if #names>0 then
      local pick=choose(g,title,names)
      if pick then return group[pick].id end
    end
  end
end

Videos.species=species

local function search(g,remote)
  local where,which,at
  while true do
    at=choose(g,label(g,34),{
      label(g,36)..": "..(where and label(g,where[1]) or label(g,117)),
      label(g,37)..": "..(which and g.text:get(70,which) or label(g,117)),
      label(g,103),label(g,4)},at)
    if at==1 then where=facility(g)
    elseif at==2 then which=species(g)
    elseif at==3 then
      if where or which then browse(g,remote,34,276,{types=where and where[2],species=which}) else sentence(g,108) end
    else return end
  end
end

local function send(g,remote)
  local s=g.player.services and g.player.services.activities
  if not s or not s.video then return sentence(g,121) end
  if not g:ask(label(g,340)) then return end
  local number,why=ask(g,remote,96,111,function(r) return r:send(s.video) end)
  if number then g:say(Recorder.numbered(g,334,number)) else trouble(g,why) end
end

local function numbered(g,remote)
  local digits=Pad.open(g,label(g,35),label(g,4),label(g,103))
  if not digits then return end
  local row,why=ask(g,remote,35,109,function(r) return r:get(digits) end)
  if row then details(g,remote,row) else trouble(g,why) end
end

function Videos.open(g)
  local terminal=Link.terminal(g)
  local features=Wait.run(g,label(g,0),label(g,331),function() return terminal:features() end)
  if not features then return trouble(g,"offline") end
  if not features.videos then return false end
  local remote=Remote.new(terminal,5,g)
  local at
  while true do
    at=choose(g,label(g,0),{label(g,33),label(g,31),label(g,34),label(g,35),label(g,96),label(g,4)},at)
    if at==1 then browse(g,remote,33,276,{})
    elseif at==2 then browse(g,remote,31,339,{top=true})
    elseif at==3 then search(g,remote)
    elseif at==4 then numbered(g,remote)
    elseif at==5 then send(g,remote)
    else return end
  end
end

return Videos
