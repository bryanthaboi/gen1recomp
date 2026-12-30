-- One content mod for both DS games, and what it has to change.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.zone,out.trainer=ZONE,"TRAINER"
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
  local zone,trainer=out.zone,out.trainer
  out.before={trainer=c.trainers:get(trainer),wild=c.encounters:get(zone)}
  local slots=out.before.wild.grass.slots
  slots[1]={species="PIKACHU",level=9}
  try("wild",c.encounters:patch(zone,{grass={rate=77,slots=slots}}))
  try("trainer",c.trainers:patch(trainer,{name="Probe",baseMoney=99,
    parties={{{species="MAGIKARP",level=6},{species="PIKACHU",level=12,item="POTION",moves={"SURF"}}}}}))
  try("short",c.encounters:patch(zone,{grass={slots={slots[1]}}}))
  try("two",c.trainers:patch(trainer,{parties={{{species="MAGIKARP",level=6}},{{species="MAGIKARP",level=6}}}}))
  out.empty={pcall(function() return c.trainers:patch(trainer,{parties={{}}}) end)}
  out.before.chart=c.type_chart:get("FIRE>WATER")
  out.before.neutral=c.type_chart:get("BUG>PSYCHIC_TYPE")
  out.before.exp=c.growth_rates:get("MEDIUM_SLOW").expForLevel(100)
  out.before.song=c.map_songs:get(zone)
  out.before.words=c.text:get("MOVE")
  try("chart",c.type_chart:patch("FIRE>WATER",{multiplier=20}))
  try("neutral",c.type_chart:register("NORMAL>FIRE",{multiplier=0}))
  try("growth",c.growth_rates:override("MEDIUM_SLOW",{expForLevel=function(level) return level*1000 end}))
  try("song",c.map_songs:override(zone,1100))
  try("songname",c.map_songs:override(zone,"MOD_SONG"))
  try("music",c.music:register("MOD_SONG",{file="mods/probe/song.ogg"}))
  try("replaced",c.music:override("1101",{file="mods/probe/song.ogg"}))
  try("sfx",c.sfx:register("MOD_CHIME",{file="mods/probe/chime.ogg"}))
  try("cry",c.cries:override("CYNDAQUIL",{file="mods/probe/cry.ogg"}))
  try("borrowed",c.cries:override("PIDGEY",{base="RATTATA"}))
  try("ownsong",c.map_songs:override(OTHER,"MOD_SONG"))
  try("icon",c.icons:override("CYNDAQUIL","mods/probe/icon.png"))
  try("words",c.text:override("MOVE","Zap {CLOCK}"))
  try("story",c.text:override("STORY","{WHO} says {CLOCK}"))
  try("newtype",c.type_chart:register("SOUND",{category="special"}))
  try("newgrowth",c.growth_rates:register("MOD_CURVE",{expForLevel=function(level) return level end}))
  try("newtext",c.text:register("MOD_TEXT","hi"))
  try("flat",pcall(function() return c.growth_rates:override("FAST",{expForLevel=function() return 1 end}) end))
  c.tokens:register("CLOCK",function(game) return game and "12" end)
  c.commands:register("probe_add",function(ctx,a,b) out.sum=a+b ctx.lastCheck=true return "after" end)
  mod.commands:register("probe_plain",function(ctx) out.plain=ctx.game~=nil end)
  try("noop",c.pokemon:patch("BULBASAUR",{}))
  try("register",c.moves:register("HYPER_NUDGE",{name="Hyper Nudge",type="NORMAL",power=1,accuracy=100,pp=1}))
  try("remove",c.items:remove("POTION"))
  try("effect",c.moves:patch("TACKLE",{effect="NOT_AN_EFFECT"}))
  try("index",c.moves:patch("TACKLE",{index=2}))
  try("machine",c.pokemon:patch("CYNDAQUIL",{tmhm={"SPLASH"}}))
  out.bad={pcall(function() return c.moves:patch("TACKLE",{power=256}) end)}
  out.typo={pcall(function() return c.moves:patch("TACKLE",{power="1"}) end)}
]]

