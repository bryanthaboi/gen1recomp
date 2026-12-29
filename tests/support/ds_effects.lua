-- One mod for both DS games with move effects of its own.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.content,out.results,out.ran=c,{},{}
  local function try(name,fn,...) out.results[name]={pcall(fn,...)} end
  local function effect(id,kind,run,extra)
    local row=extra or {}
    row.kind=kind
    row.run=function(ctx)
      out.ran[#out.ran+1]={id=id,ctx=ctx,move=ctx.move,called=ctx.isCalled}
      return run(ctx)
    end
    c.move_effects:register(id,row)
  end
  try("early",c.moves.patch,c.moves,"GROWL",{effect="MOD_BOOST"})
  effect("MOD_BOOST","primary",function(ctx)
    ctx.say("It hums.")
    out.up=ctx.changeStage(ctx.user,"special",2)
    out.down=ctx.changeStage(ctx.target,"speed",-1)
    return {"It glows!"}
  end)
  effect("MOD_NONE","primary",function() return nil end)
  effect("MOD_NO","primary",function() return {failed=true,"Not today."} end)
  effect("MOD_BREAK","primary",function() error("spilled") end)
  effect("MOD_MISS","primary",function() return {"Never."} end,{accuracyChecked=true,missText="butItFailed"})
  effect("MOD_SURE","primary",function(ctx) out.roll=ctx.accuracyRoll() return {"Always."} end)
  effect("MOD_DRAIN","secondary",function(ctx)
    out.lost=ctx.damage(ctx.target,3)
    if ctx.rng(0,255)<256 then ctx.changeStage(ctx.target,"speed",-1) end
    return {"It drains!"}
  end)
  effect("MOD_BURN","full",function(ctx)
    out.burn=ctx.inflict(ctx.target,"BRN",{secondary=true})
    out.again=ctx.inflict(ctx.target,"PAR")
    out.names={ctx.displayName(ctx.target),ctx.side(ctx.user),ctx.side(ctx.target),ctx.target.mon.hp,ctx.target.name}
    out.damage=ctx.computeDamage({power=40,moveType="NORMAL"})
    out.none=ctx.computeDamage({power=0})
  end)
  effect("MOD_CURE","primary",function(ctx) ctx.cure(ctx.user) return {} end)
  effect("MOD_CALL","primary",function(ctx) out.call=ctx.callMove("TACKLE") return {} end)
  try("boost",c.moves.patch,c.moves,"GROWL",{effect="MOD_BOOST"})
  try("none",c.moves.patch,c.moves,"LEER",{effect="MOD_NONE"})
  try("no",c.moves.patch,c.moves,"TAIL_WHIP",{effect="MOD_NO"})
  try("break",c.moves.patch,c.moves,"HARDEN",{effect="MOD_BREAK"})
  try("miss",c.moves.patch,c.moves,"SING",{effect="MOD_MISS",accuracy=1})
  try("sure",c.moves.patch,c.moves,"SUPERSONIC",{effect="MOD_SURE",accuracy=1})
  try("drain",c.moves.patch,c.moves,"SCRATCH",{effect="MOD_DRAIN"})
  try("burn",c.moves.patch,c.moves,"POUND",{effect="MOD_BURN"})
  try("cure",c.moves.patch,c.moves,"HOWL",{effect="MOD_CURE"})
  try("call",c.moves.patch,c.moves,"SCREECH",{effect="MOD_CALL"})
  try("turned",c.moves.patch,c.moves,"SWORDS_DANCE",{effect="MOD_DRAIN",category="physical",power=40,accuracy=100})
  try("wrong",c.moves.patch,c.moves,"CUT",{effect="MOD_BOOST"})
]]
Support.taken={"boost","none","no","break","miss","sure","drain","burn","cure","call","turned","wrong"}

function Support.write(version)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Effects","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",Support.entry)
end

