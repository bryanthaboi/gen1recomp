-- The DS lights vertices, then modulates the texture. Edge marking uses
-- the visible polygon ID and depth, so a seam within one roof stays clean.
local Dissolve = require("src.core.ds.VoidFill").dissolve
local Shading = {}

local vertex = [[
  #ifdef VERTEX
  #if __VERSION__ >= 300
  layout(location = 4)
  #endif
  attribute vec3 SurfaceNormal;
  uniform vec3 lightDir[4];
  uniform vec3 lightRGB[4];
  uniform vec3 material[4]; // diffuse, ambient, specular, emission (RGB5)
  uniform float lightMask;
  uniform float lightOn[4];
  varying vec3 illumination;

  // The DS works in whole numbers: normals and lights are cut to 1/512 once
  // they face the camera, and each product is cut again. A full channel
  // stands for 32/32.
  float s11(float v) { return mod(v + 1024.0, 2048.0) - 1024.0; }
  vec3 lit(vec3 n, mat3 view) {
    vec3 sum = material[3] * 16384.0;
    for (int i=0; i<4; i++) {
      if (lightOn[i] > 0.5) {
        vec3 l = -floor(floor(lightDir[i] * 512.0 + 0.5) * view / 4096.0);
        vec3 parts = floor(vec3(s11(l.x), s11(l.y), s11(l.z)) * n / 512.0);
        float along = parts.x + parts.y + parts.z;
        float shine = 0.0;
        if (along > 0.0) {
          sum += material[0] * lightRGB[i] * s11(along);
          float facing = s11(along + n.z);
          facing = mod(floor(facing * facing / 1024.0), 1024.0);
          float den = l.z + 512.0;
          if (den > 0.0) shine = clamp(floor(facing * floor(262144.0 / den) / 256.0) - 512.0, 0.0, 511.0);
        }
        sum += (material[2] * shine + material[1] * 512.0) * lightRGB[i];
      }
    }
    return min(floor(sum / 16384.0), vec3(31.0)) + 1.0;
  }

  // The columns are the right, up and near axes of the camera.
  mat3 facing(vec3 eye) {
    vec3 right = normalize(vec3(eye.z, 0.0, -eye.x));
    return mat3(floor(right * 4096.0 + 0.5), floor(cross(eye, right) * 4096.0 + 0.5), floor(eye * 4096.0 + 0.5));
  }

  vec3 shade(vec3 n, vec3 eye) {
    mat3 view = facing(eye);
    return lit(floor(floor(n * 512.0 + 0.5) * view / 4096.0), view);
  }

  // A sprite always faces the camera.
  vec3 shadeSprite(vec3 eye) { return lit(vec3(0.0, 0.0, 511.0), facing(eye)); }

  #endif
]]

local pixel = [[
  #ifdef PIXEL
  // Phones default to 16-bit floats here, too coarse for five-bit colors,
  // texture coordinates and depth.
  varying highp vec3 illumination;
  uniform bool fieldColors;
  uniform float polygon;
  uniform float alphaPass;
  uniform highp vec4 fieldUV; // normalized texture scale and translation
  uniform highp vec2 fieldSkew; // the rest of a texture that turns
]] .. Dissolve .. [[
  vec4 fieldPixel(vec4 color, Image tex, highp vec2 uv) {
    if (dissolve != 0.0 && dissolved(gl_FragCoord.xy)) discard;
    vec4 pixel = Texel(tex, uv * fieldUV.xy + uv.yx * fieldSkew + fieldUV.zw);
    pixel.a *= color.a;
    // The faintest DS texel, 1/31, still draws.
    if (pixel.a < 0.02) discard;
    // An interpolated vertex alpha of one can fall just short of it. The
    // most opaque blended texel is 30/31, so 0.99 parts the two passes.
    if ((alphaPass > 0.0 && pixel.a < 0.99) || (alphaPass < 0.0 && pixel.a >= 0.99)) discard;
    if (fieldColors) {
      // Keep five-bit channels through modulation. Field color captures
      // use the five high bits of each output byte.
      highp vec3 texel = floor(pixel.rgb * 31.0 + 0.5);
      // GX modulation multiplies expanded channels, subtracts one, then
      // truncates. A white light preserves every palette entry, even 31.
      // A color between two vertices has six bits.
      highp vec3 tint = floor((illumination - 1.0) * color.rgb * 2.0 + 1.875) + 1.0;
      pixel.rgb = max(vec3(0.0),floor(((texel+1.0)*tint-0.5)/64.0)) * (8.0 / 255.0);
      pixel.a = (floor(pixel.a * 31.0 + 0.5) + 1.0) / 32.0;
    } else pixel.rgb *= color.rgb;
    return pixel;
  }
]]

local single = [[
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    return fieldPixel(color, tex, VaryingTexCoord.xy);
  }
  #endif
]]

