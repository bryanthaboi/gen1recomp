-- One mod for both DS games: its own Balls, item effects and evolution methods.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.content,out.results,out.used,out.asked=c,{}, {}, {}
  local function try(name,fn,...) out.results[name]={pcall(fn,...)} end
  try("ball",c.balls.register,c.balls,"GREAT_BALL",{multiplier=255})
  try("sure",c.balls.register,c.balls,"ULTRA_BALL",{autoCatch=true})
  try("notball",c.balls.register,c.balls,"POTION",{multiplier=10})
  try("early",c.items.patch,c.items,"NUGGET",{effect="MOD_TONIC"})
  c.item_effects:register("MOD_TONIC",{needsTarget=true,use=function(ctx)
    out.used[#out.used+1]=ctx
    if out.fail then error("spilled") end
    if out.answer then return out.answer end
    ctx.target.hp=ctx.target.hp-1
    return "consumed",{"It tastes odd."}
  end})
  c.item_effects:register("MOD_HORN",{use=function(ctx) out.used[#out.used+1]=ctx return "kept",{"Toot!"} end})
  c.item_effects:register("MOD_MAP",{battle=false,use=function() return "kept",{"North."} end})
  c.item_effects:register("MOD_WAR",{field=false,use=function() return "consumed",{"Charge!"} end})
  try("tonic",c.items.patch,c.items,"NUGGET",{effect="MOD_TONIC"})
  try("horn",c.items.patch,c.items,"PEARL",{effect="MOD_HORN"})
  try("map",c.items.patch,c.items,"STARDUST",{effect="MOD_MAP"})
  try("war",c.items.patch,c.items,"BIG_PEARL",{effect="MOD_WAR"})
  try("unknownMethod",c.pokemon.patch,c.pokemon,"RATTATA",{evolutions={{method="MOD_FULL",species="MEW"}}})
  out.level=c.evolution_methods:get("EVO_LEVEL")
  c.evolution_methods:register("MOD_FULL",{check=function(game,mon,row,trigger)
    out.asked[#out.asked+1]={game=game,mon=mon,row=row,trigger=trigger}
    return trigger.kind=="levelup" and out.full==true
  end})
  c.evolution_methods:register("MOD_RUB",{check=function(_,_,row,trigger)
    return trigger.kind=="item" and trigger.item==row.item
  end})
  try("method",c.pokemon.patch,c.pokemon,"RATTATA",{evolutions={{method="MOD_FULL",species="MEW",level=7},
    {method="MOD_RUB",species="PIKACHU",item="NUGGET"}}})
  try("two",c.pokemon.patch,c.pokemon,"PIDGEY",{evolutions={{method="MOD_FULL",species="MEW",level=7,item="NUGGET"}}})
  c.evolution_methods:override("EVO_TRADE",{check=function(_,_,_,trigger) return trigger.kind=="levelup" end})
  mod.events:on("pokemon.evolved",function(ev) out.evolved=ev end)
]]

function Support.write(version)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Mechanics","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",Support.entry)
end

function Support.check(T,game)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod loads")
  T.eq(table.concat(game.mods.errors,"; "),"","without errors")
  local r,c=probe.results,probe.content
  local function refused(name)
    local row=r[name]
    return row[1]==false or row[2]==nil and row[3]~=nil
  end
  for _,name in ipairs({"notball","early","unknownMethod","two"}) do
    T.check(refused(name),name.." is refused: "..tostring(r[name][3] or r[name][2]))
  end
  for _,name in ipairs({"ball","sure","tonic","horn","map","war","method"}) do
    T.check(not refused(name),name.." is taken: "..tostring(r[name][3] or r[name][2]))
  end
  T.eq(c.items:get("NUGGET").effect,"MOD_TONIC","an item reads its effect back")
  T.eq(c.items:get("POTION").effect,nil,"others have none")
  local rows=c.pokemon:get("RATTATA").evolutions
  T.same({rows[1].method,rows[1].level,rows[1].species,rows[2].method,rows[2].item},
    {"MOD_FULL",7,"MEW","MOD_RUB","NUGGET"},"a species reads its methods back")
  T.eq(type(probe.level and probe.level.check),"function","the cartridge's methods are there")
  return probe
end

return Support