function Support.check(T,game)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod loads")
  T.eq(table.concat(game.mods.errors,"; "),"","without errors")
  local r=probe.results
  local function refused(row) return row[1]==false or row[2]==nil and row[3]~=nil end
  T.check(refused(r.early),"an unknown effect is refused")
  for _,name in ipairs(Support.taken) do
    T.check(not refused(r[name]),name.." is taken: "..tostring(r[name][3] or r[name][2]))
  end
  T.eq(probe.content.moves:get("GROWL").effect,"MOD_BOOST","a move reads its effect back")
  T.eq(probe.content.moves:get("SWORDS_DANCE").category,"physical","also with a new category")
  return probe
end

-- use(user,target,move) has one use a move on the other and returns what was
-- said, stage(mon,stat) is one of its stages and fresh() starts over.
function Support.run(T,probe,o)
  local ran=probe.ran
  local function said(text,line) return text:find(line,1,true)~=nil end
  local a,b=o.fresh()
  local text=o.use(a,b,45)
  T.eq(#ran,1,"a primary effect runs")
  T.eq(ran[1].move.effect,"MOD_BOOST","it gets the move")
  T.eq(ran[1].called,false,"that was chosen")
  T.eq(o.stage(a,"spAtk"),2,"special is Sp. Atk")
  T.eq(o.stage(b,"speed"),-1,"a stage of the target")
  T.check(not probe.up.failed and not probe.down.failed,"both landed")
  T.check(said(text,"It hums.") and said(text,"It glows!"),"with its words: "..text)
  T.check(text:find("It hums.",1,true)<text:find("It glows!",1,true),"in order")
  local hp=b.hp
  o.use(a,b,43)
  T.eq(ran[#ran].id,"MOD_NONE","nothing returned fails")
  T.check(said(o.use(a,b,39),"Not today."),"a failure has its words")
  o.use(a,b,106)
  T.eq(ran[#ran].id,"MOD_BREAK","an error is caught")
  T.eq(b.hp,hp,"none of them does damage")
  local n=#ran
  o.unlucky(function() text=o.use(a,b,47) end)
  T.eq(#ran,n,"accuracyChecked can miss")
  T.check(not said(text,"Never."),"without the effect's words: "..text)
  o.unlucky(function() text=o.use(a,b,48) end)
  T.check(said(text,"Always."),"others never miss")
  T.eq(probe.roll,false,"accuracyRoll rolls")

  a,b=o.fresh()
  hp=b.hp
  text=o.use(a,b,10)
  T.eq(probe.lost,3,"a secondary effect takes HP")
  T.check(b.hp<hp-3,"after the hit")
  T.eq(o.stage(b,"speed"),-1,"and lowers a stat")
  T.check(said(text,"It drains!"),"with its words: "..text)
  n=#ran
  b.hp=1
  o.use(a,b,10)
  T.eq(#ran,n,"not on one that fell")
  a,b=o.fresh()
  T.check(select(2,o.use(a,b,14))==nil and ran[#ran].id=="MOD_DRAIN","a status move that became an attack")
  n=#ran
  o.use(a,b,15)
  T.eq(#ran,n,"a primary effect stays out of an attack")

  a,b=o.fresh()
  o.use(a,b,1)
  T.eq(o.status(b),"BRN","a status of the cartridge")
  T.check(not probe.burn.failed and probe.again.failed,"only one at a time")
  T.same({probe.names[2],probe.names[3]},{"player","enemy"},"sides")
  T.check(probe.names[4]>0 and probe.names[4]<b.maxHp,"battler.mon has the HP")
  T.check(probe.names[1]==probe.names[5] and #probe.names[1]>0,"the target's name")
  T.check(probe.damage>0,"damage worked out")
  T.eq(probe.none,0,"none without power")
  o.hurt(a)
  o.use(a,b,336)
  T.eq(o.status(a),nil,"cure")
  hp=b.hp
  o.use(a,b,103)
  T.check(not probe.call.failed,"another move is called")
  T.check(b.hp<hp,"and hits")
end

return Support
