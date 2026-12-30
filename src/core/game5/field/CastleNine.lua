-- Castle entry, member 556 e3. Overlay 203 selects scene 9 (Black,
-- Reshiram, +0x3ed0) or scene 10 (White, Zekrom, +0x3ee4).
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local CastleNine = {}
local frames = 1361

-- Ticks are camera samples. Keep simultaneous voices, including
-- zero-volume entries, in the order supplied by the sequence.
local function effect(tick,id,volume,pitch)
  return {tick=tick,id=id,gain=(volume or 127)/127,pitch=2^((pitch or 0)/768)}
end

local function decode(cart,id)
  local white=id==10 or id==nil and cart.version=="white"
  local function file(member)
    local data = cart:member("a/1/6/0",member)
    assert(Binary.reader(data).u32(8)==#data)
    return data
  end
  local camera = Binary.reader(cart:member("a/1/6/0",white and 170 or 157))
  assert(camera.size==8+frames*24 and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function track(member,read)
    local animation = read(file(member))
    assert(animation.frames==frames)
    return animation
  end
  local function object(modelId,joint,pattern,color,uv)
    local model = Model.new(file(modelId))
    local joints = track(joint,Joints.new)
    assert(model.count==joints.count and #model:skin()>0)
    return {model=model,meshes={},joints=joints,
      pattern=track(pattern,Materials.texturePattern),
      color=color and track(color,Materials.colorAnimation),
      uv=uv and track(uv,Materials.textureAnimation)}
  end
  if white then
    return {
      camera=camera,frames=frames,
      objects={object(159,158,160),object(163,161,164,162),object(167,165,169,166,168)},
      music=1106,fadeMusic={1310,50},
      brightness={
        {220,50,0,12},{271,59,12,0},{510,15,0,8},{545,25,8,0},
        {826,1,0,12},{827,2,12,0},{1159,15,0,-16},{1179,15,-16,0},{1310,50,0,-16},
      },
      cues={
        effect(42,1978,40),effect(135,1977,80),effect(263,1895),
        effect(382,1979),effect(430,1979),effect(495,1979),
        effect(525,1981),effect(616,1980),effect(616,1980),
        effect(746,1985),effect(827,1885),effect(827,2006,115),
        effect(840,1514),effect(1080,1590,100),
      },
    }
  end
  return {
    camera=camera,frames=frames,
    objects={object(146,145,147),object(150,148,151,149),object(154,152,156,153,155)},
    music=1105,fadeMusic={1310,50},
    brightness={
      {510,15,0,8},{545,25,8,0},
      {1159,15,0,-16},{1179,15,-16,0},{1310,50,0,-16},
    },
    cues={
      effect(42,1978,40),effect(135,1977,80),effect(270,1895),
      effect(382,1979),effect(390,1376,0),effect(430,1979),effect(495,1979),
      effect(525,1981),effect(589,1426),effect(601,1426,127,-500),
      effect(616,1980),effect(616,1980),effect(746,1982,117),
      effect(827,1895,100),effect(832,1885,127,-1000),effect(832,1885,127,-1000),
      effect(837,1895),effect(853,1885,127,-1000),effect(876,1983),
      effect(1080,1907),effect(1114,1376,0),effect(1114,1376,0),
    },
  }
end

function CastleNine.load(cart,id)
  local ok,scene = pcall(decode,cart,id)
  if ok then return scene end
  return nil,cart and cart.version=="white"
    and "Missing or damaged castle scene data. Please re-import White."
    or "Missing or damaged castle scene data. Please re-import Black."
end

return CastleNine