local multiple = [[
  uniform Image MainTex;
  uniform float fog; // 1 takes the fog, 0 stands clear of it, -1 parts it
  void effect() {
    vec4 pixel = fieldPixel(VaryingColor, MainTex, VaryingTexCoord.xy);
    love_Canvases[0] = pixel;
    // IDs start at one in the attachment. Reserve zero for actors and
    // empty space. Blended surfaces leave the opaque polygon intact.
    highp float z = floor(gl_FragCoord.z * 65535.0);
    love_Canvases[1] = vec4(polygon, floor(z/256.0), mod(z,256.0), 255.0) / 255.0;
    if (pixel.a < 0.99) love_Canvases[1] = vec4(0.0);
    // A blended pixel clears the fog behind it only if its own flag is off.
    love_Canvases[2] = vec4(max(fog, 0.0), 0.0, 0.0, pixel.a < 0.99 && fog > -0.5 ? 0.0 : 1.0);
  }
  #endif
]]

local outline = [[
  uniform Image ids;
  uniform vec2 stepUV;
  uniform vec3 ink[4];
  uniform bool quantize;
  uniform bool dark;
  uniform bool raster;
  uniform Image fog;
  uniform bool mist;
  uniform float mistTable[34]; // the first and last entries stand twice
  uniform vec3 mistColor;
  uniform highp vec2 mistRange; // offset and step of the 15-bit depth
  uniform bool tilted;
  uniform highp vec3 tiltLens; // near, far and distance of the tilted camera
  uniform highp vec3 ownLens; // the same for the camera of the map

  // The depth that a tilted pixel would have with the camera of the map.
  highp float untilt(highp float z) {
    highp float n = tiltLens.x, f = tiltLens.y;
    highp float off = f*n / (f - z/65535.0*(f - n)) - tiltLens.z;
    if (ownLens.z == 0.0) return 65535.0 * clamp(0.5 + off/2048.0, 0.0, 1.0);
    n = ownLens.x; f = ownLens.y;
    return 65535.0 * clamp(f*(off + ownLens.z - n) / ((f - n)*max(n, off + ownLens.z)), 0.0, 1.0);
  }

  vec3 six(vec3 five) { return five * 2.0 + step(vec3(0.5), five); }

  // The fog unit works on six-bit channels.
  vec3 fogged(vec3 rgb, vec2 uv) {
    if (!mist || Texel(fog, uv).r < 0.5) return rgb;
    highp vec2 z = floor(Texel(ids, uv).gb * 255.0 + 0.5);
    highp float deep = z.x*256.0 + z.y;
    if (tilted) deep = untilt(deep);
    highp float at = clamp((floor(deep / 2.0) - mistRange.x) / mistRange.y, 0.0, 32.0);
    float density = mistTable[33];
    for (int i = 0; i < 32; i++)
      if (int(at) == i) density = mix(mistTable[i], mistTable[i+1], at - float(i));
    density = floor(density);
    if (density >= 127.0) density = 128.0;
    return floor((mistColor * density + rgb * (128.0 - density)) / 128.0);
  }

  // The DS fills every pixel that a line of a polygon touches. Each has two
  // samples side by side. The nearer one is on top if it is another surface.
  vec2 pick(vec2 uv) {
    if (!raster) return uv;
    vec4 a = Texel(ids, uv), b = Texel(ids, uv + vec2(stepUV.x*0.5, 0.0));
    if (b.a < 0.5) return uv;
    if (a.a < 0.5 || dot(a.gb - b.gb, vec2(256.0,1.0)*255.0) > 25.0) return uv + vec2(stepUV.x*0.5, 0.0);
    return uv;
  }
  bool outside(vec2 uv) { return uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0; }

  // Past the picture lies the clear plane, and also where nothing was drawn.
  // Up to three missing pixels are only a crack between polygons.
  bool edge(vec3 p, vec2 at, vec2 way) {
    if (outside(at + way)) return quantize;
    vec4 q = Texel(ids, pick(at + way));
    for (float i = 2.0; i < 5.0; i++) {
      if (!quantize || q.a > 0.5) break;
      if (outside(at + way*i)) return true;
      q = Texel(ids, pick(at + way*i));
    }
    if (quantize && q.a < 0.5) return true;
    return p.r != q.r && (p.g < q.g || (p.g == q.g && p.b < q.b));
  }
  vec4 shown(Image tex, vec2 uv) {
    return outside(uv) ? vec4(0.0) : Texel(tex, uv);
  }
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec2 at = raster ? (floor(uv / stepUV) + 0.25) * stepUV : uv;
    uv = pick(at);
    if (dark && Texel(fog, uv).r > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 p = Texel(ids, uv).rgb;
    vec2 dx = vec2(stepUV.x, 0.0);
    vec2 dy = vec2(0.0, stepUV.y);
    if (p.r > 0.0 && (edge(p, at, -dx) || edge(p, at, dx) || edge(p, at, -dy) || edge(p, at, dy))) {
      float id = floor(p.r * 255.0 + 0.5) - 1.0;
      vec3 rgb = id < 8.0 ? ink[0] : id < 16.0 ? ink[1] : id < 24.0 ? ink[2] :
                 id < 32.0 ? ink[3] : vec3(4.0);
      vec2 from = at + (edge(p, at, -dx) ? -dx : edge(p, at, dx) ? dx : edge(p, at, -dy) ? -dy : dy);
      if (!outside(from)) from = pick(from);
      vec4 below = shown(tex, from);
      if (quantize) {
        // A marked pixel covers 17 of 32 parts of what lies behind it.
        rgb = fogged(six(rgb), uv);
        if (below.a > 0.0)
          rgb = floor((rgb*17.0 + fogged(six(floor(below.rgb * (255.0/8.0) + 0.02)), from)*15.0) / 32.0);
        return vec4(floor(rgb*0.5) * (8.0/255.0), 1.0);
      }
      return vec4((rgb * (8.0/255.0) + below.rgb) * 0.5, 1.0);
    }
    vec4 result = Texel(tex, uv);
    // Ground polygons that share an edge but not its corners can leave one
    // pixel undrawn. Take it from beside or above, if both sides are there.
    if (result.a == 0.0) {
      vec2 wx = raster ? dx : dx*0.5, wy = raster ? dy : dy*0.5;
      vec4 left = shown(tex, uv-wx), above = shown(tex, uv-wy);
      if (left.a > 0.0 && shown(tex, uv+wx).a > 0.0) result = left;
      else if (above.a > 0.0 && shown(tex, uv+wy).a > 0.0) result = above;
    }
    if (quantize) result.rgb = floor(fogged(six(floor(result.rgb * (255.0/8.0) + 0.02)), uv)*0.5) * (8.0/255.0);
    return result;
  }
]]

