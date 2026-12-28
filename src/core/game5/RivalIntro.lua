-- FLD3D_CI name cut-ins 0 and 1 (ov073/074). Sequence 13 animates
-- two models together, switching the VS sprite to a vertex-coloured
-- mesh for its close-up. The trainer faces and names are dynamic.
local UiArt=require("src.core.game4.UiArt")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Particles=require("src.core.game4.battle.Particles")
local Binary=require("src.import.gen5.Binary")
local floor=math.floor
local Intro={duration=388/60}
local archive="a/1/1/5"

local function track(cart,id,anim)
  local function read(n) return UiArt.member(cart,archive,n) end
  local t={model=Model.new(read(id)),joints=Joints.new(read(anim)),
    colors=Materials.colorAnimation(read(anim+1)),meshes={},images={}}
  if id==71 then
    -- Single VIS0 animation. One bit per node per frame, LSB first.
    local r=Binary.reader(read(anim+2))
    local block=r.u32(16)
    assert(r.sub(0,4)=="BVA0" and r.sub(block,4)=="VIS0")
    local dict=block+8
    local entry=dict+r.u16(dict+6)
    local animAt=dict-8+r.u32(entry+4)
    assert(r.u16(animAt+4)==t.joints.frames and r.u16(animAt+6)==t.model.count)
    t.visibility=r.sub(animAt+12,math.ceil(t.joints.frames*t.model.count/8))
  else
    t.uv=Materials.textureAnimation(read(anim+2))
  end
  return t
end

local function prepare(g,s)
  local id=s.kind=="cheren" and 1 or 2
  local hero=g.player.gender=="girl" and 1 or 0
  local t=track(g.cart,71,73)
  s.faces,s.lines=t,track(g.cart,72,76)
  t.names={name_down=g.player.name,name_up=g.text:get(176,id)}
  t.images.trwb_hero_ine=UiArt.tiles(g.cart,"a/1/8/0",hero,22+hero,16,16)
  t.images.trwb_face001=UiArt.tiles(g.cart,"a/1/8/0",1+id,23+id,16,16)
  local set=Particles.decode(g.cart:member(archive,70))
  local e=set.emitters[0]
  s.sparks={clouds={{set=set,e=e,at=8,untilFrame=8+e.span+e.life,origin={x=128,y=96}}}}
end

local function texture(t,part)
  local name=part.texture
  if t.images[name] then return t.images[name] end
  local set=t.model.set
  local tex=set.textures[name]
  local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,set.palettes[part.palette]))
  local img=love.graphics.newImage(data)
  data:release()
  img:setFilter("nearest","nearest")
  if t.uv then img:setWrap("repeat","repeat") end
  t.images[name]=img
  return img
end

local function drawLayer(g,t,frame)
  local lg=love.graphics
  local m=t.model
  for i=0,m.count-1 do m:pose(i,t.joints:sample(frame,i,m.nodes[i].bind)) end
  local flash=0
  for i,p in ipairs(m:skin()) do
    local bit=frame*m.count+p.node
    local shown=not t.visibility or floor(t.visibility:byte(floor(bit/8)+1)/2^(bit%8))%2==1
    local alpha=t.colors:sample(frame,p.material).alpha or p.alpha
    if p.texture=="white" then
      flash=alpha
    elseif shown and alpha>0 then
      if t.names and t.names[p.texture] then
        local v=p.vertices[1]
        local player=p.texture=="name_down"
        g.font:draw(t.names[p.texture],128+v[1]*2+(player and 60 or 0),96-v[2]*2-16,
          {align=player and "right" or "left",color={1,1,1,alpha},shadow={0,0,0,alpha}})
      else
        local mesh=t.meshes[i]
        if not mesh then
          mesh=lg.newMesh(#p.vertices,"triangles","stream")
          mesh:setTexture(texture(t,p))
          t.meshes[i]=mesh
        end
        local uv=t.uv and t.uv:sample(frame,p.material) or {}
        for j,v in ipairs(p.vertices) do
          local scale=1400/(700-v[3])
          mesh:setVertex(j,128+v[1]*scale,96-v[2]*scale,
            v[4]*(uv.scaleU or 1)+(uv.offsetU or 0),v[5]*(uv.scaleV or 1)+(uv.offsetV or 0),
            v[6],v[7],v[8],1)
        end
        lg.setColor(1,1,1,alpha)
        lg.draw(mesh)
      end
    end
  end
  return flash
end

-- Two upper LCD flashes precede the cut-in. Keep the lower panel live
-- through the VS zoom, then cover both LCDs while the battle view loads.
function Intro.phase(tick)
  if tick<32 then return nil,(8-math.abs(tick%16-8))/8,0 end
  if tick<78 then return nil,math.max(0,math.min(1,(tick-36)/6,(78-tick)/6)),0 end
  return math.min(110,floor((tick-78)/2)),0,math.max(0,math.min(1,(tick-300)/4))
end

function Intro.draw(g,index,drawField,tick)
  local lg,s=love.graphics,g.encounter
  local frame,flash,black=Intro.phase(tick)
  lg.push("all")
  if black<1 then
    if index==2 then
      g.menu:idle(g.player)
      flash=0
    else
      drawField(g)
      if frame then
        if not s.faces then prepare(g,s) end
        lg.setColor(0,0,0,0.5)
        lg.rectangle("fill",0,0,256,192)
        flash=drawLayer(g,s.lines,frame)
        drawLayer(g,s.faces,frame)
      end
    end
    if flash>0 then
      lg.setColor(1,1,1,flash)
      lg.rectangle("fill",0,0,256,192)
    end
    if index~=2 and frame then
      s.sparks.frame=frame
      Particles.draw(lg,s.sparks)
    end
  end
  if black>0 then
    lg.setColor(0,0,0,black)
    lg.rectangle("fill",0,0,256,192)
  end
  lg.pop()
end

return Intro