function Support.write(version,zone,trainer,move,story,who,other)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Content","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",(Support.entry:gsub("ZONE",("%q"):format(zone),1):gsub("TRAINER",trainer,1)
    :gsub('"MOVE"',("%q"):format(move)):gsub('"STORY"',("%q"):format(story)):gsub("{WHO}",who):gsub("OTHER",("%q"):format(other))))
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
  for _,name in ipairs({"register","remove","effect","index","machine","short","two","newgrowth","newtext","songname"}) do
    T.check(r[name][1]==nil and tostring(r[name][2]):find("^unsupported: "),name.." is refused: "..tostring(r[name][2]))
  end
  local made,why=r.newtype[1],tostring(r.newtype[2])
  if game.mods.generation==4 then T.eq(made and made.name,"SOUND","a new type")
  else T.check(made==nil and why:find("^unsupported: "),"newtype is refused: "..why) end
  T.eq(r.wild[1].grass.slots[1].minLevel,9,"a level fills both ends")
  T.eq(r.wild[1].grass.rate,77,"with the new rate")
  T.eq(r.trainer[1].parties[1][2].item,"POTION","a trainer's item")
  T.eq(r.trainer[1].partyNames[1],"Probe","both names follow")
  T.eq(probe.empty[1],false,"a trainer keeps a party")
  T.eq(probe.before.chart.multiplier,5,"Fire on Water")
  T.eq(probe.before.neutral.multiplier,20,"Bug on Psychic under its older ID")
  T.eq(probe.before.exp,1059860,"the cartridge's experience")
  T.eq(r.chart[1].multiplier,20,"the changed matchup")
  T.eq(r.flat[1],false,"experience has to grow")
  T.eq(r.icon[1],"mods/probe/icon.png","the icon")
  T.eq(r.song[1],1100,"the song")
  T.eq(r.ownsong[1],"MOD_SONG","or one of the mod's own")
  T.check(probe.before.words~="" and probe.before.song>=1000,"the cartridge's text and song")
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

-- A decoder of two blocks, four samples each, for the mod's own files.
local function decoder(path)
  local left=2
  return {getSampleRate=function() return 32728 end,getChannelCount=function() return 1 end,release=function() end,
    decode=function()
      left=left-1
      if left<0 then return end
      return {getSampleCount=function() return 4 end,release=function() end,
        getSample=function(_,i) return (i+1)/10+(left==0 and 0.4 or 0) end}
    end}
end

function Support.sound(T,game,Audio,place,sequence)
  local DSAudio=require("src.mods.DSAudio")
  local sound=love.sound
  love.sound={newDecoder=decoder,newSoundData=function()
    return {getChannelCount=function() return 1 end,getSampleCount=function() return 2 end,release=function() end,
      getSample=function(_,i) return i==0 and 1 or -1 end,getSampleRate=function() return 8000 end}
  end}
  local before,heard=game.audio,{}
  local audio=setmetatable({musicGain=0,profile=before and before.profile or game.cart.soundProfile,
    archive={cry=function(_,species) return "cry"..species,1 end}},Audio)
  game.audio=audio
  local id=DSAudio.number(game,"music","MOD_SONG")
  T.check(DSAudio.own(id),"a song of the mod's own has a number")
  T.eq(DSAudio.number(game,"music","MOD_SONG"),id,"the same every time")
  T.eq(DSAudio.number(game,"music","NO_SONG"),nil,"others don't")
  T.eq(DSAudio.song(game,place),id,"a place can have it")
  local rate=sequence.rate
  sequence.rate=32728
  local song=DSAudio.sequence(audio,"music",id,function() error("the cartridge") end)
  local l,r={0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0}
  T.check(song:render(l,r,10),"it goes on")
  T.eq(l[1],0.1,"from the first sample")
  T.eq(l[8],0.8,"over both blocks")
  T.eq(r[9],0.1,"and starts again")
  T.check(DSAudio.sequence(audio,"music",1101,function() return "cartridge" end)~="cartridge","a replaced song")
  T.eq(DSAudio.sequence(audio,"music",1102,function() return "cartridge" end),"cartridge","and one that isn't")
  local chime=DSAudio.sequence(audio,"sfx",DSAudio.number(game,"sfx","MOD_CHIME"),error)
  T.check(not chime:render(l,r,10),"a sound ends")
  sequence.rate=rate
  T.eq(DSAudio.cry(audio,155),"\127\129","a cry from a file")
  T.eq(DSAudio.cry(audio,16),"cry19","and from another species")
  T.eq(DSAudio.cry(audio,1),"cry1","the rest stay")
  love.sound,game.audio=sound,before
end

-- Every field of every record, written back as it was read, leaves its bytes.
function Support.roundtrip(T,cart,game,generation)
  local DSContent=require("src.mods.DSContent")
  local data={}
  local context=DSContent.bind(data,game,generation)
  for _,name in ipairs({"pokemon","moves","items","trainers","encounters","type_chart","growth_rates"}) do
    local codec,target,wrong=context:codec()[name],data[DSContent.NAMES[name]],{}
    local listed=DSContent.fields(name,generation)
    for _,key in ipairs(codec.order) do T.check(listed[key],name.."."..key.." is listed") end
    for _,id in ipairs(DSContent.ids(name)(target)) do
      local record=DSContent.at(name)(target,id)
      local draft=record and context:draft()
      local number=draft and draft:find(name,id)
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