-- The two passes share the color and polygon textures. Rebind the outline
-- shader when switching resolution without rebuilding any model or program.
function Shading.targets(g, edges, dpi, width, height)
  width, height = width or 512, height or 384
  -- Keep the fractional bits until after shadows and glass have blended.
  local wide = g.getSupported().multicanvasformats and g.getCanvasFormats().rgba16f
  local colors = g.newCanvas(width,height,{dpiscale=dpi,format=wide and "rgba16f" or "rgba8"})
  local ids = g.newCanvas(width,height,{dpiscale=dpi})
  local fog = g.newCanvas(width,height,{dpiscale=dpi})
  colors:setFilter("nearest","nearest")
  ids:setFilter("nearest","nearest")
  fog:setFilter("nearest","nearest")
  edges:send("ids", ids)
  edges:send("stepUV", {2/(width*dpi),2/(height*dpi)})
  edges:send("fog", fog)
  return {colors, ids, depth=true}, {colors, ids, fog, depth=true}
end

function Shading.new(g, projection, dpi, width, height)
  local multi = g.getSystemLimits and g.getSystemLimits().multicanvas >= 3
  local program = g.newShader(vertex .. projection .. pixel .. (multi and multiple or single))
  if not multi then return program end
  local edges = g.newShader(outline)
  local targets, foggy = Shading.targets(g, edges, dpi or 1, width, height)
  return program, targets, edges, foggy
end

local function releaseTargets(scene)
  if not scene.targets then return end
  -- The fog pass owns all three textures, including the two shared ones.
  for _, canvas in ipairs(scene.foggy) do canvas:release() end
  if scene.layer then scene.layer:release() end
  scene.targets, scene.foggy, scene.layer, scene.depth = nil, nil, nil, nil
end

-- A window can resize in the middle of a film. Keep the programs, models
-- and animation state, and replace only the resolution-dependent textures.
function Shading.prepare(g, scene, projection, game, layered)
  local dpi = game and game.modelDpi or 1
  local depth = game and game.depth
  local width, height = game and game.width or 512, game and game.height or 384
  if scene.shader and scene.modelDpi == dpi and scene.depth == depth
    and scene.spanX == width and scene.spanY == height then return end
  if not scene.shader then
    scene.shader, scene.targets, scene.edges, scene.foggy = Shading.new(g, projection, dpi, width, height)
  elseif scene.edges then
    releaseTargets(scene)
    scene.targets, scene.foggy = Shading.targets(g, scene.edges, dpi, width, height)
  end
  if scene.targets and depth then
    -- The game owns depth. Translucent layers reuse the opaque pass's depth.
    scene.targets.depth, scene.targets.depthstencil = nil, depth
    scene.foggy.depth, scene.foggy.depthstencil = nil, depth
    if layered then
      scene.layer = g.newCanvas(512,384,{dpiscale=dpi})
      scene.layer:setFilter("nearest","nearest")
    end
  end
  scene.modelDpi, scene.depth, scene.spanX, scene.spanY = dpi, depth, width, height
