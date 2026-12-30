-- A mod for both DS games that changes the people, signs and warps of a map.
local DSContent=require("src.mods.DSContent")
local Support={}

local entry=[[
  local mod=...
  local out,maps=mod.exports,mod.content.maps
  out.world,out.heard,out.supports=mod.world,{},mod:supports("content","maps")
  local row=maps:get("MAP")
  out.before={objects=#row.objects,signs=#row.signs,warps=#row.warps}
  local function try(change) return tostring(select(2,pcall(function() return assert(maps:patch("MAP",change)) end))) end
  local first=row.objects[1].id
  out.refused={
    script=try({objects={__append={{id=first,x=1,y=1,sprite=2}}}}),
    sprite=try({objects={__append={{id=90,x=1,y=1}}}}),
    dest=try({warps={__append={{x=1,y=1,destMap="NOWHERE",destWarp=0}}}}),
    place=try({warps={__append={{id=0,x=1,y=1,destMap="MAP",destWarp=0}}}}),
    field=try({objects={__append={{id=90,x=1,y=1,sprite=2,hat=1}}}}),
    blocks=try({blocks={1}}),
    new=tostring(select(2,pcall(function() return assert(maps:register("NEW_PLACE",{objects={}})) end))),
  }
  row.objects[1].x,row.objects[1].facing=NEWX,"left"
  row.warps[1].destMap,row.warps[1].destWarp="OTHER",1
  assert(maps:patch("MAP",{objects=row.objects,warps=row.warps,weather=3}))
  assert(maps:patch("MAP",{
    objects={__append={{id=90,x=PX,y=PY,sprite=SPRITE,facing="up"},{id=91,x=QX,y=PY,sprite=SPRITE}}},
    signs={__append={{x=SX,y=SY,script=0}}},
    warps={__append={{x=PX,y=PY,destMap="MAP",destWarp=0}}}}))
  local landmarks=mod.content.landmarks
  out.place=landmarks:get("PLACE")
  assert(landmarks:patch("PLACE",{name="Mod Cove"}))
  out.moved=tostring(select(2,pcall(function() return assert(landmarks:patch("PLACE",{x=4})) end)))
  mod.content.map_scripts:register("MAP",{talk={
    ["90"]=function() out.heard[#out.heard+1]="person" end,
    ["sign:SX,SY"]=function() out.heard[#out.heard+1]="sign" end}})
]]

function Support.write(version,values)
  love.filesystem.write("mods/probe/manifest.json",([[{"id":"probe","name":"Maps","version":"1.0",
    "api":3,"games":["%s"],"entry":"main.lua"}]]):format(version))
  local text=entry
  for _,key in ipairs({"PLACE","MAP","OTHER","NEWX","PX","QX","PY","SX","SY","SPRITE"}) do text=text:gsub(key,tostring(values[key])) end
  love.filesystem.write("mods/probe/main.lua",text)
end

-- Writing every map back as it was read gives the same bytes.
function Support.roundtrip(T,cart,generation)
  local context=DSContent.bind({},{cart=cart},generation)
  context.codecs=require("src.mods.gen"..generation..".Content")
  local codec,count,different=context.codecs.maps,0,{}
  for _,id in ipairs(codec.ids(context)) do
    local map,draft=codec.number(context,id),context:draft()
    local row=codec.read(context,map)
    count=count+#row.objects
    for _,name in ipairs({"objects","signs","warps"}) do codec.write[name](draft,map,row[name]) end
    for path,members in pairs(draft.members) do
      for index,bytes in pairs(members) do
        if bytes~=cart:member(path,index) then different[#different+1]=id end
      end
    end
  end
  T.check(count>2000,"people on the maps: "..count)
  T.same(different,{},"every map stays the same")
end

-- view: person(id), sign(x,y), warp(index), weather(), talk(x,y) from below, counts()
function Support.check(T,game,view,values)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod did not load")
  T.eq(probe.supports,true,"supported")
  for name,why in pairs({script="used twice",sprite="sprite is required",dest="unknown map NOWHERE",
    place="its place in the list",field="hat",blocks="blocks",new="no room for new maps"}) do
    local said=probe.refused[name]
    T.check(said:find(why,1,true),name..": "..said)
  end
  local first=view.person(values.first)
  T.eq(first.x..first.dir,values.NEWX.."left","a person moved")
  local own=view.person(90)
  T.same({own.x,own.z or own.y,own.dir},{values.PX,values.PY,"up"},"a new person")
  T.same(view.counts(),{probe.before.objects+2,probe.before.warps+1},"nobody else came or went")
  local warp,new=view.warp(1),view.warp(probe.before.warps+1)
  T.same(warp,{values.other,1},"a warp that leads elsewhere")
  T.same(new,{values.map,0},"a new warp")
  T.eq(view.weather(),3,"the weather")
  T.same(probe.place,{index=values.place,name=values.name},"a place on the map")
  T.eq(view.place(),"Mod Cove","has another name")
  T.check(probe.moved:find("landmarks.x",1,true),"and stays where it is: "..probe.moved)
  view.talk(values.PX,values.PY)
  T.same(probe.heard,{"person"},"the new person has a script of the mod")
  view.talk(values.QX,values.PY)
  T.same(probe.heard,{"person"},"one without a script says nothing")
  T.check(view.free(),"and the player can go on")
  view.talk(values.SX,values.SY)
  T.same(probe.heard,{"person","sign"},"so has the new sign")
end

return Support
