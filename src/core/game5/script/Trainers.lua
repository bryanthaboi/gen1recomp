-- Common member 863 has a direct interaction for every trainer, followed
-- by the entry for trainers who have spotted the player on the field.
local Trainers={}
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local opposite={up="down",down="up",left="right",right="left"}

local function defeated(p,id)
  return p.defeatedTrainers and p.defeatedTrainers[id]
end
function Trainers.spotted(g)
  local p,field=g.player,g.field
  if not field.actors then return end
  for _,a in ipairs(field:actors(p)) do
    if a.trainer and a.trainer>0 and a.script>3000 and a.script<=3615 and
        not defeated(p,a.script-3000) and delta[a.dir] then
      local d=delta[a.dir]
      for i=1,math.min(a.sight or 0,32) do
        local x,y=a.x+d[1]*i,a.y+d[2]*i
        if p.x==x and p.y==y then
          return {id=a.id,script=a.script,dir=a.dir,distance=i,trainer=a.trainer}
        end
        local tile=field:tile(p,x,y)
        if tile~="floor" and tile~="grass" then break end
      end
    end
  end
end

function Trainers.run(s,id)
  local a=assert(s.object,"missing trainer")
  return s:common(863,a.distance and 617 or id-3000)
end

local function opponent(s,id)
  if not s.opponent or s.opponent.id~=id then s.opponent=s.g.battle.data:trainer(id) end
  return s.opponent
end
local function actor(s)
  assert(s:word()==0,"second sighted trainer unavailable")
  return s.object
end

function Trainers.install(C)
  C[0x66]=function(s)
    local dest,id=s:word(),s:value()
    s:write(dest,s.zone.actors[id].movement)
  end
  C[0x7f]=function(s)
    local a=actor(s)
    s:write(s:word(),a.script-3000)
  end
  C[0x80]=function(s)
    local a=actor(s)
    s.g.player.dir=opposite[a.dir]
    s.moves[#s.moves+1]={id=a.id,dir=a.dir,walk=a.distance-1}
  end
  C[0x81]=function(s) C[0x65](s) end
  C[0x82]=function(s)
    local a=actor(s)
    s:write(s:word(),a.id)
  end
  C[0x83]=function(s)
    assert(s.object.trainer==1,"unsupported linked trainers")
    s:write(s:word(),0)
  end
  C[0x84]=function(s) s:write(s:word(),s.object.script-3000) end
  C[0x87]=function(s)
    local id,kind,who=s:value(),s:value(),s:value()
    local quote=assert(opponent(s,id).quotes[kind],"missing trainer quote "..kind)
    local text=s.g.text:get(189,quote)
    s.g:say((text:gsub("{be01:0}","\f"):gsub("{be00:0}","\n")))
  end
  C[0x88]=function(s)
    s:write(s:word(),0)
    s:write(s:word(),2)
    s:write(s:word(),opponent(s,s.object.script-3000).format==1 and 5 or 2)
  end
  C[0x8a]=function(s)
    local id=s:value()
    s:write(s:word(),opponent(s,id).format)
  end
  C[0x8b]=function(s)
    opponent(s,s:value())
    s.g:music(1133)
  end
  C[0x92]=function(s)
    local q=opponent(s,s:value()).quotes
    s:write(s:word(),q[13] and 1 or q[15] and 2 or 0)
  end
  C[0x95]=function(s)
    local id=s:value()
    local p=s.g.player
    p.defeatedTrainers=p.defeatedTrainers or {}
    p.defeatedTrainers[id]=true
  end
  C[0x97]=function(s)
    local id=s:value()
    s:write(s:word(),defeated(s.g.player,id) and 1 or 0)
  end
end
return Trainers
