-- The DS lights vertices, then modulates the texture. Edge marking uses
-- the visible polygon ID and depth, so a seam within one roof stays clean.
local Shading = {}

local vertex = [[
  #ifdef VERTEX
  attribute vec3 SurfaceNormal;
  uniform vec3 lightDir[4];
  uniform vec3 lightRGB[4];
  uniform vec3 material[4]; // diffuse, ambient, specular, emission (RGB5)
  uniform float lightMask;
  uniform float lightOn[4];
  uniform bool exactLight;
  varying vec3 illumination;

  vec3 shadeExact(vec3 n, vec3 eye) {
    vec3 rgb = material[3];
    for (int i=0; i<4; i++) {
      if (lightOn[i] > 0.5) {
        float diffuse = -dot(n, lightDir[i]);
        float shine = 0.0;
        if (diffuse > 0.0) {
          float facing = diffuse + dot(n, eye);
          shine = clamp(facing*facing / (1.0 - dot(lightDir[i], eye)) - 1.0, 0.0, 1.0);
        }
        rgb += lightRGB[i] * (material[0]*max(diffuse, 0.0) + material[1] + material[2]*shine) / 32.0;
      }
    }
    return min(floor(rgb + 0.001), vec3(31.0)) + 1.0;
  }

  vec3 shade(vec3 n, vec3 eye) {
    if (exactLight) return shadeExact(n, eye);
    vec3 rgb = material[3];
    for (int i=0; i<4; i++) {
      if (lightOn[i] > 0.5) {
        float diffuse = max(0.0, -dot(n, lightDir[i]));
        float h = max(0.0, dot(n, (eye - lightDir[i]) * 0.5));
        float specular = h*h;
        // The three GX terms truncate independently before accumulation.
        rgb += floor(lightRGB[i] * material[1] / 32.0)
             + floor(lightRGB[i] * diffuse * material[0] / 32.0)
             + floor(lightRGB[i] * specular * material[2] / 32.0);
      }
    }
    // Keep the saturation bit until modulation. Full brightness is 32/32.
    return min(rgb, vec3(32.0));
  }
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
  vec4 fieldPixel(vec4 color, Image tex, highp vec2 uv) {
    vec4 pixel = Texel(tex, uv * fieldUV.xy + uv.yx * fieldSkew + fieldUV.zw) * color;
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
      pixel.rgb = max(vec3(0.0),floor(((texel+1.0)*illumination-0.25)/32.0)) * (8.0 / 255.0);
      pixel.a = (floor(pixel.a * 31.0 + 0.5) + 1.0) / 32.0;
    }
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
  uniform bool smoothed;
  uniform Image fog;
  uniform bool mist;
  uniform float mistTable[34]; // the first and last entries stand twice
  uniform vec3 mistColor;
  uniform highp vec2 mistRange; // offset and step of the 15-bit depth

  // The fog unit works on six-bit channels.
  vec4 fogged(vec4 rgba, vec2 uv) {
    if (!mist || Texel(fog, uv).r < 0.5) return rgba;
    highp vec2 z = floor(Texel(ids, uv).gb * 255.0 + 0.5);
    highp float at = clamp((floor((z.x*256.0 + z.y) / 2.0) - mistRange.x) / mistRange.y, 0.0, 32.0);
    float density = mistTable[33];
    for (int i = 0; i < 32; i++)
      if (int(at) == i) density = mix(mistTable[i], mistTable[i+1], at - float(i));
    density = floor(density);
    if (density >= 127.0) density = 128.0;
    vec3 five = floor(rgba.rgb * (255.0/8.0) + 0.02);
    vec3 six = five * 2.0 + step(vec3(0.5), five);
    six = floor((mistColor * density + six * (128.0 - density)) / 128.0);
    return vec4(floor(six * 0.5) * (8.0/255.0), rgba.a);
  }

  bool edge(vec3 p, vec2 uv) {
    vec3 q = Texel(ids, uv).rgb;
    return p.r != q.r && (p.g < q.g || (p.g == q.g && p.b < q.b));
  }
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    if (dark && Texel(fog, uv).r > 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 p = Texel(ids, uv).rgb;
    vec2 dx = vec2(stepUV.x, 0.0);
    vec2 dy = vec2(0.0, stepUV.y);
    if (p.r > 0.0 && (edge(p, uv-dx) || edge(p, uv+dx) || edge(p, uv-dy) || edge(p, uv+dy))) {
      float id = floor(p.r * 255.0 + 0.5) - 1.0;
      vec3 rgb = id < 8.0 ? ink[0] : id < 16.0 ? ink[1] : id < 24.0 ? ink[2] :
                 id < 32.0 ? ink[3] : vec3(4.0);
      rgb *= 8.0 / 255.0;
      if (smoothed) {
        vec2 from = edge(p, uv-dx) ? uv-dx : edge(p, uv+dx) ? uv+dx : edge(p, uv-dy) ? uv-dy : uv+dy;
        rgb = (rgb + Texel(tex, from).rgb) * 0.5;
      }
      return fogged(vec4(rgb, 1.0), uv);
    }
    vec4 result = Texel(tex, uv);
    // Ground polygons that share an edge but not its corners can leave one
    // pixel undrawn. Take it from beside or above, if both sides are there.
    if (result.a == 0.0) {
      vec4 left = Texel(tex, uv-dx*0.5), above = Texel(tex, uv-dy*0.5);
      if (left.a > 0.0 && Texel(tex, uv+dx*0.5).a > 0.0) result = left;
      else if (above.a > 0.0 && Texel(tex, uv+dy*0.5).a > 0.0) result = above;
    }
    if (quantize) result.rgb = floor(result.rgb * (255.0/8.0) + 0.02) * (8.0/255.0);
    return fogged(result, uv);
  }
]]

