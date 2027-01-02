-- The curtains and floor switches of the Striaton Gym (overlay 42).
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local Curtains={map="zone:7"}
-- Fire, Water and Grass: the members with each model and its clip.
local switches={[0]={0,1},{3,4},{6,7}}
local drapes={[0]={9,10},{11,12},{13,14}}
-- +0x414 and +0x3a8, in tiles.
Curtains.switches={[0]={12,16},{15,36},{9,26},{12,36},{15,26},{9,36},{12,26},{15,16},{9,16}}
Curtains.drapes={[0]={12,34},{12,24},{12,14}}

function Curtains.load(field)
  if field.curtainModels==nil then
    local ok,models=pcall(function()
      local archive=field.cart:archive("a/1/2/2")
      local function asset(pair)
        local bytes=archive.member(pair[1])
        return {bytes=bytes,set=Nitro.textures(bytes),clip=Joints.new(archive.member(pair[2]))}
      end
      local out={switches={},drapes={}}
      for i=0,2 do out.switches[i],out.drapes[i]=asset(switches[i]),asset(drapes[i]) end
      return out
    end)
    field.curtainModels=ok and models or false
  end
  return field.curtainModels or nil
end

function Curtains.open(g,id)
  local models=Curtains.load(g.field)
  if not models then return end
  local finish=g.time+models.drapes[id].clip.frames/30
  g.field.curtainOpening={index=id,started=g.time}
  repeat require("src.core.game5.Scenes").timed(g,"wipe",finish-g.time) until g.time+1e-8>=finish
  g.field.curtainOpening=nil
end

-- The frame of a curtain. The last one leaves it open.
function Curtains.frame(field,p,id,time)
  local last=Curtains.load(field).drapes[id].clip.frames-1
  local opening=field.curtainOpening
  if opening and opening.index==id then
    return math.max(0,math.min(last,math.floor((time-opening.started)*30)))
  end
  if math.floor((field.curtainMask or 0)/2^id)%2==1 or (p.vars and p.vars[0x4082] or 0)>=id+2 then return last end
  return 0
end

function Curtains.draw(scene,p,time,meshes,animate,draw)
  local models=Curtains.load(scene.field)
  scene.curtainMeshes=scene.curtainMeshes or {}
  local function render(key,asset,frame,at)
    local parts=scene.curtainMeshes[key]
    if not parts then
      parts=meshes(asset.bytes,asset.set,nil,asset.clip)
      scene.curtainMeshes[key]=parts
    end
    animate(parts,frame,asset.clip)
    draw(parts,at[1],0,at[2])
  end
  for id=0,8 do
    render(id,models.switches[id%3],scene.field.gymSwitch==id and 1 or 0,Curtains.switches[id])
  end
  for id=0,2 do
    render(id+9,models.drapes[id],Curtains.frame(scene.field,p,id,time),Curtains.drapes[id])
  end
end

return Curtains
