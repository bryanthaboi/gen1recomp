local Cannons=require("src.core.game5.field.Cannons")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Materials=require("src.core.game4.title.Materials")
local Joints=require("src.core.game4.title.Joints")
local CannonView={missing="Missing or damaged cannon data. Please re-import Black."}
local floor=math.floor

local function decode(field)
  local archive=field.cart:archive("a/1/2/1")
  assert(archive.count==23)
  local bytes=archive.member(0)
  local set=Nitro.textures(bytes)
  local model=Model.new(bytes,set)
  local parts=model:skin()
  assert(model.count==11 and #parts>0)
  for _,part in ipairs(parts) do
    Nitro.pixels(set,set.textures[part.texture],set.palettes[part.palette])
  end
  local out={bytes=bytes,set=set}
  for i=1,7,2 do
    local motion=Joints.new(archive.member(i))
    local color=Materials.colorAnimation(archive.member(i+1))
    assert(motion.count==model.count and motion.frames==(i<5 and 114 or 144))
    assert(color.frames==motion.frames and color.tracks.lambert4 and color.tracks.lambert5)
    out[i],out[i+1]=motion,color
  end
  out.curves=assert(require("src.core.game5.field.CannonFlight").load(field))
  for _,shot in ipairs(Cannons.launches) do
    local curve=assert(out.curves[shot.id])
    assert(out[curve.bca] and out[curve.bma])
  end
  return out
end

function CannonView.load(field)
  if field.cannonModels then return field.cannonModels end
  local ok,resources=pcall(decode,field)
  if not ok then return nil,CannonView.missing end
  field.cannonModels=resources
  return resources
end

function CannonView.available(field)
  local resources,err=CannonView.load(field)
  if resources then return true end
  return nil,err
end

-- Each horizontal surface in the hangar has its own grid record. The
-- four short stairways have two intermediate tread heights sampled
-- from the map mesh. Heights here are in field units (16 per tile).
local decks={[0]=0,[35]=32,[102]=64,[101]=96,[260]=160}
local function tile(field,p,x,y)
  local index=field:cell(p,floor(x/32),floor(y/32))
  local b=index and field:block(index)
  if not b or not b.grid then return end
  local at=b.grid+(x%32+y%32*32)*8
  local kind,record=b.r.u16(at),b.r.u16(at+2)
  if kind==0 then return decks[record] end
  if kind==8 and record==0 then return y==10 and 87 or 73 end
  if kind==24 and record==115 then return x==5 and 55 or 41 end
  if kind==4 and record==75 then return x==24 and 41 or 55 end
  if kind==4 and record==96 then return x==17 and 10 or 23 end
end

function CannonView.height(field,p,x,y)
  local tx,ty=floor(x+0.5),floor(y+0.5)
  local h=tile(field,p,tx,ty) or 0
  if x==tx and y==ty then return h end
  local dx,dy=x-tx,y-ty
  local nx,ny=tx+(dx<0 and -1 or 1),ty+(dy<0 and -1 or 1)
  return h+((tile(field,p,nx,ty) or h)-h)*math.abs(dx)
    +((tile(field,p,tx,ny) or h)-h)*math.abs(dy)
end

function CannonView.pickFloor(g,at)
  local field,p=g.field,g.player
  local focus=CannonView.height(field,p,p.x,p.y)
  for _,h in ipairs({160,96,87,73,64,55,41,32,23,10,0}) do
    local x,y=at(h-focus)
    local tx,ty=floor(x+0.5),floor(y+0.5)
    if tile(field,p,tx,ty)==h and field:tile(p,tx,ty)~="wall" then return x,y end
  end
  return at(0)
end

function CannonView.pick(g,x,y,project)
  local best,distance
  for i=0,9 do
    local cannon=Cannons.list[i]
    local sx,sy,k=project(g,cannon.x,cannon.y,0)
    if sx then
      local dx,dy=(x-sx)/k,(y-sy)/k
      local d=dx*dx+(dy+13)^2
      if math.abs(dx)<=24 and dy>=-39 and dy<=12 and (not distance or d<distance) then
        best,distance=cannon,d
      end
    end
  end
  if best then
    local preferred,nearest
    for _,shot in ipairs(Cannons.launches) do
      if shot.cannon==best.id then
        local sx,sy=project(g,shot.stepX,shot.stepY,0)
        if sx then
          local d=(x-sx)^2+(y-sy)^2
          if not nearest or d<nearest then preferred,nearest=shot.dir,d end
        end
      end
    end
    return best,preferred
  end
end

-- The rider and barrel sample the same event clock. Entry positions
-- remain authoritative for collision until the controller commits the snap.
function CannonView.frame(field,p,x,y,time)
  local state=field.cannonFlight
  if state then return require("src.core.game5.field.CannonFlight").frame(field,state,time) end
  return x,y,CannonView.height(field,p,x,y),0
end

function CannonView.draw(scene,p,time,meshes,animate,draw)
  local field=scene.field
  local resources=CannonView.load(field)
  if not resources then return end
  local state=field.cannonFlight
  scene.cannonMeshes=scene.cannonMeshes or {}
  local function parts(key,joint,color,frame)
    local mesh=scene.cannonMeshes[key]
    if not mesh then
      mesh=meshes(resources.bytes,resources.set,nil,resources[joint],resources[color])
      scene.cannonMeshes[key]=mesh
    end
    animate(mesh,frame,resources[joint])
    return mesh
  end
  local idle=parts(0,1,2,0)
  for i=0,9 do
    local center=Cannons.list[i]
    local body=idle
    if state and state.cannon==i then
      local curve=resources.curves[state.id]
      local frame=select(5,CannonView.frame(field,p,p.x,p.y,time))
      body=parts(curve.bca,curve.bca,curve.bma,frame)
    end
    draw(body,center.x,center.h*16,center.y,resources.curves.turns[i]*math.pi/2)
  end
end

return CannonView