function Shading.new(g, projection)
  local multi = g.getSystemLimits and g.getSystemLimits().multicanvas >= 3
  local program = g.newShader(vertex .. projection .. pixel .. (multi and multiple or single))
  if not multi then return program end
  -- Keep the fractional bits until after shadows and glass have blended.
  local wide = g.getSupported().multicanvasformats and g.getCanvasFormats().rgba16f
  local colors = g.newCanvas(512,384,{dpiscale=1,format=wide and "rgba16f" or "rgba8"})
  local ids = g.newCanvas(512,384,{dpiscale=1})
  colors:setFilter("nearest","nearest")
  ids:setFilter("nearest","nearest")
  local edges = g.newShader(outline)
  edges:send("ids", ids)
  edges:send("stepUV", {1/256,1/192})
  local fog = g.newCanvas(512,384,{dpiscale=1})
  fog:setFilter("nearest","nearest")
  edges:send("fog", fog)
  return program, {colors, ids, depth=true}, edges, {colors, ids, fog, depth=true}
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
function Shading.finish(g, edges, colors, kind, map, dark, smooth, ink, mist)
  edges:send("smoothed", smooth or false)
  edges:send("quantize", kind~=nil)
  edges:send("dark", dark or false)
  send(edges, mist)
  if ink then edges:send("ink", unpack(ink))
  elseif map==135 then edges:send("ink", unpack(gym))
  else edges:send("ink", kind==0 and black or gray, gray, gray, gray) end
  g.push("all")
  g.setColor(1,1,1,1)
  g.setBlendMode("alpha","premultiplied")
  g.setShader(edges)
  g.draw(colors)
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
  program:send("exactLight", entry~=nil and entry.exact or false)
  local lastMaterial, lastMask, lastId, lastPass, lastUV, lastFog
  local lastSkew = straight
  if entry then
    local lights = entry.lights
    program:send("lightDir", lights[1].dir, lights[2].dir, lights[3].dir, lights[4].dir)
    program:send("lightRGB", lights[1].color, lights[2].color, lights[3].color, lights[4].color)
  end
  -- foggy is for sprites. They stand clear of the fog without it.
  return function(part, blended, split, foggy)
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
    local id = part and not blended and part.polygonId and part.polygonId+1 or 0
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
