-- Juniper's present. ov223/psel.c advances both ICA cameras and all
-- object tracks by 2048/4096 of a sample on each display frame.
local Art = require("src.core.game4.UiArt")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Nitro = require("src.core.game4.Nitro")
local Animation = require("src.import.gen5.Animation")
local Gift = {pause=138/60, sound1=180/60, sound2=225/60, duration=304/60}
Gift.__index = Gift

local archive = "a/2/0/5"
local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
-- PSEL_GRAPHIC_InitG3d uses FX_SinCosTable[227] for the half angle.
-- Both ICA tracks use X rotation only, looking down the negative Z axis.
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec2 pitch;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz - eye;
    float d = dot(p.yz, vec2(pitch.x,-pitch.y));
    vec2 screen = vec2(p.x, -dot(p.yz,pitch.yx));
    vec4 clip = tp*vec4(vec2(128.0,96.0)*d + screen*(96.0*3850.0/1398.0),0.0,d);
    clip.z = d-2.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex,uv*uvTransform.xy+uvTransform.zw)*tint;
    if (pixel.a < 0.01) discard;
    return pixel;
  }
  #endif
]]

local function wrap(bits)
  if bits%2 == 0 then return "clamp" end
  return bits%8 >= 4 and "mirroredrepeat" or "repeat"
end

local function texture(set,part)
  local name = part.texture
  if not set.images[name] then
    local tex = set.textures[name]
    local pixels = Nitro.pixels(set,tex,set.palettes[part.palette])
    local data = love.image.newImageData(tex.width,tex.height,"rgba8",pixels)
    local image = love.graphics.newImage(data)
    data:release()
    image:setWrap(wrap(part.wrap),wrap(math.floor(part.wrap/2)))
    image:setFilter("nearest","nearest")
    set.images[name] = image
  end
  return set.images[name]
end

local function object(cart,id)
  local model = Model.new(Art.member(cart,archive,id))
  local joints = Joints.new(Art.member(cart,archive,id+1))
  assert(model.count==joints.count,"Missing gift box joints")
  return {model=model, joints=joints, meshes={}}
end

function Gift.new(cart)
  local wrapped, open = object(cart,29), object(cart,34)
  wrapped.color = Materials.colorAnimation(Art.member(cart,archive,31))
  wrapped.uv = Materials.textureAnimation(Art.member(cart,archive,32))
  wrapped.camera = cart:member(archive,33)
  open.camera = cart:member(archive,36)
  local ball = {model=Model.new(Art.member(cart,archive,37)), meshes={},
    color=Materials.colorAnimation(Art.member(cart,archive,38)),
    joints=Joints.new(Art.member(cart,archive,39))}
  return setmetatable({wrapped=wrapped,open=open,ball=ball,shader=love.graphics.newShader(shader),
    ceiling=Art.screen(cart,archive,15,18,6,{opaque=true}),
    stage=Art.screen(cart,archive,16,19,7,{opaque=true}),
    pointer=Art.cell(cart,archive,17,24,0,11),
    motion=assert(Animation.nanr(Art.member(cart,archive,28)))},Gift)
end

