-- Reshiram (Black) or Zekrom (White), its reflection and the surrounding stage. The cartridge
-- holds the same BMD/BCA joint data as Johto and a separate ICA camera stream.
local Art = require("src.core.game4.UiArt")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Binary = require("src.import.gen5.Binary")
local Animation = require("src.import.gen5.Animation")
local Title = {}
Title.__index = Title
-- STARTMENU_TitleDemoUpdateTimer starts counting after the opening fade.
Title.swap = 23+668
-- Ticks before the checkerboard and the model start to move.
local still = {upper=2,model=3}
local idleStart = 0x14b5
local floor, sin, cos = math.floor, math.sin, math.cos
local DEMO, LOGO = "a/1/6/0", "a/0/2/6"
local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}

-- The original title uses two displays. Pan the camera right to keep the
-- left side clear for the original logo, PRESS START and checkerboard.
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
  uniform vec3 projection;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz-eye;
    vec2 screen = vec2(dot(p,rightAxis), -dot(p,upAxis));
    float d = -dot(p,backAxis);
    vec4 clip = tp*vec4(projection.xy*d + screen*projection.z, 0.0,d);
    clip.z = d-0.2;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex,uv)*tint;
    if (pixel.a < 0.01) discard;
    return pixel;
  }
  #endif
]]

-- The camera stores Euler angles in degrees and world positions as six
-- little-endian IEEE single-precision numbers per frame.
local function float(r,at)
  local bits = r.u32(at)
  local exp = floor(bits/8388608)%256
  if exp == 0 then return 0 end
  assert(exp < 255, "Invalid title camera")
  return (bits >= 2147483648 and -1 or 1) * (1+bits%8388608/8388608) * 2^(exp-127)
end

local function lookAt(program,r,tick,dual)
  local p = 8+24*tick
  local x, y = math.rad(float(r,p)), math.rad(float(r,p+4))
  -- The title track has no roll. Apply X pitch then Y yaw (ICA_ANIME).
  program:send("rightAxis",{cos(y),0,-sin(y)})
  program:send("upAxis",{sin(x)*sin(y),cos(x),sin(x)*cos(y)})
  program:send("backAxis",{cos(x)*sin(y),-sin(x),cos(x)*cos(y)})
  program:send("eye",{float(r,p+12),float(r,p+16),float(r,p+20)})
  if dual then
    -- ov088 STARTMENU_Demo3dInit uses a half angle of 0x155/4096 turns.
    program:send("projection",{127.5,95.5,96/math.tan(341*math.pi/2048)})
  else
    -- Keep the eye clear of the logo during the initial close-up.
    program:send("projection",{171+66*math.max(0,1-tick/90)^2,102,132})
  end
end

local function wrap(bits)
  if bits%2 == 0 then return "clamp" end
  return bits%8 >= 4 and "mirroredrepeat" or "repeat"
end

local function texture(set,part,animation)
  local name = animation.texture or part.texture
  if not set.images[name] then
    local tex = set.textures[name]
    local bytes = Nitro.pixels(set,tex,set.palettes[animation.palette or part.palette])
    local data = love.image.newImageData(tex.width,tex.height,"rgba8",bytes)
    local image = love.graphics.newImage(data)
    data:release()
    image:setWrap(wrap(part.wrap),wrap(floor(part.wrap/2)))
    image:setFilter("nearest","nearest")
    set.images[name] = image
  end
  return set.images[name]
end

local editions = {
  black = {dragon=227, pattern=228, reflection=230, stage=232, camera=233, checker="check_b"},
  white = {dragon=235, pattern=236, reflection=238, stage=240, camera=241, checker="check_w.1"},
}

local function object(cart,id,checkerTex)
  local model = Model.new(Art.member(cart,DEMO,id))
  local joints = Joints.new(Art.member(cart,DEMO,id-1))
  assert(model.count == joints.count, "Missing title joints")
  -- The only non-identity texture matrix in the three title models
  -- belongs to the stage's checkerboard (BMD material "white", S=4).
  for _,part in ipairs(model.parts) do
    if part.texture==checkerTex then
      for _,v in ipairs(part.vertices) do v.output[4]=v[4]*4 end
    end
  end
  return {model=model, joints=joints, meshes={}}
end

