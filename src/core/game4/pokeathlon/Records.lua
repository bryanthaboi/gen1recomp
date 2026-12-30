-- The four machines upstairs in the Dome (command 712): the records of the
-- courses, the medals, the records of the events and the trophies. This opens
-- one of them and counts the trophies, which each of them shows.
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local Scores=require("src.core.game4.pokeathlon.Scores")
local Records={path="a/1/7/7"}
local screens={[1]="Medals",[2]="EventRecords",[3]="Trophies"}
local friendship={3000,3100,3200,3300,3400,3600,3800,4000,4200,4500}

function Records.open(game,kind,done)
  local Screen=require("src.core.game4.pokeathlon.screens."..(screens[kind] or "CourseRecords"))
  return require("src.core.game4.pokeathlon.Ui").open(game,function(ui) return ui:run(Screen.new(ui)) end,done)
end

-- Gives a screen its thread: it opens out of black, and closes on B, or once
-- it has called self:leave().
function Records.screen(self)
  local ui=self.ui
  ui:dim(-1,0)
  self.thread=coroutine.create(function()
    ui:fade(0,6)
    ui:hold(function() return not self.left end)
    ui:effect(ui.sounds.select)
    ui:fade(-1,6)
  end)
  return self
end
-- RETURN is in the lower right corner of all four.
function Records.onReturn(x,y) return x>=192 and y>=160 end

-- Whether every course has a record, some Pokémon all medals, and every event
-- a result beyond its goal: from then on the screens show the trophies.
function Records.goals(p)
  local f=p.flags or {}
  return f["239"]==true and f["240"]==true and f["241"]==true
end

function Records.medalists(p)
  local n=0
  for _,medals in pairs((p.pokeathlon or {}).medals or {}) do if medals==31 then n=n+1 end end
  return n
end
function Records.trust(cart,p)
  local r,n,have=Data.reader(cart,"pokeathlon.trophies"),0,Records.medalists(p)
  for i=0,9 do if have>=r.u32(i*4) then n=n+1 end end
  return n
end
function Records.collective(p)
  local n=0
  for course=0,4 do
    local record=Save.course(p,course)
    if record then n=n+Scores.medal(record.total) end
  end
  return n
end
-- Whether an event's record is good enough for its trophy, and how many are.
function Records.event(cart,p,event)
  local record=Save.record(p,event)
  local goal=Data.reader(cart,"pokeathlon.medalScores").u16(event*4+2)
  if not record or record==Data.noRecord then return false end
  if Data.lowest(event) then return record<=goal end
  return record>=goal
end
function Records.potential(cart,p)
  local n=0
  for event=0,9 do if Records.event(cart,p,event) then n=n+1 end end
  return n
end
-- The sums for the Friendship Trophies: of the courses, events and medals.
function Records.sums(p)
  local courses,events=0,0
  for course=0,4 do
    local record=Save.course(p,course)
    if record then courses=courses+record.total end
  end
  for event=0,9 do events=events+Save.best(p,event) end
  return courses,events,Save.medalCount(p)
end
function Records.friendship(total)
  local n=0
  for _,goal in ipairs(friendship) do if total>=goal then n=n+1 end end
  return n
end

-- ------- pictures all four use

function Records.cursor(ui) return ui:sprites(Records.path,0,1,2,3) end
function Records.image(ui,tiles,map,pal,opts) return ui:image(Records.path,tiles,map,pal,opts) end
-- Text of bank 314 at a window's place in tiles, moved by dx and dy pixels.
function Records.write(ui,number,args,tx,ty,dx,dy,opts)
  ui:write(ui:text(314,number,args),tx*8+(dx or 0),ty*8+(dy or 0),opts)
end
function Records.back(ui) Records.write(ui,0,nil,28,21,0,4,{font=ui.bold,align="center"}) end

return Records
