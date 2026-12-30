-- Single narrow muted LÖVE visual check for #4181 CastleEffect (ov64 0x255..0x258).
-- Renders real IRBO zone:278 (N's Castle Throne Room) + a/2/1/9[6..9] across:
--   1. Baseline room (effect inactive)
--   2. 0x255 toss midpoint (closed orb arc, frame 0)
--   3. 0x258 wait mark (burst frame 5, BTP0 mb_ef.1 -> mb_ef.2 swap)
--   4. Burst peak (frame 20, BMA0 alpha ~0.94 expansion)
--   5. Post-0x257 release (restores exact baseline & frees GPU handles)
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local CastleEffect=require("src.core.game5.field.CastleEffect")

local shaderCode=[[
  uniform vec3 offset;
  uniform vec2 turn;
  uniform vec3 camera;
  #ifdef VERTEX
  vec4 position(mat4 tp, vec4 p) {
    vec3 w = offset + vec3(dot(p.xz, turn), p.y, dot(p.xz, vec2(-turn.y, turn.x)));
    float d = dot(w.yz, camera.xy);
    float q = 1.0 - d * camera.z;
    vec2 screen = vec2(w.x, w.z * camera.x - w.y * camera.y);
    vec4 clip = tp * vec4(screen, 0.0, q);
    clip.z = -d / 1024.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex, uv) * tint;
    if (c.a < 0.01) discard;
    return c;
  }
  #endif
]]

local format={
  {"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
}

local function makeTexture(g,set,tex,pal)
  set.images=set.images or {}
  local key=tex.offset.."/"..tostring(pal)
  if not set.images[key] then
    local id=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,pal))
    local img=g.newImage(id)
    id:release()
    img:setFilter("nearest","nearest")
    img:setWrap("repeat","repeat")
    set.images[key]=img
  end
  return set.images[key]
end

local function shadeVertices(vertices)
  for _,v in ipairs(vertices) do
    if v[10] then
      local light=math.min(1,0.75+0.25*v[11]+0.12*v[12]-0.10*v[10])
      v[6],v[7],v[8]=light,light,light
    end
  end
  return vertices
end

local function buildMeshes(g,bytes,set,_,anim,color)
  local mod=Model.new(bytes,set)
  local parts={model=mod,anim=anim}
  for _,part in ipairs(mod:skin()) do
    if #part.vertices>0 then
      local m=g.newMesh(format,shadeVertices(part.vertices),"triangles",anim and "dynamic" or "static")
      local tex=part.texture and set.textures[part.texture]
      local pal=part.palette and set.palettes[part.palette]
      if tex and pal then m:setTexture(makeTexture(g,set,tex,pal)) end
      local alphaTrack=color and color.tracks[part.material] and part.material or nil
      parts[#parts+1]={
        mesh=m,material=part.material,alpha=part.alpha or 1,
        cull=part.faces==2 and "back" or part.faces==1 and "front" or "none",
        blended=alphaTrack~=nil or (part.alpha or 1)<1 or (tex and (tex.format==1 or tex.format==6)),
        alphaTrack=alphaTrack,
        node=part.node,
      }
    end
  end
  return parts
end

local function animateParts(parts,frame,clip)
  if not clip or not parts.model then return end
  local model=parts.model
  for i=0,model.count-1 do
    model:pose(i,clip:sample(frame,i,model.nodes[i].bind))
  end
  local skinned=model:skin()
  for i,sp in ipairs(skinned) do
    local p=parts[i]
    if p and p.mesh and #sp.vertices>0 then p.mesh:setVertices(shadeVertices(sp.vertices)) end
  end
end

local function diffPixels(a,b)
  local n=0
  local w,h=a:getDimensions()
  for y=0,h-1 do
    for x=0,w-1 do
      local r1,g1,b1=a:getPixel(x,y)
      local r2,g2,b2=b:getPixel(x,y)
      if math.abs(r1-r2)+math.abs(g1-g2)+math.abs(b1-b2)>0.05 then n=n+1 end
    end
  end
  return n
end

