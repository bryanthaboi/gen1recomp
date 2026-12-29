-- One mod for both DS games with conditions of its own.
local Support={}

Support.entry=[[
  local mod=...
  local out,c=mod.exports,mod.content
  out.landed,out.events,out.seen={}, {}, {}
  local s=c.statuses
  s:register("DROWSY",{label="DRW",hudLabel="DZY",catchBonus=40,statPenalty={stat="speed",div=2},
    beforeMove=function(battler,rng,battle)
      out.seen.before={battler.name,battler.mon.hp,rng(1,1),battle}
      if out.free then return true,{"It yawns."} end
      return false,{"It nods.","It dozes."}
    end,
    residual=function(battler) battler.mon.hp=battler.mon.hp-4 return {"It snores."} end,
    cureOnSwitch=true})
  s:register("CURSE",{label="CRS",residual=function(battler)
    local mon=battler.mon
    mon.hp=math.max(0,mon.hp-math.floor(mon.maxHp/4))
    return {battler.name.." is hurt by its curse!"}
  end})
  s:register("EARLY",{label="ERL",beforeMovePriority=30,beforeMove=function() out.seen.early=true return true end})
  s:register("FRAIL",{label="FRL",statPenalty={stat="special",div=2},
    canInflict=function(who,opts) out.seen.can={who.name,opts.secondary} return out.allow==true end,
    onInflict=function(battle,who,opts,display) return {display.." looks frail."} end})
  s:register("BROKEN",{label="BRK",residual=function() error("spilled") end})
  mod.events:on("battle.status_inflicted",function(ev) out.events[#out.events+1]=ev end)
  local function inflict(id,move,who,opts)
    c.move_effects:register("GIVE_"..id,{kind="primary",run=function(ctx)
      local rows=ctx.inflict(ctx[who or "target"],id,opts)
      out.landed[id]=not rows.failed
      return rows
    end})
    c.moves:patch(move,{effect="GIVE_"..id})
  end
  inflict("DROWSY","GROWL")
  inflict("CURSE","LEER")
  inflict("EARLY","TAIL_WHIP")
  inflict("FRAIL","SCREECH","target",{secondary=true})
  inflict("BROKEN","SUPERSONIC")
  inflict("BRN","SING")
  inflict("NOWHERE","DISABLE")
  c.move_effects:register("MOD_CURE",{kind="primary",run=function(ctx) ctx.cure(ctx.user) return {} end})
  c.moves:patch("HOWL",{effect="MOD_CURE"})
]]

function Support.write(version)
  love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Statuses","version":"1.0",
    "api":3,"games":["]]..version..[["],"entry":"main.lua"}]])
  love.filesystem.write("mods/probe/main.lua",Support.entry)
end

-- As in ds_effects.lua. turn(mon) lets mon try Splash and ends the turn, stat
-- is one of its six stats in battle, odds how easily the foe is caught and
-- swap has the player's own leave and return.
function Support.run(T,game,o)
  local probe=assert(game.mods and game.mods.exports.probe,"the mod loads")
  T.eq(table.concat(game.mods.errors,"; "),"","without errors")
  local Status=require("src.mods.DSStatus")
  local function id(mon) return Status.of(mon) and Status.of(mon).id end
  local function said(text,line) return text:find(line,1,true)~=nil end
  local a,b=o.fresh()
  local speed,odds=o.stat(b,"speed"),o.odds()
  probe.free=true
  local text=o.use(a,b,45)
  T.eq(id(b),"DROWSY","a status of the mod")
  T.check(said(text,"was afflicted by DRW!"),"with the usual words: "..text)
  T.eq(probe.events[1] and probe.events[1].status,"DROWSY","the event names it")
  T.eq(probe.events[1].target.species,"SNORLAX","and who")
  T.check(probe.events[1].source~=nil,"and from whom")
  T.eq(o.stat(b,"speed"),math.floor(speed/2),"half the Speed")
  T.check(o.odds()>odds,"easier to catch")
  T.eq(b.status,nil,"the cartridge's own stays free")
  o.use(a,b,43)
  T.eq(probe.landed.CURSE,false,"only one of them")
  o.use(a,b,47)
  T.eq(probe.landed.BRN,false,"nor one of the cartridge")
  T.eq(b.status,nil,"on top")
  local hp=b.hp
  text=o.turn(b)
  T.check(said(text,"It yawns."),"a line before the move: "..text)
  T.eq(b.hp,hp-4,"and HP at the end of the turn")
  T.check(said(text,"It snores."),"with its words")
  T.same({probe.seen.before[2],probe.seen.before[3]},{hp,1},"it gets the Pokemon and the dice")
  probe.free=false
  text=o.turn(b)
  T.check(said(text,"It nods.") and said(text,"It dozes."),"it can keep it from moving: "..text)
  T.check(not text:lower():find("splash",1,true),"so no move")
  T.eq(o.label(b),"DZY","its name beside the HP")

  a,b=o.fresh()
  T.eq(id(b),nil,"a new battle starts without")
  b.hp=math.floor(b.maxHp/4)
  o.use(a,b,43)
  T.eq(id(b),"CURSE","a second one")
  text=o.turn(b)
  T.check(said(text,"is hurt by its curse!"),"a residual in the words of Gen 3: "..text)
  T.eq(b.hp,0,"can bring it down")

  a,b=o.fresh()
  o.use(a,b,103)
  T.eq(id(b),nil,"canInflict says no")
  T.eq(probe.seen.can[2],true,"it gets the options")
  probe.allow=true
  local special,plain=o.stat(b,"spDef"),o.stat(b,"defense")
  text=o.use(a,b,103)
  T.check(said(text,"looks frail."),"or yes, in its own words: "..text)
  T.eq(o.stat(b,"spDef"),math.floor(special/2),"special is both")
  T.eq(o.stat(b,"defense"),plain,"but not Defense")

  a,b=o.fresh()
  o.use(b,a,39)
  o.turn(a)
  T.eq(probe.seen.early,true,"an early check")
  o.use(a,b,336)
  T.eq(id(a),nil,"cure")
  o.use(b,a,48)
  hp=a.hp
  o.turn(a)
  T.eq(a.hp,hp,"an error is caught")
  o.use(a,b,50)
  T.eq(probe.landed.NOWHERE,false,"an unknown one fails")
  o.use(a,b,156)
  T.eq(id(a),"BROKEN","Rest at full HP does nothing")
  a.hp=1
  o.use(a,b,156)
  T.eq(id(a),nil,"else it cures")
  T.check(a.status~=nil,"with sleep")

  a,b=o.fresh()
  o.use(b,a,43)
  a=o.swap()
  T.eq(id(a),"CURSE","one stays after a switch")
  T.eq(game.player.party[1].modStatus,nil,"not in the save")
  a,b=o.fresh()
  o.use(b,a,45)
  a=o.swap()
  T.eq(id(a),nil,"another doesn't")
end

return Support
