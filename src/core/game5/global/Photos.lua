-- Musical Photos at the counter of the Global Terminal. Labels come from system
-- bank 5.
local Link=require("src.core.game5.global.Link")
local Musical=require("src.core.game5.activities.Musical")
local Recorder=require("src.core.game5.Recorder")
local Remote=require("src.online.global.Photos")
local Videos=require("src.core.game5.global.Videos")
local Wait=require("src.core.game5.global.Wait")
local Photos={}
local label,choose=Recorder.label,Recorder.choose
local function sentence(g,id) return g:say(label(g,id)) end
local troubles={corrupted=233,same=330}

local function trouble(g,why) sentence(g,troubles[why] or 268) end

local function browse(g,remote,query)
  local rows,why=Wait.run(g,label(g,42),label(g,326),function() return remote:list(query) end)
  if not rows then return trouble(g,why) end
  if #rows==0 then return sentence(g,333) end
  local at
  while true do
    local names={}
    for i,row in ipairs(rows) do names[i]=i..". "..row.name.."   "..Musical.title(g,row.photo.show) end
    at=choose(g,label(g,42),names,at)
    if not at then return end
    require("src.core.game5.activities.MusicalPhoto").open(g,rows[at].photo)
  end
end

local function view(g,remote)
  local at
  while true do
    at=choose(g,label(g,42),{label(g,33),label(g,37),label(g,4)},at)
    if at==1 then browse(g,remote,{})
    elseif at==2 then
      local which=Videos.species(g,44)
      if which then browse(g,remote,{species=which}) end
    else return end
  end
end

local function send(g,remote)
  local s=g.player.services and g.player.services.activities
  if not s or not s.photo then return sentence(g,329) end
  require("src.core.game5.activities.MusicalPhoto").open(g,s.photo)
  if choose(g,label(g,41),{label(g,43),label(g,4)})~=1 then return end
  local ok,why=Wait.run(g,label(g,41),label(g,325),function() return remote:send(s.photo) end)
  if not ok then return trouble(g,why) end
end

-- False if the server has none of this.
function Photos.open(g)
  local terminal=Link.terminal(g)
  local features=Wait.run(g,label(g,42),label(g,326),function() return terminal:features() end)
  if not features then return trouble(g,"offline") end
  if not features.musicals then return false end
  local remote=Remote.new(terminal,5,g,"musicals")
  local at
  while true do
    at=choose(g,label(g,42),{label(g,42),label(g,41),label(g,4)},at)
    if at==1 then view(g,remote) elseif at==2 then send(g,remote) else return end
  end
end

return Photos
