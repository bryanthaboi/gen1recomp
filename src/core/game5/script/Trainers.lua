-- Common member 863 has a direct interaction for every trainer, followed
-- by the entry for trainers who have spotted the player on the field.
local DSWorld=require("src.mods.DSWorld")
local Trainers={}
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local opposite={up="down",down="up",left="right",right="left"}

local function defeated(p,id)
  return p.defeatedTrainers and p.defeatedTrainers[id]
end
local function number(a)
  return a.script%1000
end
local function battles(a)
  return a.trainer and a.trainer>0 and a.script and (a.script>3000 and a.script<=3615 or a.script>5000 and a.script<=5615)
end
function Trainers.number(a) return battles(a) and number(a) or nil end
local function pair(actors,a)
  local other=a.script>5000 and a.script-2000 or a.script+2000
  for _,b in ipairs(actors) do
    if b.script==other and b.trainer==a.trainer then return b end
  end
end
local function ready(p)
  local count=0
  for _,mon in ipairs(p.party) do
    if not mon.egg and mon.hp>0 then count=count+1 end
  end
  return count>=2
end
function Trainers.spotted(g)
  local p,field=g.player,g.field
  if not field.actors then return end
  local actors=field:actors(p)
  for _,a in ipairs(actors) do
    if battles(a) and not defeated(p,number(a)) and delta[a.dir] then
      local d=delta[a.dir]
      for i=1,math.min(a.sight or 0,32) do
        local x,y=a.x+d[1]*i,a.y+d[2]*i
        if p.x==x and p.y==y then
          local b=pair(actors,a)
          if b and not ready(p) then return end
          local function sight(n)
            return {id=n.id,script=n.script,dir=n.dir,distance=i,trainer=n.trainer}
          end
          local event=sight(a)
          if b then
            if a.script>5000 then event=sight(b) end
            event.partner=sight(a.script>5000 and a or b)
          end
          return event
        end
        local tile=field:tile(p,x,y)
        if tile~="floor" and tile~="grass" then break end
      end
    end
  end
end

function Trainers.run(s,id)
  local a=assert(s.object,"missing trainer")
  local game,trainer=s.g,number(a)
  if DSWorld.live(game) and not defeated(game.player,trainer) then
    DSWorld.engaged(game,a,game.battle.data:trainer(trainer).class,trainer,
      a.distance and {distance=a.distance,facing=a.dir})
  end
  return s:common(863,a.distance and 617 or number(a))
end

local function opponent(s,id)
  if not s.opponent or s.opponent.id~=id then s.opponent=s.g.battle.data:trainer(id) end
  return s.opponent
end
local function actor(s)
  local slot=s:word()
  if slot==0 then return s.object end
  assert(slot==1 and s.object.partner,"second sighted trainer unavailable")
  return s.object.partner
end

function Trainers.install(C)
  C[0x66]=function(s)
    local dest,id=s:word(),s:value()
    s:write(dest,s.zone.actors[id].movement)
  end
  C[0x73]=function(s)
    local id,movement=s:value(),s:word()
    local dir=({"up","down","left","right"})[movement-13]
    assert(dir,"unsupported actor movement "..movement)
    s.moves[#s.moves+1]={id=id,dir=dir,turn=true}
    C[0x65](s)
  end
  C[0x7f]=function(s)
    local a=actor(s)
    s:write(s:word(),number(a))
  end
  C[0x80]=function(s)
    -- Overlay 21 +0x26598: the mark, a pause, the walk, and then the player
    -- turns. Trainers in hiding (51 to 54) show no mark.
    local a=actor(s)
    local event=s.zone.actors[a.id]
    local movement=event and event.movement or 0
    local lead=(movement<51 or movement>54) and 37 or 0
    if lead>0 then
      s.moves[#s.moves+1]={id=a.id,emote=50,frames=lead}
      s.moves[#s.moves+1]={id=a.id,wait=30}
      lead=lead+30
    end
    s.moves[#s.moves+1]={id=a.id,dir=a.dir,walk=a.distance-1}
    s.moves[#s.moves+1]={id=a.id,wait=8}
    require("src.core.game5.field.Idle").stop(s.g.field,s.g.player,a.id)
    for _,move in ipairs(s.moves) do if move.id==255 then return end end
    s.moves[#s.moves+1]={id=255,wait=lead+8*a.distance}
    s.moves[#s.moves+1]={id=255,dir=opposite[a.dir],turn=true}
  end
  C[0x81]=function(s) C[0x65](s) end
  C[0x82]=function(s)
    local a=actor(s)
    s:write(s:word(),a.id)
  end
  C[0x83]=function(s)
    -- This command reads the encounter layout, distinct from the map's
    -- sight type.
    s:write(s:word(),s.object.partner and 1 or 0)
  end
  C[0x84]=function(s) s:write(s:word(),number(s.object)) end
  C[0x87]=function(s)
    local id,kind=s:value(),s:value()
    s:value() -- speaker actor
    local quote=assert(opponent(s,id).quotes[kind],"missing trainer quote "..kind)
    local text=s.g.text:get(189,quote)
    s.g:say((text:gsub("{be01:0}","\f"):gsub("{be00:0}","\n")))
  end
  C[0x88]=function(s)
    local paired=opponent(s,number(s.object)).format==1
    local base=s.object.script>5000 and 7 or 3
    s:write(s:word(),paired and base or 0)
    s:write(s:word(),paired and base+2 or 2)
    s:write(s:word(),paired and base+3 or 2)
  end
  C[0x8a]=function(s)
    local id=s:value()
    s:write(s:word(),opponent(s,id).format)
  end
  C[0x8b]=function(s)
    s.g:music(require("src.core.game5.battle.Theme").meeting(opponent(s,s:value()).class))
  end
  C[0x92]=function(s)
    local q=opponent(s,s:value()).quotes
    s:write(s:word(),q[13] and 1 or q[15] and 2 or 0)
  end
  C[0x93]=function(s)
    local trainer=s:value()
    local data=require("src.import.gen5.Binary").reader(s.g.cart:member("a/0/9/2",trainer))
    s:write(s:word(),data.u16(18))
  end
  C[0x95]=function(s)
    local id=s:value()
    local p=s.g.player
    p.defeatedTrainers=p.defeatedTrainers or {}
    p.defeatedTrainers[id]=true
  end
  C[0x96]=function(s)
    local id=s:value()
    local wins=s.g.player.defeatedTrainers
    if wins then wins[id]=nil end
  end
  C[0x97]=function(s)
    local id=s:value()
    s:write(s:word(),defeated(s.g.player,id) and 1 or 0)
  end
end
return Trainers
