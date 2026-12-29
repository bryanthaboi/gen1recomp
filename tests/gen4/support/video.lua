-- Battles as the Frontier holds them, played by chance from a seed, for tests
-- of Battle Videos. seed%4 is 0 for a single battle, 1 for a double one, 2
-- for one beside a partner and 3 for a single one that starts in the rain,
-- with Trick Room and somebody poisoned.
local Fight=require("src.core.game4.frontier.Fight")
local Roster=require("src.core.game4.battle.Roster")
local Trainers=require("src.core.game4.frontier.Trainers")
local Video={}

local function strange(b)
  b.trainer.party[1].status="poison"
  b.trainer.party[2].level=53
  b.ally.hp=b.ally.hp-5
  b.ally.stages.speed=1
  b.field.trickRoom=math.huge
  b.weather="rain"
end

function Video.how(cart,seed,opts)
  math.randomseed(seed)
  require("src.core.game4.Rng").seed(seed)
  local function roll() return math.random(0,65535) end
  local kind=seed%4
  local count=kind==1 and 4 or 3
  local party={}
  for i,mon in ipairs((Trainers.team(cart,math.random(0,299),count,roll))) do party[i]=Trainers.record50(cart,mon) end
  if opts and opts.party then opts.party(party) end
  local function foe(id,many)
    local trainer=Trainers.opponent(cart,id,(Trainers.team(cart,id,many,roll)),50)
    trainer.flags=7
    return trainer
  end
  local how={party=party,trainer=foe(math.random(0,299),count),double=kind==1,backdrop=18}
  if kind==2 then how.second,how.partner=foe(math.random(0,299),2),foe(300,2) end
  if kind==3 then how.prepare=strange end
  return how
end

-- The battle, and what the room has in its record.
function Video.start(cart,seed,opts)
  local app={cart=cart,game={},p={name="Ethan",trainerId=77,sprite=0,settings={1,1,0}},record={},launch=function() end}
  return Fight.launch(app,Video.how(cart,seed,opts),function() end),app
end

-- One step, with a choice where one is asked for.
function Video.step(b)
  if b.phase~="choose" then return b:update(4) end
  if b.panel then
    local free={}
    for i,record in ipairs(b.player.party) do
      if Roster.eligible(record) and not b:isActiveSlot(i) then free[#free+1]=i end
    end
    return b:switch(free[math.random(#free)],b.panel.forced)
  elseif b.menu=="options" then
    b.cursor=math.random(2)
    return b:_select()
  elseif b.menu=="field" then return b:_select() end
  local what=math.random(100)
  if what<=12 then b:switch(math.random(#b.player.party),false)
  elseif what<=13 then b:_act()
  elseif what<=20 and b.double and b.commandSlot==2 and b.allies[1].hp>0 then b:_choose(1)
  else
    local count=b.menu=="moves" and #b.moves or b.menu=="target" and #b:livingFoes() or 1
    b.cursor=math.random(count)
    b:_select()
    b.emptyPP,b.blockedNotice=nil,nil
  end
end

function Video.fight(cart,seed,opts)
  local b,app=Video.start(cart,seed,opts)
  for _=1,60000 do
    if b.phase=="done" then break end
    Video.step(b)
  end
  local video=assert(app.record.video,"the battle has no end")
  video.type,video.streak=15+(seed%4==3 and 0 or seed%4),seed
  return video,b
end

return Video
