-- One mod for both DS games that thinks for some trainers.
local Support={}

Support.entry=[[
  local mod=...
  local ids,item={%s},%q
  local out,c=mod.exports,mod.content
  out.views,out.scored={}, {}
  local ai=c.ai_classes
  ai:register("PICKY",{kind="brain",brain=function(view)
    out.views[#out.views+1]=view
    if out.answer=="error" then error("lost") end
    return out.answer
  end})
  ai:register("TALLY",{score=function(view,move,score)
    out.scored[#out.scored+1]={view,move.id,score}
    return move.id==out.favorite and score+50 or score-10
  end})
  ai:register("DOUBTS",{kind="layer",score=function(_,move,score)
    out.after=out.after or {}
    out.after[move.id]=score
    if move.id=="GROWL" then return end
    return score
  end})
  ai:register("MEDIC",{uses=1,item=item,hpBelow=2})
  ai:register("COWARD",{kind="class",uses=2,switchChance=256})
  ai:register("NEVER",{kind="class",switchChance=256})
  ai:register("SICK",{uses=3,item=item,onStatus=true})
  ai:register("UNSURE",{uses=3,item=item,chance=0})
  local classes={"PICKY","TALLY","MEDIC","COWARD","NEVER","SICK","UNSURE","TALLY"}
  local moves={"TACKLE","GROWL","TAIL_WHIP","LEER"}
  local party={{species="RATTATA",level=20,moves=moves},{species="PIDGEY",level=20,moves={"TACKLE"}}}
  for i,class in ipairs(classes) do
    c.trainers:patch(ids[i],{aiClass=class,aiMods=class=="TALLY" and {"DOUBTS"} or nil,parties={i<8 and party or {party[1],party[1]}}})
  end
  local fine,row=pcall(function() return c.trainers:patch(ids[1],{aiMods={"NOBODY"}}) end)
  out.refused=not (fine and row)
]]

-- stock are seven trainers with that item in their bag.
function Support.write(version,stock,item)
  local ids={}
  for i,id in ipairs(stock) do ids[i]=("%q"):format(tostring(id)) end
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Trainer AI","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",Support.entry:format(table.concat(ids,","),item))
end

-- start(id) begins a battle and returns the trainer's Pokemon, move() is the
-- slot it picks, act() what it does instead (switch with an index, or item)
-- hurt(mon) gives it a burn, and pair(id) begins a double battle and returns
-- what its first or second picks and whether it is for the player.
function Support.run(T,game,stock,o)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod loads")
  T.eq(table.concat(game.mods.errors,"; "),"","without errors")
  T.eq(require("src.online.union.Caps").gameplayMods(game),true,"a mod like this keeps out of Union battles")
  T.eq(probe.refused,true,"a class nobody has is refused")
  o.start(stock[1])
  for slot=1,4 do
    probe.answer=slot
    T.eq(o.move(),slot,"the brain picks "..slot)
  end
  probe.answer={slot=3}
  T.eq(o.move(),3,"or in a table")
  local view=probe.views[1]
  T.eq(#view.moves,4,"it sees four moves")
  T.eq(view.moves[2].move.id,"GROWL","by name")
  T.eq(view.moves[2].usable,true,"and whether it can use them")
  T.check(view.user.mon and view.target.mon and view.user.name~=view.target.name,"both Pokemon")
  T.check(type(view.rng(1,2))=="number" and view.battle and view.data,"dice, battle and data")
  for _,answer in ipairs({9,1.5,"error",false}) do
    probe.answer=answer
    local slot=o.move()
    T.check(slot>=1 and slot<=4,"else the cartridge does")
  end

  local seen=#probe.views
  o.facility(stock[1])
  probe.answer=2
  for _=1,8 do o.move() end
  T.eq(#probe.views,seen,"not in a battle facility")
  T.eq((o.act() or {}).kind,nil,"at all")

  o.start(stock[2])
  for slot,id in ipairs({"TACKLE","GROWL","TAIL_WHIP","LEER"}) do
    probe.favorite=id
    local good=true
    for _=1,6 do good=good and o.move()==slot end
    T.check(good,"a layer favors "..id)
  end
  T.eq(#probe.scored%4,0,"every move, every time")
  T.check(type(probe.scored[1][3])=="number","with its score")
  T.check(probe.after.LEER~=nil,"aiMods go too")

  local mon=o.start(stock[3])
  T.eq((o.act() or {}).kind,nil,"nothing while it is well")
  mon.hp=math.floor(mon.maxHp/2)-1
  local act=o.act() or {}
  T.eq(act.kind,"item","an item below half")
  T.eq(act.item,o.item,"its own")
  T.eq((o.act() or {}).kind,nil,"once")

  o.start(stock[4])
  act=o.act() or {}
  T.eq(act.kind,"switch","a switch")
  T.eq(act.index,2,"to the other one")
  T.eq((o.act() or {}).kind,"switch","twice")
  T.eq((o.act() or {}).kind,nil,"not three times")
  o.start(stock[4])
  T.eq((o.act() or {}).kind,"switch","anew in the next battle")
  o.start(stock[5])
  T.eq((o.act() or {}).kind,nil,"never without uses")

  mon=o.start(stock[6])
  T.eq((o.act() or {}).kind,nil,"onStatus waits")
  o.hurt(mon)
  T.eq((o.act() or {}).kind,"item","for a status")
  mon=o.start(stock[7])
  T.eq((o.act() or {}).kind,nil,"chance 0 never")

  local pick=o.pair(stock[8])
  for slot,id in ipairs({"TACKLE","GROWL","TAIL_WHIP","LEER"}) do
    probe.favorite=id
    for _=1,4 do
      for _,mine in ipairs({true,false}) do
        local got,rival=pick(mine)
        T.eq(got,slot,"in a double battle too")
        T.check(rival,"against the player")
      end
    end
  end
end

return Support
