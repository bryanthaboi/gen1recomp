-- The train between Gear Station and Anville Town, member 882 entries 11
-- to 13 and member 836, and the wall maps on the platforms.
local Scenes=require("src.core.game5.Scenes")
local Clock=require("src.core.game5.Clock")
local Train=require("src.core.game5.field.SubwayTrain")
local Trains={}
local art="a/2/0/6"
local platform,town=74,418

-- Overlay 21 +0x51ae8. Visit 0 has no train.
local models={[0]=117,117,118,133,248,249,250,251,252,253,254}
-- +0x51ade and the month and day pairs of +0x51ad4.
local daily={[0]=9,1,3,5,4,2,6,8,0,7}
local special={[10*256+1]=true,[10*256+14]=true,[12*256+30]=true,[2*256+1]=true,[6*256+12]=true}

function Trains.visitor(date)
  return special[date.month*256+date.day] and 10 or daily[date.day%10]
end

-- Member 836 entries 4 and 5 swap or hide the train on the turntable.
function Trains.parked(p,model)
  if p.map~="zone:"..town or model~=117 then return model end
  local visit=p.vars and p.vars[0x4112] or 0
  return visit>0 and (models[visit] or models[0]) or nil
end

-- 0xc4 on either side of the ride.
function Trains.transfer(s,id,x,height,y,dir)
  local out=s.zone.id==platform and id==town and x==22 and y==54 and dir==2
  local back=s.zone.id==town and id==platform and x==16 and y==14 and dir==1
  if not ((out or back) and height==0) then return false end
  local g=s.g
  -- The station and the town are set up again on the next visit.
  local actors=g.player.services and g.player.services.objects
  if actors then actors[g.player.map]=nil end
  Train.park(g)
  local map=g.field:mapName(id)
  s.target=assert(g.field:zone(map),"missing station")
  g:place({map=map,x=x,y=y,dir=out and "left" or "down"})
  if back then Train.arrive(g) end
  return true
end

function Trains.install(C)
  C[0xd3]=function(s) s:write(s:word(),s.zone.id) end
  C[0x234]=function(s)
    local visit=s:value()
    s:write(s:word(),models[visit] or models[0])
  end
  C[0x235]=function(s) s:write(s:word(),Trains.visitor(Clock.date(s.g.player))) end
  C[0x126]=function(s)
    local kind,x,y,model=s:value(),s:value(),s:value(),s:value()
    assert(s.zone.id==town and kind==8 and x==24 and y==25
      and model==Trains.parked(s.g.player,117),"unsupported prop swap")
  end
  local dock=C[0x12d]
  C[0x12d]=function(s)
    if s.zone.id~=town then return dock(s) end
    local kind,x,y,shown=s:word(),s:value(),s:value(),s:word()
    assert(kind==8 and x==24 and y==25 and shown==0 and not Trains.parked(s.g.player,117),"unsupported prop")
  end
  -- Overlay 21 +0x296c8 holds the field's light at one time of day.
  C[0x33]=function(s)
    local held=s:word()
    assert(held==0 or held==1,"unsupported light")
  end
  C[0x15a]=function(s)
    local kind,a,b=s:word(),s:value(),s:value()
    s:word()
    if s.zone.id==platform and kind==0x22 then return end
    -- +0x42dfc and +0x42e36 set and clear an actor's fixed height.
    if s.zone.id==platform and (kind==0x17 or kind==0x18) and a==255 then return end
    if s.zone.id==platform and kind==0xd and a==255 and b==1 then return end
    if s.zone.id==platform and kind==0x13 and a==3 then return Train.depart(s.g) end
    error(("unsupported facility command 0x%X"):format(kind))
  end
  local queue=C[0x64]
  C[0x64]=function(s)
    queue(s)
    local move=s.moves[#s.moves]
    if s.zone.id==platform and move.id==255 and Train.waiting(s.g) then
      -- Actor command 70 shows the passenger again at the door.
      local p=s.g.player
      table.insert(s.moves,#s.moves,{id=255,x=p.x,y=p.y,dir=p.dir,hidden=true})
      Train.park(s.g)
    end
  end
  local wait=C[0xb4]
  C[0xb4]=function(s)
    local leaving=s.zone.id==town and s.fade=="cover"
    wait(s)
    if leaving then s.g.blackHold=true end
  end
  C[0x151]=function(s)
    local kind,arg=s:word(),s:value()
    if kind~=2 then return require("src.core.game5.script.Diploma").show(s.g,kind,arg) end
    assert(arg==0,"unsupported picture")
    local g=s.g
    assert(g.cart:archive(art).count==4,"Missing or damaged subway map. Please re-import Black.")
    g.mode,g.railMapAt="railMap",g.time
    coroutine.yield()
    g.railMapEnd=g.time
    Scenes.timed(g,"railMap",16/60)
    g.railMapAt,g.railMapEnd=nil,nil
  end
end

-- Overlay 224 +0x208 waits for A, B or a touch after its 16-tick fade.
function Trains.ready(g)
  return not g.railMapEnd and g.time-g.railMapAt>=16/60
end

function Trains.draw(g)
  local Art=require("src.core.game4.UiArt")
  g.railMap=g.railMap or {Art.screen(g.cart,art,1,2,0),Art.screen(g.cart,art,1,3,0)}
  love.graphics.setColor(1,1,1,1)
  for _,image in ipairs(g.railMap) do love.graphics.draw(image) end
  local t=(g.railMapEnd and 16/60-(g.time-g.railMapEnd) or g.time-g.railMapAt)*60
  love.graphics.setColor(0,0,0,1-math.max(0,math.min(16,math.floor(t)))/16)
  love.graphics.rectangle("fill",0,0,256,192)
  love.graphics.setColor(1,1,1,1)
end

return Trains
