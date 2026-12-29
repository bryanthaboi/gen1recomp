-- Mods for both DS games with scripts for the people and tiles of a map.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.world,out.log,out.supports=mod.world,{},mod:supports("content","map_scripts")
  local function note(name,...) out.log[#out.log+1]={name=name,...} end
  c.map_scripts:register("STREET",{talk={["sign:SIGN"]=function() note("sign") end}})
  c.map_scripts:register("MAP",{
    talk={
      ["PERSON"]={{"text","My own words."},{"set_flag","mod:talked"}},
      ["MAP_obj_FULL"]=function(game,world,npc,done) note("talk",game,world,npc,done) return done() end,
      ["BROKEN"]=function() error("spilled") end,
      ["REFUSED"]={{"warp","NOWHERE",1,1}},
    },
    onEnter=function(game,world,from) note("enter",game,world,from) end,
    onStep=function(game,world,x,y) note("step",x,y) return out.hold end,
    onInteract=function(game,world,x,y) note("interact",x,y) return out.claim end,
    onVictory=function() note("victory") end,
    onBoulderMoved=function(game,world,npc) note("boulder",npc) end,
  })
]]
Support.wrong=[[
  local mod=...
  local scripts=mod.content.map_scripts
  mod.exports.map={scripts:register("NOWHERE",{talk={}})}
  mod.exports.named={pcall(scripts.register,scripts,"MAP",{scripts={later={{"wait",1}}}})}
]]
Support.typo=[[
  local mod=...
  mod.content.map_scripts:register("MAP",{talk={["1"]={{"dance"}}}})
]]

function Support.write(version,map,ids)
  for id,entry in pairs({probe=Support.entry,wrong=Support.wrong,typo=Support.typo}) do
    love.filesystem.write("mods/"..id.."/manifest.json",([[{"id":"%s","name":"Map scripts","version":"1.0",
      "api":3,"games":["%s"],"entry":"main.lua"}]]):format(id,version))
    for key,value in pairs(ids) do entry=entry:gsub(key,value) end
    love.filesystem.write("mods/"..id.."/main.lua",(entry:gsub("MAP",map)))
  end
end

-- on.talk(id): A in front of that person, until the field is free again;
-- on.sign(), on.empty(): A in front of a sign and in front of nothing;
-- on.walk(): one step, true when the cartridge went on after it
function Support.run(T,game,on)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod did not load")
  local function last(name)
    for i=#probe.log,1,-1 do if probe.log[i].name==name then return probe.log[i] end end
  end
  T.eq(probe.supports,true,"supported")
  local wrong=game.mods.exports.wrong
  T.check(not wrong.map[1] and tostring(wrong.map[2]):find("unknown map NOWHERE",1,true),"an unknown map: "..tostring(wrong.map[2]))
  T.check(not wrong.named[1] and tostring(wrong.named[2]):find("scripts",1,true),"named scripts: "..tostring(wrong.named[2]))
  T.eq(game.mods.exports.typo,nil,"an unknown row is refused")
  local entered=assert(last("enter"),"onEnter ran")
  T.check(entered[1]==game and entered[2]==probe.world:overworld(),"with the game and its world")

  local pages=on.talk(on.person)
  T.check(pages:find("My own words.",1,true),"rows instead of the cartridge's script: "..pages)
  T.eq(probe.world:getFlag("mod:talked"),true,"flags belong to the mod")
  T.eq(on.object(on.person).dir,on.toward,"the person turns to the player")
  T.eq(on.talk(on.full),"","a function instead")
  local call=assert(last("talk"),"it ran")
  T.check(call[1]==game and call[2]==probe.world:overworld() and type(call[4])=="function","with the game, world and done")
  T.eq(tostring(call[3].id),tostring(on.full),"and the person")
  T.check(on.talk(on.broken)~="","an error leaves it to the cartridge")
  T.check(on.talk(on.refused)~="","so does a refused row list")
  T.eq(on.sign(),"","a sign")
  T.check(last("sign"),"by its place")

  local x,y=on.empty()
  local seen=assert(last("interact"),"onInteract ran")
  T.same({seen[1],seen[2]},{x,y},"with the tile ahead")

  local went=on.walk()
  local step=assert(last("step"),"onStep ran")
  T.same({step[1],step[2]},{game.player.x,game.player.z or game.player.y},"with the player's tile")
  T.eq(went,true,"the cartridge goes on")
  probe.hold=true
  T.eq(on.walk(),false,"unless onStep takes the step")
  probe.hold=nil

  require("src.mods.DSWorld").boulder(game,on.person,1,1)
  T.eq(tostring(assert(last("boulder"),"onBoulderMoved ran")[1].id),tostring(on.person),"with the boulder")
  on.won()
  T.check(not last("victory"),"onVictory waits for the field")
  require("src.mods.DSHost").step(game,1/60)
  T.check(last("victory"),"and then runs")
end

return Support
