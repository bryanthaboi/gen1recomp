-- One content mod for both DS games, and what it has to change.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.content=c
  out.vanilla={ember=c.moves:get("EMBER"),cyndaquil=c.pokemon:get("CYNDAQUIL"),potion=c.items:get("POTION")}
  out.results={}
  local function try(name,...) out.results[name]={...} end
  try("tackle",c.moves:patch("TACKLE",{name="Nudge",power=1,accuracy=100,pp=20}))
  try("ember",c.moves:patch("EMBER",{type="WATER",category="physical",secondaryChance=100}))
  try("scratch",c.moves:patch("SCRATCH",{effect="BURN_SIDE_EFFECT1",secondaryChance=100}))
  try("cyndaquil",c.pokemon:patch("CYNDAQUIL",{name="Hedgehog",types={"WATER"},baseStats={hp=200},catchRate=3,
    learnset={__append={{level=7,move="SURF"}}},evolutions={{method="LEVEL",species="PIKACHU",level=8}},
    tmhm={__append={"SURF"}},eggMoves={"SPLASH"},itemCommon="POTION",spriteFront="mods/probe/front.png"}))
  try("again",c.pokemon:patch("CYNDAQUIL",{baseStats={attack=201}}))
  try("potion",c.items:patch("POTION",{name="Juice",price=50}))
  try("noop",c.pokemon:patch("BULBASAUR",{}))
  try("register",c.moves:register("HYPER_NUDGE",{name="Hyper Nudge",type="NORMAL",power=1,accuracy=100,pp=1}))
  try("remove",c.items:remove("POTION"))
  try("effect",c.moves:patch("TACKLE",{effect="NOT_AN_EFFECT"}))
  try("index",c.moves:patch("TACKLE",{index=2}))
  try("machine",c.pokemon:patch("CYNDAQUIL",{tmhm={"SPLASH"}}))
  out.bad={pcall(function() return c.moves:patch("TACKLE",{power=256}) end)}
  out.typo={pcall(function() return c.moves:patch("TACKLE",{power="1"}) end)}
]]

function Support.write(version)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Content","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",Support.entry)
end

function Support.check(T,game)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod loads")
  T.eq(table.concat(game.mods.errors,"; "),"","without errors")
  local r,v,c=probe.results,probe.vanilla,probe.content
  T.eq(v.ember.type,"FIRE","the cartridge's move")
  T.eq(v.ember.category,"special","and its category")
  T.eq(v.ember.effect,"BURN_SIDE_EFFECT1","and its effect")
  T.eq(v.ember.secondaryChance,10,"with its chance")
  T.eq(v.cyndaquil.evolutions[1].species,"QUILAVA","the cartridge's evolution")
  T.eq(v.cyndaquil.baseStats.special,60,"special is Sp. Atk")
  T.eq(r.tackle[1].power,1,"a patch returns the record")
  T.eq(r.again[1].baseStats.hp,200,"patches stack")
  T.eq(r.again[1].baseStats.attack,201,"in order")
  for _,name in ipairs({"register","remove","effect","index","machine"}) do
    T.check(r[name][1]==nil and tostring(r[name][2]):find("^unsupported: "),name.." is refused: "..tostring(r[name][2]))
  end
  T.eq(probe.bad[1],false,"a power that doesn't fit is an error")
  T.eq(probe.typo[1],false,"and so is text")
  T.eq(c.moves:get("TACKLE").name,"Nudge","the merged record")
  T.eq(c.moves:get("TACKLE").id,"TACKLE","keeps its ID")
  T.eq(c.pokemon:has("MISSINGNO"),false,"an unknown ID")
  local n=0
  for id,row in c.moves:each() do n=n+1 assert(row.id==id) end
  T.check(n>400,"each lists the moves")
  local ok,why=pcall(function() return c.moves:patch("TACKLE",{power=2}) end)
  T.check(not ok and tostring(why):find("frozen"),"content is frozen after the load")
  return probe
end

-- Every field of every record, written back as it was read, leaves its bytes.
function Support.roundtrip(T,cart,game,generation)
  local DSContent=require("src.mods.DSContent")
  local data={}
  local context=DSContent.bind(data,game,generation)
  for _,name in ipairs({"pokemon","moves","items"}) do
    local codec,target,wrong=context:codec()[name],data[DSContent.NAMES[name]],{}
    local listed=DSContent.fields(name,generation)
    for _,key in ipairs(codec.order) do T.check(listed[key],name.."."..key.." is listed") end
    for _,id in ipairs(DSContent.ids(name)(target)) do
      local record=DSContent.at(name)(target,id)
      local draft=record and context:draft()
      local number=draft and draft:number(DSContent.KINDS[name],id)
      for _,key in ipairs(draft and codec.order or {}) do
        -- An effect brings its usual chance along.
        if record[key]~=nil and key~="effect" and not (key=="secondaryChance" and record[key]==0) then
          codec.write[key](draft,number,record[key],record,record)
          for path,rows in pairs(draft.members) do
            for index,bytes in pairs(rows) do
              if bytes~=cart:member(path,index) then wrong[#wrong+1]=id.."."..key end
            end
            draft.members[path]=nil
          end
        end
      end
    end
    T.eq(table.concat(wrong," "),Support.unsorted and name=="pokemon" and Support.unsorted or "",name.." go back as they came")
  end
end

return Support
