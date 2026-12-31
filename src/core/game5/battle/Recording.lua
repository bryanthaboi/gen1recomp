-- Battle Videos keep the starting teams, one seed and the player's
-- choices, then fight the battle again. src/battle_record.c stores the
-- client's actions in 0xC00 bytes and drops a record that overflows.
local Species = require("src.core.game5.Species")
local Random=require("src.core.game5.battle.Random")
local Recording={version=1,limit=0xC00}
local Tape={}
Tape.__index=Tape

local function copy(t)
  local out={}
  for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end
  return out
end

local function add(sum,n)
  return (sum*31+n)%4294967291
end

local codes={sand=1,rain=2,sun=3,hail=4}
local function measure(sum,b)
  sum=add(sum,b.turn)
  sum=add(sum,codes[b.weather] or 0)
  local function team(party)
    for _,mon in ipairs(party) do
      sum=add(add(sum,mon.id),mon.hp)
      sum=add(add(sum,mon.status or 0),mon.item or 0)
      for _,move in ipairs(mon.moves) do sum=add(add(sum,move.id),move.pp) end
      local stages=b.stages[mon]
      for i=2,8 do sum=add(sum,8+(stages and tonumber(stages[i]) or 0)) end
    end
  end
  team(b.p.party)
  team(b.foes)
  if b.allyTrainer then team(b.allyTrainer.party) end
  return sum
end

Recording.measure=measure

local function tape(seed)
  return setmetatable({roll=Random.new(seed),seed=seed,sum=7,at=0,log={}},Tape)
end

local function side(trainer)
  if not trainer then return end
  local out={id=trainer.id,party=copy(trainer.party)}
  -- Another player on the Wi-Fi Train.
  if trainer.id==0 then out.name,out.look,out.lines=trainer.name,trainer.look,trainer.lines and copy(trainer.lines) end
  return out
end

-- Copy both sides before the first message can change them.
function Recording.start(p,platform,car,options)
  local self=tape(math.random(1,2147483646))
  self.video={version=Recording.version,seed=self.seed,platform=platform,car=car,
    name=p.name,gender=p.gender,party=copy(p.party),foe=side(options.facilityTrainer),
    second=side(options.facilityPartner),partner=side(options.allyTrainer)}
  return self
end

function Tape:answer(b,answer)
  self.at=self.at+1
  self.sum=add(measure(self.sum,b),answer or 0)
  if not self.playing then
    if self.at>Recording.limit then self.full=true
    else self.log[self.at]=answer or 0 end
  end
end

function Tape:finish(b,result)
  self.sum=measure(self.sum,b)
  self.result=result
  if not self.video or self.full or result~="win" and result~="lose" then return end
  self.video.log,self.video.sum,self.video.result=table.concat(self.log),self.sum,result
  self.done=self.video
end

function Tape:peek(b)
  local answer=tonumber(self.log:sub(self.at+1,self.at+1))
  return answer and answer<=b.count and answer or nil
end

-- Names, classes and the format belong to the cartridge.
function Recording.options(data,video)
  local Subway,Wifi=require("src.core.game5.activities.Subway"),require("src.core.game5.activities.WifiTrain")
  local function trainer(entry)
    if not entry then return end
    local out=entry.id==0 and Wifi.visitor(data,entry) or Subway.trainer(data,entry.id,video.platform)
    out.party=copy(entry.party)
    return out
  end
  local reel=tape(video.seed)
  reel.log,reel.playing=video.log,{choice=40/60,message=80/60}
  return {name=video.name,gender=video.gender,party=copy(video.party)},
    {facilityTrainer=trainer(video.foe),facilityPartner=trainer(video.second),
      allyTrainer=trainer(video.partner),tape=reel}
end

-- Fight the video unseen first, so that one from another version of the
-- rules is refused before anything is shown.
function Recording.check(data,video)
  if not Recording.valid(video) or video.version~=Recording.version then return false end
  local ok,same=pcall(function()
    local b=setmetatable({cart=data.cart,data=data},require("src.core.game5.Battle"))
    local p,options=Recording.options(data,video)
    if not b:begin(p,"trainer",options) then return false end
    for _=1,100000 do
      if b.result then break end
      b:follow()
    end
    local reel=options.tape
    return b.result==video.result and reel.at==#video.log and reel.sum==video.sum
  end)
  return ok and same==true
end

local function whole(n,low,high)
  return type(n)=="number" and n%1==0 and n>=low and n<=high
end

-- Another version's video stays in the save but will not play. So does one
-- with a species whose mod is off.
function Recording.valid(video,battle)
  if type(video)~="table" or not whole(video.version,1,65535) or not whole(video.seed,1,2147483646)
    or not whole(video.platform,67,73) or not whole(video.car,1,65535)
    or not whole(video.sum,0,4294967290) or type(video.name)~="string" or #video.name>28
    or video.gender~="boy" and video.gender~="girl"
    or video.result~="win" and video.result~="lose"
    or type(video.log)~="string" or #video.log>Recording.limit or video.log:find("[^0-6]") then return false end
  local function team(party)
    if type(party)~="table" or #party<1 or #party>4 then return false end
    for i in pairs(party) do if not whole(i,1,#party) then return false end end
    for _,mon in ipairs(party) do
      if type(mon)~="table" or battle and not Species.lost(mon.id) and not battle:valid(mon) then return false end
    end
    return true
  end
  local wifi=video.platform==73
  local multi=video.platform==71 or video.platform==72
  if not team(video.party) or multi~=(video.second~=nil) or multi~=(video.partner~=nil) then return false end
  for _,key in ipairs({"foe","second","partner"}) do
    local entry=video[key]
    if entry~=nil and (type(entry)~="table" or not whole(entry.id,wifi and 0 or 1,wifi and 300 or 314)
      or not team(entry.party)
      or entry.id==0 and not require("src.core.game5.activities.WifiTrain").met(entry)) then return false end
  end
  return video.foe~=nil
end

return Recording