local function drawObject(program,obj,tick)
  local g,model = love.graphics,obj.model
  if obj.joints then
    for i=0,model.count-1 do
      model:pose(i,obj.joints:sample(tick,i,model.nodes[i].bind))
    end
  end
  for i,part in ipairs(model:skin()) do
    local color = obj.color and obj.color:sample(tick,part.material)
    local alpha = color and color.alpha or part.alpha
    if alpha>0 then
      local mesh = obj.meshes[i]
      if not mesh then
        mesh = g.newMesh(format,#part.vertices,"triangles","stream")
        mesh:setTexture(texture(model.set,part))
        obj.meshes[i] = mesh
      end
      local uv = obj.uv and obj.uv:sample(tick,part.material) or {}
      program:send("uvTransform",{uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0})
      mesh:setVertices(part.vertices)
      g.setMeshCullMode(part.faces==2 and "back" or "none")
      -- A5I3 light cones are translucent. They must not set the depth
      -- buffer ahead of objects farther away in the same display list.
      g.setDepthMode("lequal",model.set.textures[part.texture].format~=6 and alpha==1)
      g.setColor(1,1,1,alpha)
      g.draw(mesh)
    end
  end
end

-- ov223 sPselPositions, d_021BC716 and sPselTable. Each confirmation
-- shot has its own 18-tick section of the second ICA camera.
local positions = {{-12.5,29,3.6},{0,29,-7},{12.5,29,3.6}}
local pointers = {{66,39},{128,13},{189,39}}
local closeup = {80,100,120}

-- ov223 d_021BC75C. Touch selection previews a partner first. Only the
-- separate task-menu button begins the confirmation camera move.
local hits={{66,96,32},{128,66,26},{189,96,32}}
function Gift.touch(x,y)
  if y>=168 and y<192 and x>=72 and x<184 then return "pick" end
  for i,h in ipairs(hits) do
    if (x-h[1])^2+(y-h[2])^2<=h[3]^2 then return i end
  end
end

-- ov223 sPselMotion. Two parabolic jumps with an eight-tick pause at
-- three-quarter size. The center ball starts slightly higher.
local hops={{53,73,90,83},{128,68,128,81},{202,73,165,83}}
function Gift.pose(which,tick)
  local p=hops[which]
  local leg=math.max(0,math.min(4,tick<12 and tick or tick-12))/4
  local x,y,tx,ty,scale=p[1],p[2],p[3],p[4],0.5
  if tick>=12 then x,y,tx,ty,scale=tx,ty,128,94,0.75 end
  return math.floor(x+(tx-x)*leg),math.floor(y+(ty-y)*leg-128*leg*(1-leg)),
    scale+leg/4,math.max(0,math.min(1,tick/16))
end

-- All three groups have a forward and reverse confirmation shot, then
-- a separate camera push into the chosen ball (d_021BC790).
function Gift.camera(choice,zoom,reverse,take)
  if take then return (140+120*(choice-1)+math.min(118,take))/2 end
  if reverse and reverse<18 then return (closeup[choice]+18-reverse)/2 end
  if zoom then return (closeup[choice]+math.min(18,zoom))/2 end
  return 39
end

function Gift:box(frame,first,choice,confirm,elapsed,chosen,zoom,reverse,take)
  local g,program = love.graphics,self.shader
  local obj = first and self.wrapped or self.open
  local tick = (first and frame or math.max(0,frame-226))/2
  local camera = tick
  if choice then
    camera=Gift.camera(choice,confirm and math.max(0,elapsed-(zoom or elapsed)),reverse,take)
  end
  if self.choice~=choice then self.choice,self.selectedAt = choice,elapsed end
  local age = math.max(0,elapsed-(chosen or self.selectedAt or 0))
  local rx,_,_,x,y,z = love.data.unpack("<ffffff",obj.camera,9+24*math.floor(camera))
  local angle = math.rad(rx)
  g.push("all")
  g.setColor(27/31,25/31,11/31)
  g.rectangle("fill",0,0,256,192)
  g.setShader(program)
  program:send("pitch",{math.sin(angle),math.cos(angle)})
  -- The selected ball has a translucent halo. Lay down the opaque box
  -- first so its interior cannot cover the pixels outside the sphere.
  program:send("eye",{x,y,z})
  drawObject(program,obj,tick)
  if not first then
    for i,p in ipairs(positions) do
      program:send("eye",{x-p[1],y-p[2],z-p[3]})
      drawObject(program,self.ball,i==choice and (age/2)%self.ball.joints.frames or 0)
    end
  end
  g.pop()
  -- ov223/psel.c PSEL_InitBgLayers places a darkened band behind the text.
  if frame>134 and frame<142 then
    g.setColor(0,0,0,(4-math.abs(frame-138))/8)
    g.rectangle("fill",0,32,256,128)
    g.setColor(1,1,1)
  end
  if not first and frame>=304 and not take then
    g.setColor(0,0,0,0.5)
    g.rectangle("fill",0,136,256,48)
    g.setColor(1,1,1)
    if choice and not confirm and (not reverse or reverse>=18) then
      local point = pointers[choice]
      local pose = Animation.frame(self.motion,0,age)
      self.pointer(point[1],point[2]+pose.translate_y)
    end
  end
end

function Gift:draw(seconds,screen,choice,confirm,elapsed,chosen,zoom,unzoom,take)
  local g = love.graphics
  local frame = math.floor(math.max(0,math.min(seconds,Gift.duration))*60+0.0001)
  local first = frame<210
  -- The letter is attached to the wrapped 3D model on the upper LCD.
  -- PSEL_GRAPHIC_StateEnter swaps the 3D engine to the touch screen.
  if screen==(first and 2 or 1) then
    g.setColor(251/255,251/255,251/255)
    g.draw(first and self.ceiling or self.stage)
    g.setColor(1,1,1)
  else
    self:box(frame,first,choice,confirm,math.floor((elapsed or seconds)*60),
      chosen and math.floor(chosen*60),zoom and math.floor(zoom*60),
      unzoom and math.floor((elapsed-unzoom)*60+1e-6),take)
  end
  -- The two shots are separated by a white fade.
  if frame>=199 and frame<226 then
    g.setColor(1,1,1,first and (frame-199)/11 or (226-frame)/16)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  end
end

return Gift
