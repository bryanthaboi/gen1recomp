-- A mod for both DS games that changes how moves look.
local DSContent=require("src.mods.DSContent")
local Support={}

local entry=[[
  local mod=...
  local out,anims=mod.exports,mod.content.battle_anims
  out.supports=mod:supports("content","battle_anims")
  assert(anims:register("GROWL",{base="LEER"}))
  local function try(id,change) return tostring(select(2,pcall(function() return assert(anims:patch(id,change)) end))) end
  out.refused={base=try("POUND",{base="NOTHING"}),move=try("NOTHING",{base="POUND"})}
  if not NATIVE then out.refused.seq=try("POUND",{seq={{op=4}}}) end
  if NATIVE then
    out.refused.seq=try("POUND",{seq={{op=200}}})
    out.refused.args=try("POUND",{seq={{op=0},{op=4}}})
    out.refused.ends=try("POUND",{seq={{op=1}}})
    out.pound=anims:get("POUND").seq
    assert(anims:patch("TACKLE",{seq={{op=0,args={12}},{op=5,args={1500}},{op=4}}}))
  end
]]

function Support.write(version,native)
  love.filesystem.write("mods/probe/manifest.json",([[{"id":"probe","name":"Animations","version":"1.0",
    "api":3,"games":["%s"],"entry":"main.lua"}]]):format(version))
  love.filesystem.write("mods/probe/main.lua",(entry:gsub("NATIVE",tostring(native))))
end

function Support.check(T,game,refused)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod did not load")
  T.eq(probe.supports,true,"supported")
  for name,why in pairs(refused) do
    T.check(probe.refused[name]:find(why,1,true),name..": "..probe.refused[name])
  end
  return probe
end

-- Writing every animation back as it was read gives the same bytes.
function Support.roundtrip(T,cart)
  local context=DSContent.bind({},{cart=cart},4)
  context.codecs=require("src.mods.gen4.Content")
  local codec,different=context.codecs.battle_anims,{}
  for number=1,codec.count do
    local draft=context:draft()
    codec.write.seq(draft,number,codec.read(context,number).seq)
    if draft.members["a/0/1/0"][number]~=cart:member("a/0/1/0",number) then different[#different+1]=number end
  end
  T.same(different,{},"every animation stays the same")
end

return Support
