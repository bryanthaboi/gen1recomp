-- Rock Climb walls (75 north and south, 76 east and west), after Task_RockClimb
-- in player_avatar_actions.c. The walls are solid, so only the move leads over
-- them, in one go from end to end.
local Climb={}

local script,normal,ledge=10003,0,34
local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local walls={up=75,down=75,left=76,right=76}
local facing={up=0,down=1,left=2,right=3}
-- Movement commands: a jump over one tile, and the run up the wall.
local jump,run=52,16
local crumble=1574

local function kind(world,map,x,z) return (world:tile(map,x,z) or 0)%256 end
local function ahead(world,p)
  local d=offsets[p.dir]
  return kind(world,p.map,math.floor(p.x+d[1]+0.5),math.floor(p.z+d[2]+0.5))==walls[p.dir]
end

function Climb.action(world,p)
  if ahead(world,p) and kind(world,p.map,p.x,p.z)~=ledge then return script end
end

-- RockClimbDebris: a cloud every fifth update, 45 long. It flies up above the
-- player, but on the way down a wall south of them.
local gap,length=5,45
local function debris(game)
  local self={age=0,pieces={}}
  local last
  local function height() return game.world:height(game.player.map,game.player.x,game.player.z,game.player.y) end
  function self:update()
    local p=game.player
    if (self.age-1)%gap==0 then
      local now={x=p.x,y=height(),z=p.z}
      local down=last and now.x==last.x and now.y<last.y and now.z>last.z
      last=now
      self.pieces[#self.pieces+1]={x=p.x*16+8,y=now.y+(down and 0 or 32),
        z=p.z*16+8+(down and 32 or 16),born=self.age-1}
      game:effect(crumble)
    end
    while self.pieces[1] and self.age-self.pieces[1].born>=length do table.remove(self.pieces,1) end
  end
  function self:draw()
    self.cloud=self.cloud or require("src.core.game4.field.Effect").new(game.cart,"a/1/3/4",8,{4,5,6,7})
    for _,piece in ipairs(self.pieces) do
      self.cloud:draw(game.scene,piece.x,piece.y,piece.z,self.age-piece.born)
    end
  end
  return self
end

-- slot counts from one. Returns a task for the script.
function Climb.go(game,slot)
  local Show=require("src.core.game4.field.Show")
  local p,world=game.player,game.world
  local mon=p.party[slot]
  return Show.start(game,function(show)
    local partner=Show.partner(game,slot)
    if partner then
      show:hop(partner,mon,normal)
      show:cry(mon)
      show:waitCry()
      show:leap()
    else
      require("src.core.game4.field.CutIn").banner(show,mon)
      show:recall()
    end
    -- It comes back into view with the first step after the climb.
    local d=offsets[p.dir]
    local x,z=p.x+d[1],p.z+d[2]
    -- The rock under the player waits on the first tile, and at the end stays
    -- on the last one.
    local rock={archive="a/1/0/3",model=87,clips={},dir=p.dir,tick=0,
      x=x*16+8,y=world:height(p.map,x,z,p.y),z=z*16+8}
    world.effect,show.pictures=rock,{debris(game)}
    game:effect(crumble)
    show:wait(1)
    local function climb()
      p.y=world:height(p.map,p.x,p.z,p.y)
    end
    local function ride()
      climb()
      rock.x,rock.y,rock.z=p.x*16+8,p.y,p.z*16+8
    end
    local leap={{jump+facing[p.dir],1}}
    show:play({p},leap,climb)
    ride()
    show:wait(1)
    repeat show:play({p},{{run+facing[p.dir],1}},ride) until not ahead(world,p)
    show.pictures={}
    show:play({p},leap,climb)
    world.effect=nil
    require("src.core.game4.field.Sound").ambient(game)
  end)
end

-- The command of the script, for ops/FieldMoves.lua.
Climb.command={"RockClimb","h",run=function(s,slot)
  slot=s:get(slot)+1
  if s.p.party[slot] then coroutine.yield("task",Climb.go(s.game,slot)) end
end}

return Climb
