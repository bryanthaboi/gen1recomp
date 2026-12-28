-- ov076 ENCEFF_ModelSceneEventMain. Flash the field twice, then use
-- its upper LCD as the texture for a/1/2/9's animated encounter mesh.
local Art = require("src.core.game4.UiArt")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local RivalIntro = require("src.core.game5.RivalIntro")
local Encounter = {}
-- The model runs at 30 Hz. Allow for the screen capture before it
-- moves, then hold the white LCDs until the orbit starts on tick 176.
local flashTicks, meshStart, rampStart = 32,44,64
Encounter.duration = 176/60
Encounter.rivalDuration = RivalIntro.duration

function Encounter.phase(tick,lower)
  if tick<flashTicks then
    local level=8-math.abs(tick%16-8)
    return nil,lower and 0 or level/8
  end
  if tick<meshStart then return nil,0 end
  local frame=math.min(29,math.floor((tick-meshStart)/2))
  return frame,math.max(0,math.min(8,math.floor((tick-rampStart+2)/4)))/8
end

-- arm9 SCREENTEX_Draw. The camera is at Z=528 after the X rotation.
-- The 256x192 capture occupies the first 192 rows of the DS texture.
local projection = [[
  #ifdef VERTEX
  vec4 position(mat4 tp, vec4 p) {
    float depth = 528.0-p.y;
    vec2 pixel = vec2(128.0,96.0)*depth + p.xz*(96.0*3850.0/1398.0);
    vec4 clip = tp*vec4(pixel,0.0,depth);
    clip.z = depth-2.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    return Texel(tex,uv * vec2(1.0,4.0/3.0));
  }
  #endif
]]
local format={{"VertexPosition","float",3},{"VertexTexCoord","float",2}}

local function prepare(game,scene,drawField)
  local lg=love.graphics
  local id=7
  local function member(n) return Art.member(game.cart,"a/1/2/9",n) end
  local model=Model.new(member(id))
  scene.model,scene.joints=model,Joints.new(member(id-1))
  assert(scene.joints.count==model.count and scene.joints.frames==30,"Invalid encounter model")
  local captured=lg.newCanvas(512,384,{dpiscale=1})
  captured:setFilter("nearest","nearest")
  lg.push("all")
  lg.setCanvas({captured,depth=true})
  lg.clear(0,0,0,1,0,1)
  drawField(game)
  lg.pop()
  scene.mesh=lg.newMesh(format,#model.parts[1].vertices,"triangles","stream")
  scene.mesh:setTexture(captured)
  scene.shader=lg.newShader(projection)
end

function Encounter.draw(game,index,drawField)
  local lg,scene=love.graphics,game.encounter
  local tick=math.floor((game.time-game.since)*60+1e-6)
  if scene.trainer then return RivalIntro.draw(game,index,drawField,tick) end
  local frame,level=Encounter.phase(tick,index==2)
  if index==2 then
    game.menu:idle(game.player)
  elseif not frame then
    drawField(game)
  elseif level<1 then
    if not scene.mesh then prepare(game,scene,drawField) end
    local model=scene.model
    for i=0,model.count-1 do
      model:pose(i,scene.joints:sample(frame,i,model.nodes[i].bind))
    end
    scene.mesh:setVertices(model:skin()[1].vertices)
    lg.push("all")
    lg.setDepthMode("lequal",true)
    lg.setColor(1,1,1,1)
    lg.setShader(scene.shader)
    lg.draw(scene.mesh)
    lg.pop()
  end
  if level>0 then
    lg.setColor(1,1,1,level)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(1,1,1)
  end
end

return Encounter