function love.load()
  local g=love.graphics
  local ok,err=pcall(function()
    local romPath=assert(os.getenv("BLACK_ROM"),"BLACK_ROM required")
    local fh=assert(io.open(romPath,"rb"))
    local rom=fh:read("*a")
    fh:close()

    local cart=assert(Cart.open(rom))
    local field=Field.new(cart)
    local z=assert(field:zone("zone:278"))
    local texSet=Nitro.textures(cart:member("a/0/1/4",z.area))
    local sh=g.newShader(shaderCode)
    local canvas=g.newCanvas(256,192)
    local depthCanvas=g.newCanvas(256,192,{format="depth24"})

    -- Load Throne Room blocks for zone:278 (1x2 matrix, upper cell y=0 contains (16,6..14))
    local roomParts={}
    for cy=0,z.matrix.height-1 do
      local bid=field:cell({map="zone:278"},0,cy)
      if bid then
        local raw=cart:member("a/0/0/8",bid)
        local b=field:block(bid)
        local bmd=raw:sub(b.r.u32(4)+1,b.r.u32(8))
        roomParts[#roomParts+1]={cy=cy,parts=buildMeshes(g,bmd,texSet)}
      end
    end

    -- Aim camera at the Throne Room dais (16,7) as in Script 556 e11.
    local p={map="zone:278",x=16,y=7,dir="up",flags={},vars={},services={objects={}}}
    local cx,cy,scale,s,c,inv=field:camera(p,16,7)
    local scene={field=field}

    local function renderFrame(time)
      g.setCanvas({canvas,depthstencil=depthCanvas})
      g.clear(0,0,0,1,false,1)
      g.push("all")
      g.translate(128,96)
      g.scale(scale,scale)
      g.setDepthMode("lequal",true)
      g.setShader(sh)
      sh:send("camera",{s,c,inv})
      sh:send("turn",{1,0})
      g.setColor(1,1,1,1)
      local translucent={}
      for _,blk in ipairs(roomParts) do
        local off={(15.5-cx)*16,-48,(blk.cy*32+15.5-cy)*16}
        sh:send("offset",off)
        for _,part in ipairs(blk.parts) do
          if part.blended then
            translucent[#translucent+1]={off,part}
          else
            g.setMeshCullMode(part.cull)
            g.draw(part.mesh)
          end
        end
      end
      CastleEffect.draw(scene,p,time,function(bytes,set,r,anim,col)
        return buildMeshes(g,bytes,set,r,anim,col)
      end,animateParts,function(parts,tx,ty,tz)
        local off={(tx-cx)*16,ty-48,(tz-cy)*16}
        -- In zone:278 blk 584, static pre-break wall n_kabe6 sits at tileZ=7.75
        -- while 0x256 burst lands at (16,40,6) in the broken-wall opening.
        -- Keep 0x255 toss under strict lequal depth; draw post-wall burst overlay.
        local overlay=tz<7.75
        sh:send("offset",off)
        for _,part in ipairs(parts) do
          if (part.alpha or 1)>0.01 then
            if part.blended or overlay then
              translucent[#translucent+1]={off,part,overlay}
            else
              g.setMeshCullMode(part.cull)
              g.setColor(1,1,1,part.alpha or 1)
              g.draw(part.mesh)
            end
          end
        end
        g.setColor(1,1,1,1)
      end)
      for _,item in ipairs(translucent) do
        local off,part,overlay=item[1],item[2],item[3]
        g.setDepthMode(overlay and "always" or "lequal",false)
        sh:send("offset",off)
        g.setMeshCullMode(part.cull)
        g.setColor(1,1,1,part.alpha or 1)
        g.draw(part.mesh)
      end
      g.setColor(1,1,1,1)
      g.pop()
      g.setCanvas()
      return canvas:newImageData()
    end

    local imgBase=renderFrame(0)

    -- 0x255 toss midpoint (frame 0 orb in flight)
    field.castleEffect={phase="toss",fromX=16,fromY=48,fromZ=12,toX=16,toY=40,toZ=6,arcHeight=80,frames=20,start=0}
    local imgToss=renderFrame(10/30)
    local dToss=diffPixels(imgBase,imgToss)
    assert(dToss>30,"0x255 toss should render visibly ("..dToss..")")

    -- 0x258 mark (burst frame 5: texture swap mb_ef.1 -> mb_ef.2)
    field.castleEffect={phase="burst",x=16,y=40,z=6,frames=46,start=1.0}
    local imgF5=renderFrame(1.0+5/30)
    local dF5=diffPixels(imgBase,imgF5)
    assert(dF5>100 and scene.castleEffectMeshes.patternKey=="mb_ef.2|mb_ef.2_pl",
      "0x258 frame 5 burst/pattern check failed ("..dF5..", "..tostring(scene.castleEffectMeshes.patternKey)..")")

    -- Burst peak frame 20 (bright expansion)
    local imgF20=renderFrame(1.0+20/30)
    local dF20=diffPixels(imgBase,imgF20)
    local d5to20=diffPixels(imgF5,imgF20)
    assert(dF20>500 and d5to20>500,"burst peak frame 20 should expand visibly ("..dF20..","..d5to20..")")

    -- Post-0x257 release restores exact baseline & releases meshes
    CastleEffect.release({field=field})
    assert(field.castleEffect==nil and scene.castleEffectMeshes==nil,"release clears state and meshes")
    local imgAfter=renderFrame(3.0)
    local dAfter=diffPixels(imgBase,imgAfter)
    assert(dAfter==0,"post-release frame must match baseline exactly ("..dAfter..")")

    print(string.format(
      "PASS muted LOVE CastleEffect 5/5 (toss=%dpx f5=%dpx f20=%dpx f5->20=%dpx postReleaseDiff=%dpx)",
      dToss,dF5,dF20,d5to20,dAfter))
  end)
  g.setCanvas()
  if not ok then
    io.stderr:write("FAIL: "..tostring(err).."\n")
    love.event.quit(1)
  else
    love.event.quit(0)
  end
end