end

function Shading.release(scene)
  if scene.shader then scene.shader:release() end
  if scene.edges then scene.edges:release() end
  releaseTargets(scene)
  scene.shader, scene.edges, scene.modelDpi = nil, nil, nil
end

-- src/field/weather_manager.c:1545. mist has the table, or is nil.
local function send(edges, mist)
  edges:send("mist", mist ~= nil)
  if not mist then return end
  local values = {mist[0]}
  for i = 0, 31 do values[i + 2] = mist[i] end
  values[34] = mist[31]
  edges:send("mistTable", unpack(values))
  local color = {}
  for i, c in ipairs(mist.color) do color[i] = c > 0 and c * 2 + 1 or 0 end
  edges:send("mistColor", color)
  edges:send("mistRange", {mist.offset, mist.step})
end

-- AreaDataManager_Load and the special edge color table in Violet Gym.
local gray, black = {4,4,4}, {0,0,0}
local gym = {black, {9,9,9}, {16,11,4}, {20,28,31}}
function Shading.finish(g, edges, colors, kind, map, dark, ink, mist, raster, depth, width, height)
  edges:send("quantize", kind~=nil)
  edges:send("dark", dark or false)
  edges:send("raster", raster or false)
  send(edges, mist)
  edges:send("tilted", depth ~= nil)
  if depth then
    edges:send("tiltLens", {depth.toNear, depth.toFar, depth.toDistance})
    edges:send("ownLens", {depth.near, depth.far, depth.distance})
  end
  if ink then edges:send("ink", unpack(ink))
  elseif map==135 then edges:send("ink", unpack(gym))
  else edges:send("ink", kind==0 and black or gray, gray, gray, gray) end
  g.push("all")
  g.setColor(1,1,1,1)
  g.setBlendMode("alpha","premultiplied")
  g.setShader(edges)
  g.draw(colors, (512 - (width or 512)) / 2, (384 - (height or 384)) / 2)
  g.pop()
end

function Shading.material(mat, _, p, r)
  local function rgb(offset)
    local v = r.u16(p+offset)
    return {v%32, math.floor(v/32)%32, math.floor(v/1024)%32}
  end
  mat.diffuse, mat.ambient = rgb(4), rgb(6)
  mat.specular, mat.emission = rgb(8), rgb(10)
  mat.fog = r.u8(p+13) >= 128
end

-- Globals change at an area or clock boundary. Indoor meshes keep their
-- own material colors. Actors use the active area material in both cases.
local identityUV, straight = {1,1,0,0}, {0,0}
function Shading.bind(program, entry, kind, edges)
  program:send("fieldColors", entry ~= nil)
  program:send("fieldSkew", straight)
  local lastMaterial, lastMask, lastId, lastPass, lastUV, lastFog
  local lastSkew = straight
  if entry then
    local lights = entry.lights
    program:send("lightDir", lights[1].dir, lights[2].dir, lights[3].dir, lights[4].dir)
    program:send("lightRGB", lights[1].color, lights[2].color, lights[3].color, lights[4].color)
  end
  -- foggy is for sprites. They stand clear of the fog without it.
  return function(part, blended, split, foggy, share)
    local uv = part and (part.fieldUV or part.ownUV) or identityUV
    if uv ~= lastUV then
      program:send("fieldUV", uv)
      lastUV = uv
      local skew = uv.skew or straight
      if skew ~= lastSkew then
        program:send("fieldSkew", skew)
        lastSkew = skew
      end
    end
    local pass = split and (blended and -1 or 1) or 0
    if pass~=lastPass then
      program:send("alphaPass", pass)
      lastPass=pass
    end
    local id = part and not blended and (share or 0) == 0 and part.polygonId and part.polygonId+1 or 0
    if edges and id~=lastId then
      program:send("polygon", id)
      lastId=id
    end
    local fog = not part and (foggy and 1 or 0) or part.fog and 1 or -1
    if edges and fog~=lastFog then
      program:send("fog", fog)
      lastFog=fog
    end
    local mask = entry and (part and part.lights or 1) or 0
    if mask~=lastMask then
      program:send("lightMask", mask)
      program:send("lightOn", mask%2, math.floor(mask/2)%2, math.floor(mask/4)%2, math.floor(mask/8)%2)
      lastMask=mask
    end
    if mask>0 then
      local mat = kind==0 and part or entry
      if mat~=lastMaterial then
        program:send("material", mat.diffuse, mat.ambient, mat.specular, mat.emission)
        lastMaterial=mat
      end
    end
  end
end

return Shading
