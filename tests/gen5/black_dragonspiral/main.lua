-- Single muted prepared visual verification for Dragonspiral Tower (#3955).
-- Uses the exact Scene.lua projection shader and real IRBO blocks 407 (zone:208),
-- 408 (zone:209) and 410 (zone:211) to verify:
--   1. zone:208 player visible on LOWER ground underpass (13,9, upper=false, 0u) with cutaway
--   2. zone:208 player visible on UPPER bridge arch (13,9, upper=true, 66u) at higher elevation
--   3. zone:208 elevated west-spur item actor[2] at (7,19) visible at 48u
--   4. zone:209 (block 408) & zone:211 (block 410) rail projections render cleanly with player visible
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local RailCamera=require("src.core.game5.field.RailCamera")
local TowerView=require("src.core.game5.field.TowerView")

local shaderCode=[[
  uniform vec3 offset;
  uniform vec2 turn;
  uniform vec2 rightAxis;
  uniform vec3 camera;
  uniform bool actor;
  uniform bool cutaway;
  varying vec4 foreground;
  #ifdef VERTEX
  vec4 position(mat4 transform_projection, vec4 p) {
    vec3 w = offset;
    if (!actor) {
      w += vec3(dot(p.xz, turn), p.y, dot(p.xz, vec2(-turn.y, turn.x)));
    }
    w.xz = vec2(dot(w.xz, rightAxis), dot(w.xz, vec2(-rightAxis.y, rightAxis.x)));
    float d = dot(w.yz, camera.xy);
    float q = 1.0 - d * camera.z;
    vec2 screen = vec2(w.x, w.z * camera.x - w.y * camera.y);
    foreground = vec4(screen, w.z, w.y);
    if (actor) {
      screen += p.xy;
      d -= p.y * camera.x / max(0.1, camera.y);
    }
    vec4 clip = transform_projection * vec4(screen, 0.0, q);
    clip.z = -d / 1024.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 pixel) {
    if (cutaway && !actor && foreground.z > 3.0 && foreground.w > 4.0) {
      float r = length((foreground.xy - vec2(0.0, -11.0)) / vec2(25.0, 30.0));
      if (r < 0.78 || (r < 1.0 && mod(floor(pixel.x) + floor(pixel.y), 2.0) < 1.0)) discard;
    }
    vec4 c = Texel(tex, uv) * tint;
    if (c.a < 0.01) discard;
    return c;
  }
  #endif
]]

local format={
  {"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
}

local function buildMeshes(g,bytes,set)
  local parts={}
  local mod=Model.new(bytes,set)
  for _,part in ipairs(mod:skin()) do
    if #part.vertices>0 then
      local m=g.newMesh(format,part.vertices,"triangles","static")
      local tex=set.textures[part.texture]
      local pal=set.palettes[part.palette]
      if tex and pal then
        local key=tex.offset.."/"..tostring(pal)
        if not set.images[key] then
          local id=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,pal))
          local img=g.newImage(id)
          id:release()
          img:setFilter("nearest","nearest")
          img:setWrap("repeat","repeat")
          set.images[key]=img
        end
        m:setTexture(set.images[key])
      end
      parts[#parts+1]=m
    end
  end
  return parts
end

local function makeMarkerMesh(g)
  -- Bright magenta 16x24 actor billboard quad so visibility at screen center is unambiguous
  local verts={
    {-8,-24,0, 0,0, 1,0,1,1}, {8,-24,0, 1,0, 1,0,1,1}, {8,0,0, 1,1, 1,0,1,1},
    {-8,-24,0, 0,0, 1,0,1,1}, {8,0,0, 1,1, 1,0,1,1}, {-8,0,0, 0,1, 1,0,1,1},
  }
  return g.newMesh(format,verts,"triangles","static")
end

local function countMagenta(imgData,cx,cy,rad)
  local hits,nonBlack=0,0
  local w,h=imgData:getDimensions()
  for y=0,h-1 do
    for x=0,w-1 do
      local r,gr,b=imgData:getPixel(x,y)
      if r+gr+b>0.05 then nonBlack=nonBlack+1 end
      if math.abs(x-cx)<=rad and math.abs(y-cy)<=rad and r>0.85 and gr<0.15 and b>0.85 then
        hits=hits+1
      end
    end
  end
  return hits,nonBlack
end

local function frameDiff(a,b)
  local diff=0
  local w,h=a:getDimensions()
  for y=0,h-1,2 do
    for x=0,w-1,2 do
      local r1,g1,b1=a:getPixel(x,y)
      local r2,g2,b2=b:getPixel(x,y)
      if math.abs(r1-r2)+math.abs(g1-g2)+math.abs(b1-b2)>0.08 then diff=diff+1 end
    end
  end
  return diff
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
    local texSet=Nitro.textures(cart:member("a/0/1/4",223))
    texSet.images={}
    local sh=g.newShader(shaderCode)
    local marker=makeMarkerMesh(g)
    local canvas=g.newCanvas(256,192)
    local depthCanvas=g.newCanvas(256,192,{format="depth24"})

    local function loadBlock(bid)
      local raw=cart:member("a/0/0/8",bid)
      local b=field:block(bid)
      local bmd=raw:sub(b.r.u32(4)+1,b.r.u32(8))
      return buildMeshes(g,bmd,texSet)
    end

    local m407=loadBlock(407)
    local m408=loadBlock(408)
    local m410=loadBlock(410)

    local function renderShot(meshes,cx,cy,scale,s,c,inv,rx,rz,elev,blockOrigin,cutaway,extraMarker)
      g.setCanvas({canvas,depthstencil=depthCanvas})
      g.clear(0,0,0,1,false,1)
      g.push("all")
      g.translate(128,96)
      g.scale(scale,scale)
      g.setDepthMode("lequal",true)
      g.setShader(sh)
      sh:send("camera",{s,c,inv})
      sh:send("rightAxis",{rx,rz})
      sh:send("cutaway",cutaway)
      sh:send("turn",{1,0})
      sh:send("actor",false)
      sh:send("offset",{(blockOrigin-cx)*16,-elev,(blockOrigin-cy)*16})
      g.setColor(1,1,1,1)
      for _,m in ipairs(meshes) do g.draw(m) end
      sh:send("actor",true)
      sh:send("cutaway",false)
      sh:send("offset",{0,2,0})
      g.draw(marker)
      if extraMarker then
        sh:send("offset",extraMarker)
        g.draw(marker)
      end
      g.pop()
      g.setCanvas()
      return canvas:newImageData()
    end

    -- Shot 1 & 2: zone:208 (13,9) LOWER underpass (0u, cutaway=true) vs UPPER bridge (66u)
    local pLow={map="zone:208",x=13,y=9,upper=nil,dir="up"}
    local cx1,cy1,k1,s1,c1,inv1=field:camera(pLow,13,9)
    local eLow=TowerView.cameraHeight(field,pLow)
    local imgLow=renderShot(m407,cx1,cy1,k1,s1,c1,inv1,1,0,eLow,15.5,TowerView.cutaway(pLow))
    local mLow,nbLow=countMagenta(imgLow,128,96,24)
    assert(nbLow>5000 and mLow>=80,"z208 lower underpass player not visible ("..mLow..","..nbLow..")")

    local pHigh={map="zone:208",x=13,y=9,upper=true,dir="left"}
    local eHigh=TowerView.cameraHeight(field,pHigh)
    local imgHigh=renderShot(m407,cx1,cy1,k1,s1,c1,inv1,1,0,eHigh,15.5,TowerView.cutaway(pHigh))
    local mHigh,nbHigh=countMagenta(imgHigh,128,96,24)
    assert(nbHigh>5000 and mHigh>=80,"z208 upper bridge player not visible ("..mHigh..","..nbHigh..")")
    local diffLH=frameDiff(imgLow,imgHigh)
    assert(diffLH>500,"z208 lower vs upper frames should differ clearly ("..diffLH..")")

    -- Shot 3: zone:208 west spur (6,19) showing item actor[2] at (7,19) elevated 48u
    local pSpur={map="zone:208",x=6,y=19,upper=nil,dir="right"}
    local cx3,cy3,k3,s3,c3,inv3=field:camera(pSpur,6,19)
    local eSpur=TowerView.cameraHeight(field,pSpur)
    local eItem=TowerView.height(field,pSpur,7,19)
    assert(eSpur==48 and eItem==48,"west spur heights must be 48u")
    local imgSpur=renderShot(m407,cx3,cy3,k3,s3,c3,inv3,1,0,eSpur,15.5,true,{(7-cx3)*16,2+eItem-eSpur,(19-cy3)*16})
    local mSpur,nbSpur=countMagenta(imgSpur,128,96,40)
    assert(nbSpur>4000 and mSpur>=160,"z208 west spur player+item not visible ("..mSpur..")")

    -- Shot 4: zone:209 curved staircase L02 d=7 (block 408, RailData 2ce9e5a5)
    local p209={map="zone:209",rail=2,x=7,y=0,dir="up",flags={},vars={},services={objects={}}}
    local cam209=assert(RailCamera.frame(field,p209))
    local img209=renderShot(m408,cam209.x,cam209.z,cam209.k,cam209.s,cam209.c,cam209.inv,cam209.rx,cam209.rz,cam209.y*16,16.0,true)
    local m209,nb209=countMagenta(img209,128,96,24)
    assert(nb209>5000 and m209>=80,"z209 player not visible ("..m209..","..nb209..")")

    -- Shot 5: zone:211 circular ring L00 d=10 (block 410, RailData 2ce9e5a5)
    local p211={map="zone:211",rail=0,x=10,y=0,dir="right",flags={},vars={},services={objects={}}}
    local cam211=assert(RailCamera.frame(field,p211))
    local img211=renderShot(m410,cam211.x,cam211.z,cam211.k,cam211.s,cam211.c,cam211.inv,cam211.rx,cam211.rz,cam211.y*16,16.0,true)
    local m211,nb211=countMagenta(img211,128,96,24)
    assert(nb211>5000 and m211>=80,"z211 player not visible ("..m211..","..nb211..")")

    print(string.format(
      "PASS muted LOVE tower visual 5/5 (z208 low=%dpx hi=%dpx diff=%d spur=%dpx | z209=%dpx | z211=%dpx)",
      mLow,mHigh,diffLH,mSpur,m209,m211))
  end)
  g.setCanvas()
  if not ok then
    io.stderr:write("FAIL: "..tostring(err).."\n")
    love.event.quit(1)
  else
    love.event.quit(0)
  end
end
