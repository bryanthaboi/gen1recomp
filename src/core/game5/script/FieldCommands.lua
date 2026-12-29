local Scenes=require("src.core.game5.Scenes")
local dirs={up=0,down=1,left=2,right=3}
local facing={[0]="up","down","left","right"}

-- Actor positions are local to this player. Keep them out of the cached
-- event records, including after a blocked script or a profile switch.
local function commit(s,placed)
  local p=s.g.player
  local pose=s.g.field:pose(p)
  if not pose then return end
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  local maps=p.services.objects
  maps[p.map]=maps[p.map] or {}
  local zone=maps[p.map]
  for _,a in ipairs(pose.list) do
    if a.id and s.zone.actors[a.id] and (a.index>1 or a.id==placed) and not a.hidden then
      local record=zone[a.id] or {}
      record.x,record.y,record.dir=a.x,a.y,a.dir
      zone[a.id]=record
    end
  end
end

local function animate(s)
  if #s.moves==0 and not s.camera and not s.reverse then return end
  Scenes.field(s.g,{script=s.r,commands=s.moves,pan=s.camera,reverse=s.reverse})
  commit(s)
  s.moves,s.camera,s.reverse={},nil,nil
end

return function(C)
  C[0x65]=animate
  C[0x69]=function(s)
    local x,y,dir,id,model,height=s:value(),s:value(),s:word(),s:value(),s:value(),s:word()
    local texture=s.g.field.models[model]
    assert(texture and height==0 and facing[dir],"unsupported temporary actor")
    Scenes.field(s.g,{script=s.r,commands={},spawn={id=id,x=x,y=y,dir=facing[dir],
      texture=texture,lift=0,kind="actor"}})
  end
  C[0x6d]=function(s)
    local id,x,height,y,dir=s:value(),s:value(),s:value(),s:value(),s:word()
    assert(facing[dir] and height==0,"unsupported actor placement")
    Scenes.field(s.g,{script=s.r,commands={{id=id,x=x,y=y,dir=facing[dir]}}})
    commit(s,id)
  end
  C[0x6e]=function(s) s:write(s:word(),dirs[s.g.player.dir]) end
  C[0x127]=function(s)
    local dest,kind,x,y=s:word(),s:word(),s:value(),s:value()
    assert(kind==1,"unsupported door kind")
    s.door={x=x,y=y}
    s:write(dest,1)
  end
  C[0x129]=function(s)
    assert(s:value()==1 and s.door and s:word()==0,"unsupported door motion")
    s.g.audio:effect(1669)
    Scenes.field(s.g,{script=s.r,commands={},door=s.door})
  end
  C[0x12a]=function(s)
    assert(s:value()==1 and s.door,"unknown door")
    s.door=nil
  end
  C[0x13f]=function(s) s.cameraSaved=true end
  C[0x141]=function(s) s.cameraAttached=false end
  C[0x143]=function(s)
    s.camera=s.at
    s.r.bounds(s.pc,22)
    s.pc=s.pc+22
  end
  C[0x144]=function(s) s.reverse=s:word() end
  C[0x145]=animate
  C[0x142]=function(s) s.cameraAttached=true end
  C[0xda]=function(s)
    local option,value,scope=s:word(),s:word(),s:word()
    local p=s.g.player
    p.fieldSettings=p.fieldSettings or {}
    p.fieldSettings[option]={value=value,scope=scope}
  end
  C[0xe1]=function(s) s:write(s:word(),s.g.player.gender=="girl" and 1 or 0) end
  C[0xe3]=function(s) s.g.player.runningShoes=true end
  C[0x140]=function(s)
    local pose=s.g.field:pose(s.g.player)
    if pose then pose.pan=nil end
    s.cameraSaved=nil
  end
  C[0x1ee]=function(s)
    local kind,dest=s:word(),s:word()
    local p=s.g.player
    local id
    for _,obj in ipairs(s.zone.list) do
      if obj.script==10397 then id=obj.id break end
    end
    if kind==0 then s:write(dest,p.pendingGifts and #p.pendingGifts or 0)
    elseif kind==5 then s:write(dest,assert(id,"missing delivery actor"))
    elseif kind==6 then s:write(dest,id and not p.flags[0x291] and 1 or 0)
    else error("unsupported delivery command "..kind) end
  end
  C[0x248]=function(s)
    local song,ticks=s:value(),s:word()
    s.g:music(song)
    s.g.audio:fadeMusic(1,ticks,true)
  end
  C[0x25f]=function(s)
    if s.target then s.g.field:clearAnimation() end
  end
end