local function drawObject(obj,tick)
  local g, model = love.graphics, obj.model
  for i = 0,model.count-1 do
    model:pose(i,obj.joints:sample(tick,i,model.nodes[i].bind))
  end
  for i,part in ipairs(model:skin()) do
    if part.alpha > 0 then
      local anim = obj.pattern and obj.pattern:sample(tick,part.material) or {}
      local mesh = obj.meshes[i]
      if not mesh then
        mesh = g.newMesh(format,#part.vertices,"triangles","stream")
        obj.meshes[i] = mesh
      end
      mesh:setTexture(texture(model.set,part,anim))
      mesh:setVertices(part.vertices)
      g.setMeshCullMode(part.faces == 2 and "back" or "none")
      g.setColor(1,1,1,part.alpha)
      g.draw(mesh)
    end
  end
end

local function shade(white)
  -- Keep the logo legible as the camera passes the wings.
  local c=white and 1 or 0
  local function corner(x,y,alpha)
    return {x,y,0,0,c,c,c,alpha}
  end
  return love.graphics.newMesh({
    corner(0,0,1),corner(0,192,1),corner(90,0,0.82),corner(90,192,0.82),
    corner(158,0,0),corner(158,192,0)
  },"strip","static")
end

function Title.new(cart, version)
  local ed = editions[version or (cart and cart.version) or "black"] or editions.black
  local self = setmetatable({
    camera=Binary.reader(cart:member(DEMO,ed.camera)),
    dragon=object(cart,ed.dragon,ed.checker), reflection=object(cart,ed.reflection,ed.checker),
    stage=object(cart,ed.stage,ed.checker),
    shader=love.graphics.newShader(shader),
    logo=Art.screen(cart,LOGO,0,1,2), checker=Art.screen(cart,LOGO,0,3,2),
    shade=shade(ed==editions.white), white=ed==editions.white,
    credit=Art.screen(cart,LOGO,9,10,8),
    prompt=Art.cell(cart,LOGO,5,6,1,4),
    blink=assert(Animation.nanr(Art.member(cart,LOGO,7))),
  },Title)
  self.dragon.pattern = Materials.texturePattern(Art.member(cart,DEMO,ed.pattern))
  return self
end

local function targets(self,dpi)
  if self.modelDpi==dpi then return end
  if self.canvas then
    self.canvas:release()
    self.capture:release()
  end
  self.canvas=love.graphics.newCanvas(512,384,{dpiscale=dpi})
  self.capture=love.graphics.newCanvas(512,384,{dpiscale=dpi})
  self.capture:setFilter("linear","nearest")
  self.modelDpi=dpi
  -- Seed the new capture at full opacity even if the animation tick hasn't changed.
  self.lastTick=nil
end

local function drawChecker(self,tick)
  local x = floor(tick/2)%256
  love.graphics.draw(self.checker,-x,0)
  love.graphics.draw(self.checker,256-x,0)
end

-- ov088 STARTMENU_CaptureVblankTask blends each new frame with the last
-- capture at 12:4, switching to 8:8 during the cry. Accumulate only
-- once per animation tick, even on a high-refresh display.
local function capture(self,tick,cry)
  local g = love.graphics
  local pressed = cry and not self.lastCry
  local dt = pressed and 1 or tick-(self.lastTick or tick)
  if dt==0 and self.lastTick then return end
  local alpha = 1
  if self.lastTick and dt>0 and dt<8 then alpha=1-(cry and 0.5 or 0.25)^dt end
  self.lastTick,self.lastCry = tick,cry
  g.setCanvas(self.capture)
  g.setDepthMode()
  g.setMeshCullMode("none")
  g.setShader()
  g.origin()
  g.setColor(1,1,1,alpha)
  g.draw(self.canvas)
end

function Title:draw(elapsed,screen,cry,resumeAt,game)
  local g = love.graphics
  local count = self.camera.u32(0)
  -- The title key jumps straight to the close-up in the same camera
  -- and joint tracks. The checker keeps scrolling as the prompt hides.
  local tick = ((cry and 0x1389 or 0)+math.max(0,elapsed-still.model))%count
  if resumeAt then tick=idleStart+math.max(0,elapsed-resumeAt-still.upper)%(count-1-idleStart) end
  local tour = not cry and not resumeAt and elapsed>=Title.swap
  if cry then
    if not self.cry then self.scrollOrigin=self.scroll or 0 end
    self.scroll = self.scrollOrigin+elapsed
  else
    self.scroll = elapsed-still.upper
  end
  self.cry = cry
  if screen==(tour and 2 or 1) then
    self.logo:setFilter("nearest","nearest")
    g.setColor(251/255,251/255,251/255)
    if not tour then drawChecker(self,self.scroll) end
    g.draw(self.logo)
    if not cry and not tour and Animation.frame(self.blink,0,math.max(0,elapsed-still.upper)).cell_id==1 then self.prompt(128,96) end
    g.setColor(1,1,1)
    return tour
  end
  targets(self,game and game.modelDpi or 1)
  g.push("all")
  g.setCanvas({self.canvas, depthstencil=game and game.depth, depth=not (game and game.depth)})
  g.origin()
  g.scale(2,2)
  g.setScissor()
  g.clear(0,0,0,1)
  g.setDepthMode("lequal",true)
  g.setShader(self.shader)
  -- ov088 increments the ICA camera before drawing and the joints after.
  lookAt(self.shader,self.camera,math.min(tick+1,count-1),screen)
  drawObject(self.dragon,tick)
  drawObject(self.reflection,tick)
  drawObject(self.stage,tick)
  capture(self,elapsed,cry)
  g.pop()

  g.setColor(1,1,1)
  g.draw(self.capture,0,0,0,0.5)
  if screen then
    if not tour then g.draw(self.credit) end
    return tour
  end
  g.draw(self.shade)
  -- White's checker is opaque white across the middle. Adding it to
  -- the stage here would wash out Zekrom, which is already over checks.
  if not self.white then
    g.setBlendMode("add")
    g.setColor(1,1,1,0.65)
    drawChecker(self,self.scroll)
    g.setBlendMode("alpha")
  end
  for i=0,31 do
    g.setColor(0,0,0,0.95*(1-i/32))
    g.rectangle("fill",0,191-i,256,1)
  end
  g.setColor(1,1,1)
  self.logo:setFilter("linear","linear")
  g.draw(self.logo,-11,0,0,0.625)
  g.draw(self.credit,56,0)
  if not cry then
    g.setColor(1,1,1,0.8+0.2*cos(elapsed/15))
    self.prompt(69,45)
  end
  g.setColor(1,1,1)
  return tour
end

return Title
