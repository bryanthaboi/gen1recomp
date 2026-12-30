-- Real Game4 call sites and real local buses. No mod is discovered or loaded.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness")
local Session=require("tests.support.heartgold_session")
local c=Session.start()
local g=c.play("heartgold")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local Lifecycle=require("src.core.game4.Lifecycle")
local Actors=require("src.core.game4.Actors")
local Title=require("src.core.game4.Title")
local SaveData=c.SaveData
local path=SaveData.saveFilename("heartgold")
local bus=Loader.new({fs=c.fs,generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)
local trace={}
local function add(s) trace[#trace+1]=s end
local function expect(s,label)
  T.eq(table.concat(trace," "),s,label)
  trace={}
end
local function menu()
  local preview=g:openSlot()
  g.title=Title.new(g,preview)
  g.title.mode="menu"
  T.eq(g.adopted,nil,"preview has no current adventure")
end
local function continue()
  g.title:action(g,"z")
  T.eq(g.title,nil,"Continue entered the game")
end
local function newGame(name)
  g.title=nil
  g:newGame(Actors.male,name)
end
local function active(p)
  T.eq(p,g.player,"payload belongs to this player")
  T.eq(g.adopted and g.adopted.player,p,"already adopted")
  T.eq(bus.modSave,p.modData,"storage belongs to this player")
  T.eq(type(g.save),"function","save is still a method")
end
local veto,recursive,bad=false,false,false
bus.hooks:wrap("save.new_game",function(next,p)
  add("new")
  T.eq(p.modData,bus.modSave,"new game hook sees fresh storage")
  T.check(p.meta.playthroughId and p.meta.playthroughId==g.player.meta.playthroughId,"fresh ID before hook")
  p=next(p)
  p.money=4321
  return p
end)
bus.events:on("save.created",function(e)
  add("created")
  active(e.save)
  T.eq(e.save.money,4321,"new game hook changed player")
end)
bus.events:on("save.loading",function(e)
  add("loading")
  T.eq(g.adopted,nil,"Continue before adoption")
  e.raw.money=7654
end)
bus.events:on("save.loaded",function(e)
  add("loaded")
  active(e.save)
  T.eq(e.meta,e.save.meta,"Continue metadata")
  T.check(e.modsDiff and #e.modsDiff.added==0,"Continue mod list")
end)
bus.hooks:wrap("save.write",function(next,game)
  add("write")
  T.eq(game,g,"write hook receives the game")
  if veto then return false end
  return next(game)
end)
bus.events:on("save.writing",function(e)
  add("writing")
  active(e.save)
  T.eq(e.meta,e.save.meta,"updated metadata before serialization")
  if recursive then
    recursive=false
    T.eq(g:save(),false,"refuse recursive save")
  end
  if bad then e.save.money=-1 end
  bus.modSave.test.saved=true
end)
local snapshots=0
g.world.snapshot=function() snapshots=snapshots+1;return {} end

-- Even a fully installed Runtime is not permission to dispatch on HeartGold.
T.eq(g.mods,nil,"ordinary HeartGold boot has no loader")
c.enterHgContinueMenu(g)
g.events={enter=function() add("enter") end}
continue()
T.check(g:save(),"vanilla save")
expect("enter","no callbacks to a foreign bus")
g.mods=bus
bus.game=g
bus.modSave={test={}}
g.modStatus={loaded={{id="test",version="1.0.0",api=3}}}
menu()
g.title:action(g,"down")
g.title:action(g,"z")
g.title:action(g,"x")
expect("","slot preview and cancelled replacement stay silent")
T.eq(g:save(),false,"title cannot write the preview")
expect("","no save hook at the title")
newGame("ONE")
local first=g.adopted
expect("new created enter","New Game before map entry")
g:place()
T.eq(g.adopted,first,"warp keeps adoption")
expect("enter","no lifecycle replay on warp")

local meta,bytes,count=g.player.meta,c.files[path],snapshots
veto=true
T.eq(g:save(),false,"write veto")
expect("write","veto stops before writing")
T.eq(g.player.meta,meta,"veto keeps metadata")
T.eq(snapshots,count,"veto before snapshot")
veto=false
bad=true
T.eq(g:save(),false,"invalid listener edit refused")
expect("write writing","listener runs before final validation")
T.eq(g.player.meta,meta,"refusal restores metadata")
T.eq(snapshots,count,"refusal before snapshot")
T.check(c.files[path]==bytes,"refusal kept old file")
g.dialog=nil
g.player.money=4321
bad=false
bus.events:once("save.writing",function(e) e.save.modData={} end)
T.eq(g:save(),false,"a handler cannot replace all mods' save data")
expect("write writing","detached mod data refused after callback")
T.eq(c.files[path],bytes,"refusal leaves the original slot untouched")
T.eq(g.player.modData,bus.modSave,"refusal restores the active mod data for retry")
g.dialog=nil

local write=c.fs.write
c.fs.write=function(name,...)
  if name==path..".tmp" then return false,"full" end
  return write(name,...)
end
T.eq(g:save(),false,"I/O failure propagated")
expect("write writing","writing reports an attempt even on disk failure")
T.check(c.files[path]==bytes,"failed write preserves old file")
c.fs.write=write
recursive=true
T.check(g:save(),"retry succeeds")
expect("write writing","one pair for a successful save")
local stored=assert(SaveData.load("heartgold"))
T.check(stored.modData.test.saved and stored.money==4321,"listener changes reached disk")
T.eq(stored.meta.playthroughId,meta.playthroughId,"first save kept the new ID")
T.eq(stored.meta.mods[1] and stored.meta.mods[1].id,"test","saved active mod stamp")
local delayed=Lifecycle.once(g,function() return g:save() end)
bytes=c.files[path]
menu()
expect("","preview never dispatches")
continue()
expect("loading enter loaded","Continue brackets map entry")
T.eq(g.player.money,7654,"loading edit applied")
T.neq(g.adopted,first,"same-slot Continue replaces adoption")
T.eq(g.player.meta.playthroughId,meta.playthroughId,"Continue preserves durable ID")
T.eq(delayed(),false,"retired save request cannot save another adventure")
T.check(c.files[path]==bytes,"stale request leaves the slot alone")
local once=Lifecycle.once(g,function() return g:save() end)
T.check(once(),"live request succeeds")
T.eq(once(),false,"cannot deliver twice")
expect("write writing","only one live request reached the bus")

-- The outer save must stop if a handler changes the adventure under it.
bytes=c.files[path]
bus.events:once("save.writing",function() newGame("TWO") end,-1)
T.eq(g:save(),false,"replacement during dispatch stops original save")
expect("write writing new created enter","one adoption during save")
T.check(c.files[path]==bytes,"stale save wrote neither player")
T.eq(g.player.name,"TWO","new adventure remains open")
menu()
bus.events:once("save.loading",function() newGame("THREE") end,-1)
continue()
expect("loading new created enter","nested New Game owns the only map entry")
T.eq(g.player.name,"THREE","no loaded event for abandoned Continue")
-- Changing adventures while the map is entered must retire the pending loaded event.
menu()
local enter=g.events.enter
g.events.enter=function()
  enter()
  g.events.enter=enter
  newGame("FOUR")
end
continue()
expect("loading enter new created enter","no late loaded event after map entry changed player")
local pending=Lifecycle.once(g,function() return g:save() end)
bus.game={}
T.eq(g:save(),false,"a loader now bound to another game cannot save the previous player")
expect("","rebound loader receives no save callbacks")
Runtime.reset()
T.eq(pending(),false,"unmounted bus invalidates queued work")
T.check(c.files[path]==bytes,"no writes after owner change")
Session.restore()
T.finish("heartgold_save_callbacks")
