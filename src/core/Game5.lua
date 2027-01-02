-- Black and White sessions. Consume an input edge once, even when a frame
-- spans several gameplay ticks or a change of scene.
local GameVersion = require("src.core.GameVersion")
local Input = require("src.core.Input")
local Strings = require("src.core.Strings")
local Preferences = require("src.core.game4.Preferences")
local FieldLayer = require("src.core.ds.FieldLayer")
local Companion = require("src.core.ds.Companion")
local Tilt = require("src.core.ds.Tilt")
local TouchControls = require("src.core.TouchControls")
local GameSpeed = require("src.core.GameSpeed")
local FixedStep = require("src.core.FixedStep")
local DeferredWrite = require("src.core.DeferredWrite")
local Zoom = require("src.core.ds.Zoom")
local Volume = require("src.core.ds.Volume")
local Route = require("src.core.game5.field.Route")
local Rails = require("src.core.game5.field.Rails")
local IceGym = require("src.core.game5.field.IceGym")
local Dowsing = require("src.core.game5.field.Dowsing")
local FieldMoves = require("src.core.game5.field.Moves")
local Elevation = require("src.core.game5.field.Elevation")
local RelicCastle = require("src.core.game5.field.RelicCastle")
local SaveData = require("src.core.SaveData")
local DSHost = require("src.mods.DSHost")
local DSMapScripts = require("src.mods.DSMapScripts")
local DSMenus = require("src.mods.DSMenus")
local DSPipelines = require("src.mods.DSPipelines")
local DSScreens = require("src.mods.DSScreens")
local DSWorld = require("src.mods.DSWorld")
local Logger = require("src.core.Logger")
local Cart = require("src.import.gen5.Cart")
local Audio = require("src.core.game5.Audio")
local Clock = require("src.core.game5.Clock")
local Opening = require("src.core.game5.Opening")
local Text = require("src.core.game5.Text")
local Font = require("src.core.game5.Font")
local Field = require("src.core.game5.Field")
local Battle = require("src.core.game5.Battle")
local Menu = require("src.core.game5.Menu")
local Naming = require("src.core.game5.Naming")
local Options = require("src.core.game5.Options")
local Box = require("src.core.game5.menu.Box")
local TitleMenu = require("src.core.game5.menu.Title")
local Scenes = require("src.core.game5.Scenes")
local Story = require("src.core.game5.Story")
local UnionPlaza = require("src.core.game5.field.UnionPlaza")
local UnionRoom = require("src.core.game5.field.UnionRoom")
local Services = require("src.core.game5.Services")
local Profile = require("src.core.game5.Profile")
local Persistence = require("src.core.game5.Persistence")
local Lifecycle = require("src.core.game5.Lifecycle")
local Ride = require("src.core.game5.field.Ride")
local Ready = require("src.core.game5.menu.Ready")
local WeatherView = require("src.core.game5.field.WeatherView")
local unpack = table.unpack or unpack
local Game5 = {}
Game5.__index = Game5
Game5.modSaveContext = Lifecycle.adventure
Game5.importSave = Persistence.importSave
Game5.exportSave = Persistence.exportSave

function Game5:dropDonor(file,filename)
  return require("src.core.game5.Accessories").dropDonor(self,file,filename)
end

function Game5:dropMicrophone(file)
  return require("src.core.game5.Accessories").dropMicrophone(self,file)
end

local keys = {"start","a","b","select","up","down","left","right"}
local dirs = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local function delta(key)
  if key=="left" or key=="up" then return -1 end
  if key=="right" or key=="down" then return 1 end
  return 0
end

function Game5.new(version)
  version=version or (GameVersion.get()=="white" and "white" or "black")
  assert(version=="black" or version=="white","unsupported Unova cartridge")
  local self=setmetatable({version=version,time=0,input=Input,host=SaveData.defaultOptions()}, Game5)
  self.clock=FixedStep.newClock(function(dt)
    self:step(dt)
    if self.done or self.leaving or self.frameSpeed~=self:logicSpeed() then self.clock:endFrame() end
  end)
  return self
end

local function loadSession(self)
  if love.math and love.math.random and not os.getenv("POKEPORT_DRIVER") then
    math.randomseed(love.math.random(0,0x7fffffff))
  end
  self:init(Cart.cached(self.version), SaveData.loadOptions())
  DSHost.start(self,self.version)
  self.touchControls=TouchControls
  TouchControls:init()
  TouchControls:setHotkeyHandler(function(action,pressed) self:skinAction(action,pressed) end)
  self:applyDisplay()
  Preferences.configureScreens(self,self.host,true)
  DSHost.ready(self)
end

function Game5:load()
  local ok,err=xpcall(function() loadSession(self) end,debug.traceback)
  if not ok then
    self:reset()
    error(err,0)
  end
end

local function audioOptions(opts)
  return {musicVol=Volume.get(opts,5,"musicVol"),
    sfxVol=Volume.get(opts,5,"sfxVol"), audioMode=opts.audioMode}
end

function Game5:applyAudio()
  self.audio:applyOptions(self.cart,audioOptions(self.host),self.track)
end

function Game5:init(cart, options)
  if self.done then
    self.done=nil
    self.clock:init(self.clock.callback)
  end
  self.cart, self.host = cart, options
  self.version=cart.version or self.version
  local display=type(options.game5)=="table" and options.game5 or {}
  self.dualScreen=display.dualScreen~=false
  self.player = Profile.new(self.version)
  self.opening = Opening.new(Cart.new(cart.read,self.version),self.version)
  self.field, self.battle = Field.new(cart), Battle.new(cart)
  self.battle.game, self.battle.data.game = self, self
  self.font, self.small = Font.new(cart), Font.new(cart,1)
  self.text = Text.new(cart)
  self.audio = Audio.new(cart,audioOptions(options))
  self.menu = Menu.new(cart,self.font,self.small)
  self.naming = Naming.new(cart,self.font,self.small)
  self.options = Options.new(cart,self.font,self.small)
  self.battle.audio, self.menu.audio = self.audio, self.audio
  self.naming.audio, self.options.audio = self.audio, self.audio
  self.input:init(true,true)
  self.input:applyBindings(options.bindings)
  self:scene("opening")
end

-- Use HeartGold's compositor, resolution limits and touch layout. Keep
-- Unova's screen preference independent of the other DS save and options.
function Game5:applyDisplay()
  local opts=setmetatable({dualScreen=self.dualScreen},{__index=self.host})
  Preferences.apply(opts)
  if self.canvas then Preferences.configureScreens(self,self.host,true) end
  if self.touchControls then
    self.touchControls:applyOptions(Preferences.touchControls(self.host,5))
    self:fitPad()
  end
  self.field.zoom=Preferences.scale()
end

function Game5:fitPad()
  Preferences.makeRoom(self.touchControls,self.dualScreen)
  if not self.dualScreen then return self.touchControls:keepClear() end
  self.touchControls:keepClear(Preferences.lower())
end

function Game5:toggleScreens(deferWrite)
  self.dualScreen=not self.dualScreen
  self.bagDetail=nil
  if type(self.host.game5)~="table" then self.host.game5={} end
  self.host.game5.dualScreen=self.dualScreen
  self:applyDisplay()
  if not deferWrite then self:writeOptions() end
end

function Game5:writeOptions()
  DeferredWrite.cancel("options")
  -- The launcher and the save system can have updated these since boot.
  local disk=SaveData.loadOptions()
  for _,key in ipairs({"saveSlots","cartSlots","playthroughIds"}) do self.host[key]=disk[key] end
  local saved=SaveData.saveSessionOptions(self.host)
  if not saved then self:notice("Could not save options.") end
  return saved
end

local reimport = {}
for code,name in pairs(Persistence.missingData) do
  reimport[code]="Missing or damaged "..name.." data. Please re-import Black."
end
-- Field and activity modules share the original error strings as status
-- codes. Keep these stable internally and name the active cart on screen.
local function message(g,text)
  if g.version=="white" and text and text:find("Please re-import Black.",1,true) then
    return (text:gsub("Please re%-import Black%.","Please re-import White."))
  end
  return text
end

function Game5:notice(text)
  self.hint,self.hintTime=message(self,text),text and text:find("Please re-import ",1,true) and 4 or 1.3
end

local menus={menu=true,options=true,party=true,bag=true,dex=true,services=true,name=true,starter=true,
  gender=true,confirm=true,saving=true,global=true}
local titleModes={opening=true,title=true,cry=true,titlesave=true}
function Game5:speedCategory()
  if self.encounter or self.cover and self.cover.view=="battle" then return "battle" end
  if self.mode=="battle" then return self.battle.mode=="message" and "battle" or "menu" end
  if menus[self.mode] or self.saveWindow then return "menu" end
  return "overworld"
end

local function defaultSpeed(self)
  if self.skinSpeed or self.speedOverride then return GameSpeed.clamp(self.skinSpeed or self.speedOverride) end
  -- Keep the movie synced to its score unless speed was explicitly changed.
  if titleModes[self.mode] or self.background=="titlesave" then return self.titleSpeed or 1 end
  return GameSpeed.clamp(self.host[GameSpeed.optionKey(self:speedCategory())])
end

function Game5:logicSpeed()
  if self.credits or self.castleDemo or self.musical then return 1 end
  return DSHost.speed(self,defaultSpeed)
end

function Game5:_cycleSpeed(dir)
  if self.credits or self.musical then return end
  local speed=GameSpeed.step(self.host[GameSpeed.optionKey(self:speedCategory())],dir)
  if titleModes[self.mode] then self.titleSpeed=speed end
  for _,category in ipairs(GameSpeed.CATEGORIES) do
    self.host[GameSpeed.optionKey(category)]=speed
  end
  self:notice("Game speed   "..GameSpeed.levelLabel(speed))
  self:writeOptions()
end

function Game5:music(track)
  if track==self.track then return end
  self.track = track
  if track then self.audio:play(track,true) else self.audio:stopMusic() end
end

function Game5:scene(name)
  self.background, self.mode, self.since = name, name, self.time
  if name=="title" then
    self.opening.resumeAt=nil
    self:music(1007)
  elseif name=="competition" then self:music(1007)
  elseif name=="intro" then self:music(1009)
  elseif name=="field" then
    self.opening=nil
    Services.visit(self)
    require("src.core.game5.field.GateBoard").enter(self)
    require("src.core.game5.audio.Layers").enter(self)
    Lifecycle.enter(self,self.fresh)
    self.fresh=nil
    self:music(Story.fieldMusic(self))
  end
end

function Game5:place(target)
  local p = self.player
  if target.map=="bedroom" or p.map=="bedroom" then self.audio:effect(1369) end
  local from = not target.seamless and {map=p.map,x=p.x,y=p.y,rail=p.rail} or nil
  p.map,p.x,p.y,p.dir = target.map,target.x,target.y,target.dir
  p.upper,p.rail = target.upper,target.rail
  if target.surf and p.services then p.services.surf=p.map end
  -- Overlapping lift platforms share coordinates. Keep the scripted
  -- height on this map only, including a return after a failed warp.
  p.liftHeight = p.map=="zone:97" and (target.liftHeight or p.liftHeight) or nil
  self.banner, self.steps = self.time, 0
  self.crossed=target.seamless
  Ride.arrive(self)
  local reloaded = Lifecycle.warped(self,from)
  self:scene("field")
  if reloaded then reloaded() end
end

-- Scripts may yield at prompts, timed scenes and battles. Their locals, including
-- pending answers, never enter a save file.
function Game5:resume(...)
  local ok, err = coroutine.resume(self.script,...)
  if not ok then error(message(self,debug.traceback(self.script,err)),0) end
  if self.done then return end
  if coroutine.status(self.script)=="dead" then
    self.script = nil
    -- An event that stops early can leave a crowd's balloons open.
    self.attended=nil
    if self.field then self.field.bubbles=nil end
    if not self.leaving and self.mode~="title" then self:scene("field") end
    local after=self.afterEvent
    self.afterEvent=nil
    if after then after() end
  end
end

function Game5:event(fn,...)
  self.pendingTap=nil
  Route.cancel(self)
  assert(not self.script,"Overlapping Unova events")
  local args = {...}
  self.script = coroutine.create(function() fn(self,unpack(args)) end)
  self:resume()
end

-- Each part shares the script's preflight data. Only the fixed clock
-- resumes the script, including when a draw failed between ticks.
local function releaseCredits(g)
  local view,state=g.creditsView,g.credits
  g.creditsView,g.credits=nil,nil
  local ok,err=pcall(view.release,state)
  if not ok then Logger.warn("Credits cleanup failed: %s",err) end
end

function Game5:playCredits(part,resources)
  if self.credits or not self.script then return nil,"Credits cannot start now." end
  local loaded,view=pcall(require,"src.core.game5.CreditsView")
  if not loaded then return nil,tostring(view) end
  local ok,state,err=pcall(view.start,self,part,resources)
  if not ok then return nil,tostring(state) end
  if not state then return nil,err end
  -- The view plays its own music. Allow the field track to restart
  -- even when a failed part returns us to the same map.
  if part~="end" then self.track=nil end
  local previous=self.mode
  self.mode,self.credits,self.creditsView="credits",state,view
  self.pending,self.pendingTap,self.skinSpeed=nil,nil,nil
  Input:reset()
  local completed=coroutine.yield()
  local failure=state.error
  releaseCredits(self)
  self.mode=previous
  Input:reset()
  if completed then return true end
  return nil,failure
end

function Game5:updateCredits(dt)
  local state=self.credits
  if not state or dt<=0 then return end
  if not state.error then
    local ok,done,err=pcall(self.creditsView.update,self,dt)
    if not ok then state.error=tostring(done)
    elseif done==nil then state.error=err or "Credits playback failed."
    elseif not done and not state.error then return end
  end
  self:resume(not state.error)
end

local function releaseMusical(g,abort)
  local ctrl=g.musicalController
  if abort and ctrl and ctrl.release then
    local ok,err=pcall(ctrl.release,g)
    if not ok then Logger.warn("Musical cleanup failed: %s",err) end
  end
  g.musical,g.musicalController,g.musicalTap=nil,nil,nil
end

function Game5:playMusical(controller,stage)
  if self.musical or not self.script or type(controller)~="table"
      or type(controller.update)~="function" or not stage then
    return nil,"Musical cannot start now."
  end
  local previous=self.mode
  self.mode,self.musical,self.musicalController,self.musicalTap="musical",stage,controller,nil
  self.pending,self.pendingTap,self.skinSpeed=nil,nil,nil
  Route.cancel(self)
  Input:reset()
  local completed,reason=coroutine.yield()
  releaseMusical(self,not completed)
  self.mode=previous
  self.pending,self.pendingTap,self.skinSpeed=nil,nil,nil
  Input:reset()
  if completed then return true end
  return nil,reason
end

local musicalKeys={"a","b","start","select","up","down","left","right","x","y"}
function Game5:updateMusical(dt)
  local state,ctrl=self.musical,self.musicalController
  if not state or not ctrl or dt<=0 then return end
  local tap=self.musicalTap
  self.musicalTap=nil
  if state.error then return self:resume(nil,state.error) end
  local edges={}
  for _,button in ipairs(musicalKeys) do
    if Input:wasPressed(button) then edges[button]=true end
  end
  local ok,done,reason=pcall(ctrl.update,self,dt,edges,tap)
  if not ok then
    state.error=tostring(done)
    return self:resume(nil,state.error)
  end
  if state.error then return self:resume(nil,state.error) end
  if done==true then return self:resume(true) end
  if done==nil then return self:resume(nil,reason) end
end

local function glyphCount(s)
  return select(2,s:gsub("[^\128-\191]",""))
end

-- stay leaves the last page printing for a choice, open keeps the
-- balloon for the next message.
function Game5:say(text,stay,open)
  if self.talker then self.speaker,open=self.speaker or self.talker,true end
  local parts={}
  for page in (message(self,text).."\f"):gmatch("(.-)\f") do parts[#parts+1]=page end
  for n,page in ipairs(parts) do
    local lines = self.font:wrap(page,232)
    -- BE01 clears the window. BE00 scrolls its last printed line up,
    -- leaving only the incoming line to animate.
    local pages=#lines>1 and #lines-1 or #lines
    for i=1,pages do
      local balloon=self.speaker and self.speaker~="system" and self.balloon~=self.speaker
      -- After a talk the balloon grows on frame 8, its first letter prints on 16.
      local held=balloon and i==1 and self.talkAt and math.max(0,self.talkAt+6/60-self.time) or 0
      self.talkAt=nil
      self.pageAt,self.scrollFrom=self.time+held,i>1 and lines[i-1] or nil
      self.mode, self.page = "dialogue", {lines[i],lines[i+1]}
      self.printRate = ({15,30,120})[self.player.speed]
      self.waited=0
      self.printTime=i>1 and glyphCount(lines[i])/self.printRate or balloon and 1/self.printRate-9/60-held or 0
      self.pageLength = glyphCount(table.concat(self.page))
      if self.balloon and not balloon then self.pageAt=self.time-1 end
      self.balloon=nil
      if stay and n==#parts and i==pages then return end
      coroutine.yield()
    end
  end
  if open then self.balloon,self.balloonTop=self.speaker,self.textTop return end
  if self.speaker and self.speaker~="system" then
    self.scrollFrom=nil
    Scenes.timed(self,"closeText",8/60)
  end
end

function Game5:ask(prompt, negative)
  self:say(prompt,true)
  if self.background=="starter" or self.saveWindow then self:printAll() end
  self.mode, self.cursor = "confirm", negative and 2 or 1
  local answer=coroutine.yield()
  self.balloon,self.balloonTop=self.speaker,self.textTop
  return answer
end

function Game5:printing() return Box.printing(self) end

function Game5:printAll() Box.printAll(self) end

local function challenged(g,kind,options)
  if kind=="wild" or kind=="tutorial" or options and (options.facilityTrainer or options.player) then return end
  local id=options and options.trainerId
  local data=DSWorld.live(g) and (id and g.battle.data:trainer(id) or select(3,g.battle.data:rival(kind,g.player.starter)))
  if not data then return end
  local script,verdict,waiting=g.script,nil,false
  local function decide(answer)
    return function()
      verdict=answer
      if waiting then g:resume() end
    end
  end
  local object=g.scriptObject
  local held=DSWorld.beforeBattle(g,{trainerClass=data.class,partyIndex=data.id,trainerId=data.id,
    npcId=object and object.dir and object.id},
    function() return script~=nil and g.script==script end,decide("start"),decide(id and "cancel" or "start"))
  if held then
    waiting=true
    local mode=g.mode
    g.mode="held"
    repeat coroutine.yield() until verdict
    g.mode=mode
  end
  if verdict=="cancel" then error({cancelled=true},0) end
end

function Game5:fight(kind,options)
  challenged(self,kind,options)
  options=options or {}
  if kind=="wild" and not options.player then
    options.paired=require("src.core.game5.battle.Formation").wildPair(self.player,options)
  end
  options.theme=options.theme or require("src.core.game5.battle.Theme").at(self,kind,options)
  self:music(options.theme.song)
  local white=require("src.core.game5.Encounter").play(self,options.theme.opening)
  if not options.player and not options.duel then options.weather=require("src.core.game5.field.Weather").battle(self) end
  local Arena=require("src.core.game5.battle.Arena")
  options.place=options.place or self.home and Arena.hall(self) or Arena.at(self,kind)
  -- No battle view exists when the table has no opponent or the party
  -- has no fit member. Let the calling event handle that result directly.
  if self.battle:begin(options and options.player or self.player,kind,options)==false then
    self:scene(self.home or "field")
    Scenes.reveal(self,4)
    return self.battle.result
  end
  Scenes.reveal(self,white and 20 or 24,white)
  self.mode = "battle"
  if not options.player then
    if kind~="tutorial" and not self.battle.facility then
      require("src.core.game5.script.Postgame").record(self.player,kind=="wild" and 5 or 6,1)
    end
    Lifecycle.battleStarted(self)
  end
  local result = coroutine.yield()
  if kind=="wild" and not options.player then require("src.core.game5.field.Roamers").finished(self,self.battle.foe,result) end
  if not options or not options.player then
    if kind~="tutorial" and not self.battle.facility then require("src.core.game5.Pokerus").fought(self) end
    local opponent=self.battle.opponent
    if result=="caught" then
      local zone=self.field.zone and self.field:zone(self.player.map)
      self.battle.foe.metLocation=self.battle.foe.metLocation or zone and zone.place
    elseif kind~="wild" and opponent and not self.battle.facility then
      require("src.core.game5.Friendship").fought(self,opponent.class)
    end
  end
  -- The field is rebuilt under black after the 16-tick battle fade.
  local grown=result~="lose" and not options.player and next(self.battle.leveled or {})
  Scenes.cover(self,"battle",16,false,grown and 0 or 118)
  if grown then
    require("src.core.game5.Evolution").after(self)
    self.blackHold="black"
    Scenes.timed(self,"fade",118/60)
    self.blackHold=nil
  end
  self:scene(self.home or "field")
  Scenes.reveal(self,4)
  return result
end

function Game5:checkBattle()
  Lifecycle.battleChanged(self)
  if self.battle.result then self:resume(self.battle.result) end
end

local function openTitle(g)
  g:scene("title")
  g.continue,g.hasFile,g.recovered,g.refused=Persistence.read(g)
  g.startArt=nil
end

local function startGame(g)
  if g.hasFile then
    local prompt="Saving a new game will replace your previous save. Start over?"
    if not g:ask(prompt,true) then
      g:scene("title")
      return
    end
  end
  g.player,g.continue,g.fresh = Profile.new(g.version),nil,true
  require("src.core.game5.Mail").welcome(g)
  require("src.core.game5.CardData").begin(g.player)
  Story.clearStreet(g)
  Story.intro(g)
end

-- Mixed maps join ordinary tiles to curved paths. Resolve both sides
-- of the crossing with the same step for walking and interaction.
local function usesPaths(p)
  return p.rail~=nil or p.map=="zone:121" or Rails.isMixed(p.map)
end

local function ahead(field,p)
  if usesPaths(p) or p.map=="zone:114" then return field:step(p,p.dir) end
  local d = dirs[p.dir]
  local x,y = p.x+d[1],p.y+d[2]
  local kind,err,upper = field:tile(p,x,y)
  return kind,x,y,nil,err,upper
end

function Game5:interact()
  local kind,x,y,rail,err = ahead(self.field,self.player)
  if err then return self:notice(err) end
  if kind=="stone" then return end
  if self.player.map=="zone:279" and x and y and x>=30 and x<=32 and y>=26 and y<=29 then
    local zone=self.field:zone(self.player.map)
    return self:event(function(g)
      local ok,reason=require("src.core.game5.script.Script").run(g,zone,4)
      if not ok and reason then g:say(reason) end
    end)
  end
  local object=type(kind)~="table" and kind~="sign" and self.field.objectAt and self.field:objectAt(self.player,x,y)
  -- Someone in the middle of a step finishes it first.
  if object and self.field.idle and self.field:striding(self.player,object.id,self.time) then self.pending="a" return end
  Lifecycle.interacted(self,kind,x,y,rail)
  if type(kind)=="table" then return self:event(Story.warp,kind) end
  if object and object.onTalk then return object.onTalk() end
  if kind=="sign" and DSMapScripts.sign(self,x,y) then return end
  if not object and (kind=="floor" or kind=="grass" or kind=="wall") and DSMapScripts.interact(self,x,y) then return end
  local function answer()
    self.talkAt=self.time
    self:event(Story.talk,kind,x,y)
  end
  if object and object.kind~="sign" then DSWorld.talk(self,object,answer) else answer() end
end

-- A standing player turns first and steps eight frames later while the
-- direction is still held.
function Game5:steer(dir)
  local p=self.player
  if p.dir==dir or self.strode==self.time then return self:walk(dir) end
  p.dir,self.turned=dir,self.time+8/60
end

function Game5:walk(dir)
  local p = self.player
  p.dir = dir
  if UnionRoom.leave(self,dir) then return end
  if p.map=="zone:279" and require("src.core.game5.script.Entree").approach(self,dir) then return end
  if p.map=="zone:63" then
    local coaster=require("src.core.game5.field.Coaster")
    if coaster.canBoard(self.field,p,dir) then
      self.blocked=dir
      return self:event(coaster.board)
    end
  end
  local d = dirs[dir]
  local kind,x,y,rail,err,upper,travel = ahead(self.field,p)
  if err then
    self.blocked=dir
    return self:notice(err)
  end
  local open=travel or kind=="floor" or kind=="grass" or kind=="end" or type(kind)=="table"
    or kind=="wall" and not usesPaths(p) and self.field:ledge(p,x,y)~=nil
  local allowed=DSWorld.collision(self,open and true or false,dir,
    kind~="wall" and "entity" or nil,x,y)
  if open and not allowed then
    self.blocked=dir
    self.audio:effect(1370)
    return
  elseif allowed and not open and x and y then kind,upper="floor",nil end
  -- A ledge marker uses the resolved destination and normal jump timing.
  -- A motion record defers the position change until its final tick.
  if type(travel)=="table" then
    if travel.victory=="slide" then self.audio:effect(0x6ed) end
    self.motion=travel
    return
  end
  if kind=="stone" then
    self.blocked=dir
    return self:event(require("src.core.game5.field.Stones").push,dir)
  end
  local ledge=travel==true or nil
  if kind=="wall" and not usesPaths(p) then
    local fx,_,up=FieldMoves.fall(self,dir)
    if fx and not up then return self:event(FieldMoves.cross) end
    if p.map=="zone:108" then
      local cannons=require("src.core.game5.field.Cannons")
      if cannons.at(p,dir) then
        self.blocked=dir
        return self:event(cannons.travel,dir)
      end
    end
    local landing,lx,ly = self.field:ledge(p,x,y)
    if landing then kind,x,y,upper,ledge = landing,lx,ly,nil,true end
  end
  if kind=="floor" or kind=="grass" then
    if kind=="grass" then self.audio:effect(1657) end
    local running=not p.cycling and Input:isDown("b")
    local sand=RelicCastle.uses(p)
    -- The camera climbs stairs and slopes along with the step.
    local from = {x=p.x,y=p.y,upper=p.upper,rail=p.rail}
    if sand then
      -- A planned route depends on whether the first pit rim is safe.
      if self.route and self.route.running~=nil then running=self.route.running end
      from.dir,from.running=dir,running
    end
    -- One input and one landing. Interpolate over both tiles at walking speed.
    local distance = ledge and 2 or 1
    local pace=p.cycling and 4 or running and 8 or 16
    if Elevation.rises(self.field,p,x,y,upper,rail) then pace=pace+math.max(4,pace/2) end
    local duration=DSWorld.speed(self,distance*pace/60,{onBike=p.cycling==true,
      surfing=p.services~=nil and p.services.surf==p.map,running=running,dir=dir})
    self.motion = {x=-d[1]*distance,y=-d[2]*distance,from=from,elapsed=0,
      duration=duration,running=running,kind=kind,ledge=ledge}
    p.x,p.y,p.upper,p.rail = x,y,upper,rail
    if p.services and p.services.surf==p.map and p.rail==nil and self.field.water then
      if not self.field:water(p,x,y) then
        p.services.surf=nil
        Ride.tune(self)
      end
    end
  elseif type(kind)=="table" or kind=="end" then
    self.blocked = dir
    if kind=="end" then self:event(Story.talk,kind,x,y)
    else self:event(Story.warp,kind) end
  else
    self.blocked=dir
    self.audio:effect(1370)
  end
end

local function saveError(code)
  if reimport[code] then return reimport[code] end
  if code=="future" then return "Save needs a newer version." end
  if code=="damaged" then return "Damaged save kept intact." end
  if code=="slot" then return "Save slot unavailable." end
  if code=="cancelled" then return "Save cancelled." end
  return "Could not save"
end

-- Quick save and load use the same validated profile as Save and Continue.
-- Never serialize (or abandon) an active script, step or tap-to-move route.
function Game5:quickSaveAllowed()
  return self.mode=="field" and self.player.royal==nil
    and not (self.script or self.motion or self.route or self.pendingTap or self.pending)
end

function Game5:quickSave()
  if not self:quickSaveAllowed() then return end
  local saved,code=Lifecycle.write(self)
  if not saved then return self:notice(saveError(code)) end
  self.audio:effect(1368)
  self:notice("Game saved")
end

local function season(p)
  return p.season or (Clock.date(p).month-1)%4+1
end

local function restoreStreet(g)
  local ok,err=Story.restoreStreet(g)
  if ok then return end
  Logger.warn("%s",err)
  return "Street data damaged. Please re-import Black."
end

function Game5:quickLoad()
  if not self:quickSaveAllowed() then return end
  local p,_,recovered,code=Persistence.read(self)
  if not p then return self:notice(reimport[code] or "No usable save") end
  self.player,self.steps,self.blocked=p,0,nil
  self.audio.mono=p.mono
  self.field:clearAnimation()
  self.field.idle=nil
  local streetError=restoreStreet(self)
  self.menu.choice=nil
  self.banner,self.season=self.time,season(p)
  Route.cancel(self)
  Input:reset()
  self:scene("field")
  self.audio:effect(1356)
  self:notice(streetError or recovered and "Recovered save" or "Game loaded")
end

local function saveGame(g)
  local p = g.player
  if p.royal~=nil then return g:say("You can't save during the cruise.") end
  local valid,reason=Profile.valid(p,g.field,g.battle)
  if not valid then
    if reimport[reason] then return g:say(reimport[reason]) end
    return g:say("You can't save here. Move to a clear space first.")
  end
  require("src.core.game5.SaveWindow").ask(g,function()
    local saved,code=Lifecycle.write(g)
    if not saved then g:say(saveError(code)) end
    return saved
  end)
end

-- Pause on the outgoing page, change the controls while covered, and
-- fade in the new app. Save uses the existing lower LCD over the field.
local function switchPage(g)
  require("src.core.game5.menu.Services").fade(g,function() Scenes.cover(g,g.mode,6) end)
  Scenes.reveal(g,6)
end

local function useMenu(g, choice, page)
  local p = g.player
  if choice==4 then return saveGame(g) end
  switchPage(g)
  if choice==7 then
    local result=require("src.core.game5.menu.TrainerCard").open(g,page)
    switchPage(g)
    if result~="close" then return "menu" end
    g:closeMenu()
  elseif choice>=1 and choice<=3 then
    return require("src.core.game5.Apps").open(g,choice,switchPage,page)
  elseif choice==5 then
    g.mode = "options"
    g.menu:begin(p,true,g)
    g.menu.recomp=require("src.core.game5.Recomp").new(g)
    g.optionsPage=g.menu.recomp
    local action = coroutine.yield()
    switchPage(g)
    g.optionsPage=nil
    if action=="field" then g:closeMenu() end
    if action~="field" and action~="launcher" then return "menu" end
    if action=="launcher" then g:askLauncher() end
  end
end

function Game5:useItem(id,slot)
  self:event(function(g)
    DSMenus.useItem(g,nil,id,slot and g.player.party[slot],function(item)
      return require("src.core.game5.Apps").useItem(g,item,switchPage,slot)
    end)
  end)
end

function Game5:acceptName(done,name)
  if done then self:resume(name) end
end

function Game5:acceptWords(done,words)
  if done then self:resume(words) end
end

local function reopenMenu(g)
  g.mode="menu"
  g.menu:begin(g.player,true,g)
  g.menu.openAt,g.menu.closeAt=nil,nil
end

function Game5:menuAction(choice)
  if choice==6 then
    self.mode="field"
    self.menu.openAt,self.menu.closeAt=nil,self.time
  elseif choice==8 then
    self:event(function(g)
      if g:ask(Strings("RETURN TO MAIN\nMENU?"),true) then g.leaving,g.restarting=true,true
      else g.afterEvent=function() reopenMenu(g) end end
    end)
  elseif choice==9 then
    self.menu.openAt,self.menu.closeAt=nil,self.time
    self:event(Ready.open,useMenu,switchPage)
  elseif choice then
    self:event(function(g)
      if useMenu(g,choice)~="menu" then return end
      g.afterEvent=function() reopenMenu(g) end
    end)
  end
end

function Game5:closeMenu()
  self.menu.recomp,self.mode=nil,"field"
  self.menu.openAt,self.menu.closeAt=nil,self.time
end

function Game5:askLauncher()
  if self:ask("Return to the launcher? Unsaved progress will be lost.",true) then self:leave() end
end

local function restore(g)
  g.season=season(g.player)
  require("src.core.game5.script.Delivery").continue(g)
  local streetError=restoreStreet(g)
  Scenes.timed(g,"season",4)
  g.banner=g.time
  Scenes.reveal(g,16)
  if streetError then g:notice(streetError)
  elseif g.recovered then g:notice("Recovered save") end
end

local function chooseStartRow(g)
  local row=TitleMenu.rows(g)[g.cursor]
  if row=="gift" then
    Scenes.timed(g,"startrow",20/60)
    return require("src.core.game5.menu.MysteryGift").run(g)
  elseif row=="competition" then
    Scenes.timed(g,"startrow",20/60)
    return require("src.core.game5.global.Competition").run(g)
  elseif row=="exit" then
    Scenes.timed(g,"startrow",20/60)
    return g:leave()
  end
  -- ov088 STARTMENU_StateSelectAnim alternates palette 3 and palette 1
  -- for five ticks each, twice, then starts the six-frame screen wipe.
  Scenes.timed(g,"startrow",20/60)
  Scenes.cover(g,"titlesave",6)
  if row=="continue" then
    g.player,g.continue=g.continue,nil
    g.audio.mono=g.player.mono
    restore(g)
  else
    if g.hasFile then Scenes.reveal(g,6) end
    startGame(g)
  end
end

function Game5:leave()
  if self.leaving or self.done then return end
  self.leaving=true
  self.returnToLauncher()
end

function Game5:press(key)
  if self.done or self.leaving or self.cannonFlight or self.castleDemo or self.musical then return end
  if self.cruise then return require("src.core.game5.field.Cruise").press(self,key) end
  if self.credits then
    if self.credits.part=="end" and self.credits.phase=="wait"
      and (key=="a" or key=="b" or key=="start") then self.credits.dismiss=true end
    return
  end
  local m, p = self.mode, self.player
  if self.menu.recomp then
    return self.menu.recomp:action(({a="z",b="x",start="escape"})[key] or key)
  end
  if self.motion then
    if key=="a" or key=="start" or key=="y" then self.pending = key end
    return
  end
  if m=="evolution" then return self.evolution:press(key) end
  if Scenes.active(m) then
    if (m=="encounter" or self.cover and self.cover.view=="battle") and key~="start" then return end
    if (key=="a" or key=="b" or key=="start") and not Scenes.plays(m) then Scenes.update(self,0,true) end
    return
  end
  if m=="cry" then return end
  if m=="fishing" then return require("src.core.game5.field.Fishing").press(self,key) end
  if m=="words" then return self:acceptWords(self.words:press(key)) end
  if m~="field" and m~="opening" and m~="title" and m~="battle" and m~="dialogue"
      and m~="menu" and m~="name" and m~="options"
      and not (m=="services" and self.service.screen and self.service.screen.quiet) then
    self.audio:effect(dirs[key] and 1352 or key=="b" and 1361 or m=="gender" and 1357 or 1356)
  end
  if m=="opening" then
    if (key=="a" or key=="start" or key=="b") and self.opening:skip(self.time) then
      self.audio:fadeMusic(0,4)
    end
  elseif m=="title" then
    if self.titleStart or self.time-self.since<Opening.titleReady then return end
    if self.opening:resumeTitle(self.time-self.since,key) then return end
    if key=="a" or key=="start" then
      self.titleStart=self.time+Opening.titleStart
    elseif key=="b" then self:leave() end
  elseif m=="titlesave" then
    if key=="b" then self:scene("title")
    elseif dirs[key] then self.cursor=(self.cursor-1+delta(key))%#TitleMenu.rows(self)+1
    elseif key=="a" or key=="start" then self:event(chooseStartRow) end
  elseif m=="portrait" then
    if key=="a" or key=="b" then self:resume() end
  elseif m=="dialogue" then
    if key=="a" or key=="b" or key=="start" then
      if self:printing() then self:printAll()
      elseif not ((self.evolution or self.stage) and self.audio:fanfarePlaying()) then
        self.audio:effect(1351)
        self:resume()
      end
    end
  elseif m=="confirm" then
    if self:printing() then
      if key=="a" or key=="b" then self:printAll() end
    elseif key=="up" or key=="down" then self.cursor=key=="up" and 1 or 2
    elseif key=="a" or key=="b" or key=="start" then self:resume(key~="b" and self.cursor==1) end
  elseif m=="gender" then
    if dirs[key] then
      self.cursor=3-self.cursor
      p.gender=self.cursor==1 and "boy" or "girl"
    elseif key=="a" or key=="start" then self:resume() end
  elseif m=="name" then self:acceptName(self.naming:press(key))
  elseif m=="starter" then
    self.touchChoice=nil
    local old=self.choice
    if not self.choice then
      if dirs[key] then self.choice=delta(key)>0 and 2 or 3
      elseif key=="a" or key=="start" then self.choice=1 end
    elseif dirs[key] then self.choice=(self.choice-1+delta(key))%3+1
    elseif key=="a" or key=="start" then self:resume() end
    if self.choice~=old then self.choiceAt,self.unzoomAt=self.time,nil end
  elseif m=="field" then
    if dirs[key] then self:steer(key)
    elseif key=="a" then self:interact()
    elseif key=="y" then
      if p.ready then self:event(Ready.open,useMenu,switchPage) end
    elseif key=="start" and self.dowsing then Dowsing.close(self)
    elseif key=="start" then
      self.mode="menu"
      self.menu:begin(p,nil,self)
      self.menu:rest()
      self.menu.openAt,self.menu.closeAt=self.time,nil
    end
  elseif m=="menu" then self:menuAction(self.menu:press(key))
  elseif m=="party" or m=="bag" or m=="services" then
    return require("src.core.game5.Apps").press(self,key)
  elseif m=="battle" then
    if self.dualScreen and require("src.core.game5.battle.Press").busy(self.battle) then return end
    self.battle:press(key)
    self:checkBattle()
  end
end

function Game5:returnToTitle()
  self:reset()
  self:load()
  openTitle(self)
end

function Game5:update(dt)
  if self.restarting then self:returnToTitle() end
  if self.done or self.leaving or self.paused then return end
  Companion.update(self)
  DeferredWrite.tick()
  dt = math.min(dt,0.1)
  if self.hintTime then
    self.hintTime=self.hintTime-dt
    if self.hintTime<=0 then self.hint,self.hintTime=nil,nil end
  end
  self.frameSpeed=self:logicSpeed()
  self.clock.maxAccum=math.max(dt,FixedStep.catchupLimit(self.frameSpeed,dt))
  self.clock:update(dt,self.frameSpeed)
  if self.company then self.company:beat() end
  if not self.done then
    self.audio:update(dt,true)
    DSPipelines.update(self,dt)
    Tilt.update(dt)
  end
end

local function landed(g,kind,from)
  g.steps=(g.steps or 0)+1
  Services.step(g)
  Lifecycle.stepped(g)
  if DSMapScripts.stepped(g) then return true end
  local ruins=require("src.core.game5.field.Dive").step(g)
  if Story.step(g,from) or Story.hatch(g) then return true end
  if ruins then return Story.common(g,ruins) end
  local Repel=require("src.core.game5.Repel")
  if Repel.step(g) then return true end
  local Phenomena=require("src.core.game5.field.Phenomena")
  local options=Phenomena.step(g)
  if options==true then return true end
  if not options then
    if g.steps<3 or (kind~="grass" and kind~="floor") then return end
    -- Encounter flags belong to the surface under the player. A cave
    -- floor can start a battle without a grass step or its sound effect.
    options=require("src.core.game5.field.Wild").step(g)
  end
  if options then
    g.steps=0
    g:event(Story.wild,options)
    return true
  end
end

function Game5:step(dt)
  if DSScreens.isOpen(self) then
    self.audio:advance(dt)
    return DSScreens.step(self,dt)
  end
  self.time = self.time+dt
  if self.reveal and self.time-self.reveal.start>=self.reveal.duration then self.reveal=nil end
  if self.menu.closeAt and self.time-self.menu.closeAt>=3/60 then self.menu.closeAt=nil end
  self.audio:advance(dt)
  if self.audio.roadMovement then self.audio:roadMovement(dt,self.motion~=nil) end
  require("src.core.game5.audio.Layers").update(self.audio,dt)
  WeatherView.update(self,dt)
  if self.background=="field" then
    Ride.update(self,dt)
    require("src.core.game5.field.Phenomena").update(self)
    Dowsing.update(self)
  end
  if self.mode=="services" then
    local held={}
    for i=5,#keys do held[keys[i]]=Input:isDown(keys[i]) end
    require("src.core.game5.menu.Services").update(self,dt,held)
  end
  if self.background=="opening" then
    self.time=self.opening:skipped(self.time) or self.time
    if self.time>=Opening.duration then openTitle(self)
    elseif not self.opening.skipping then self:music(Opening.music(self.time)) end
  elseif self.background=="title" then
    local elapsed=self.time-self.since
    if self.titleStart then
      if self.time+1e-6>=self.titleStart then
        self.titleStart=nil
        self.audio:fadeMusic(0,4)
        self.audio:cry(self.version=="white" and 644 or 643)
        self:scene("cry")
      end
    elseif elapsed>=Opening.titleDuration then
      self:music(nil)
      self:scene("opening")
      self.time,self.since=Opening.again,0
    elseif elapsed>=Opening.titleFade and elapsed-dt<Opening.titleFade then
      self.audio:fadeMusic(0,16)
    end
  elseif self.background=="cry" then
    if self.time-self.since>=self.opening.cryDuration then
      self:music(nil)
      self:scene("titlesave")
      Scenes.reveal(self,6)
      self.cursor=1
    end
  elseif self.background~="title" and self.background~="titlesave" and self.background~="mysterygift" and self.background~="competition" then
    self.player.playtime=self.player.playtime+dt
  end
  local service=self.mode=="services" and self.service
  if self.mode=="dialogue" or self.mode=="confirm" or service and service.box and service.box.prompt then
    self.printTime=self.printTime+dt
  end
  DSHost.step(self,dt)
  Input:step()
  if self.global then return self.global:step(dt) end
  if self.beside and self.beside(dt) then return end
  if UnionPlaza.step(self,dt) then return end
  if self.castleDemo then return Scenes.update(self,dt) end
  if self.cruise then
    for _,button in ipairs(keys) do
      if Input:wasPressed(button) then self:press(button) end
    end
    if Input:wasPressed("x") then self:press("x") end
    if Input:wasPressed("y") then self:press("y") end
    return Scenes.update(self,dt)
  end
  if self.credits then
    for i=1,3 do
      if Input:wasPressed(keys[i]) then self:press(keys[i]) break end
    end
    return Scenes.update(self,dt)
  end
  if self.musical then return Scenes.update(self,dt) end
  if self.menu.recomp and self.menu.recomp:captureInput() then return end
  if self.mode=="field" and not self.script then
    if self.player.royal and require("src.core.game5.script.RoyalUnova").update(self,dt) then return end
    if self.field.activeStreet then Story.tickStreet(self,dt) end
    if Story.idle(self,dt) then return end
  end
  if self.background=="mysterygift" and require("src.core.game5.menu.MysteryGift").tick(self) then return end
  if self.blocked and not Input:isDown(self.blocked) then self.blocked=nil end
  if self.cannonFlight then
    -- Finish the flight coroutine before a landing can start a trainer event.
    local shot=self.cannonFlight
    Scenes.update(self,dt)
    if not self.cannonFlight then
      landed(self,"floor",{x=shot.fromX,y=shot.fromY})
    end
    return
  end
  local key
  for _,button in ipairs(keys) do
    if Input:wasPressed(button) then key=button break end
  end
  if not key then
    if Input:wasPressed("y") then key="y"
    elseif Input:wasPressed("x") and self.mode=="words" then key="x"
    elseif Input:wasPressed("x") and not Input:isDown("select") and (self.mode=="field" or self.mode=="menu") then
      key="start"
    end
  end
  -- The B press can arrive in the same frame as the tap it modifies.
  if key=="b" and self.route and self.route.running and self.route.index==1 then key=nil end
  if self.motion then
    local motion=self.motion
    motion.elapsed=motion.elapsed+dt
    if motion.elapsed>=motion.duration then
      self.motion,self.strode=nil,self.time
      if motion.victory and require("src.core.game5.field.VictoryRoad").finish(self,motion) then
        return
      end
      if IceGym.uses(self.player) and IceGym.advance(self,motion) then
        self.pending,self.pendingTap=nil,nil
        return
      end
      if landed(self,motion.kind,motion.from) then self.pending=nil return end
    end
  end
  if not self.motion and self.pending then key,self.pending=self.pending,nil end
  -- A held/repeated button must not steal time from battle effects.
  -- Consume it in the current state before advancing the fixed clock.
  if self.mode=="battle" then self.battle.hurry=Input:isDown("a") or Input:isDown("b") end
  if key and self.mode=="battle" and self.battle.mode=="message" then
    self:press(key)
    if self.mode=="battle" then
      self.battle:update(dt)
      self:checkBattle()
    end
    return
  end
  if self.encounter or self.cover and self.cover.view=="battle" then
    if key~="start" then key=nil end
  end
  if key then
    self.pendingTap=nil
    Route.cancel(self)
    -- The first button only brings up the cursor.
    local b=self.battle
    if self.mode=="battle" and b.mode=="commands" and not b.showCursor and key~="start" and key~="select"
      and not (b.tape and b.tape.playing) then
      b.showCursor=true
      return
    end
    return self:press(key)
  elseif self.pendingTap and not self.motion then
    local pos=self.pendingTap
    self.pendingTap=nil
    return require("src.core.game5.View").tap(self,pos[1],pos[2])
  end
  if self.mode=="fishing" then require("src.core.game5.field.Fishing").update(self)
  elseif Scenes.active(self.mode) or self.mode=="words" and self.duration then Scenes.update(self,dt)
  elseif self.mode=="field" and not self.motion then
    for i=5,#keys do
      local dir=keys[i]
      if dir~=self.blocked and Input:isDown(dir) then
        Route.cancel(self)
        if self.turned and self.time+1e-6<self.turned then return end
        return self:steer(dir)
      end
    end
    Route.update(self,dt)
  elseif self.mode=="dialogue" and Input:isDown("b") and not self.evolution and not self.stage then
    self.waited=self.waited+dt
    if self.waited>=0.28 then self:resume() end
  elseif self.mode=="dialogue" and self.attended and not self:printing() then self:resume()
  elseif self.mode=="battle" then
    self.battle:update(dt)
    self:checkBattle()
  end
end

function Game5:draw()
  if self.done then return end
  require("src.core.game5.View").draw(self)
end

function Game5:pointer(x,y)
  if DSScreens.isOpen(self) then return end
  if self.done or self.leaving or self.paused or self.credits or self.castleDemo then return end
  self.pendingTap=nil
  local upper=self.dualScreen and select(1,Preferences.touch(x,y,true,true))~=nil
  local sx,sy=Preferences.touch(x,y,self.dualScreen,upper)
  if not sx then
    sx,sy=Preferences.beyond(self,x,y)
    if not sx or self.mode~="field" or self.global or self.unionUi or self.dowsing
        or self.touchControls and self.touchControls:near(x,y) then return end
    return Route.tap(self,sx/2,sy/2,Input:isDown("b"))
  end
  sx,sy=sx/2,sy/2
  if self.musical then
    if not self.dualScreen or not upper then self.musicalTap={x=sx,y=sy} end
    return
  end
  if self.global then return self.global:pointer(sx,sy,upper) end
  if self.unionUi and self.mode=="field" then return UnionPlaza.pointer(self,sx,sy,upper) end
  if self.mode=="field" and (upper or not self.dualScreen) then
    if self.touchControls and self.touchControls:near(x,y) then return end
    if not self.dualScreen and self.dowsing and Dowsing.touch(self,sx,sy) then return end
    if not self.dualScreen and sx>216 and sy<28 then
      Route.cancel(self)
      return self:press("start")
    end
    return Route.tap(self,sx,sy,Input:isDown("b"))
  end
  if self.dualScreen then
    local m=self.mode
    local topChoice=m=="gender" or m=="titlesave" or m=="services" and (self.service.screen==Ready or self.service.box) or (m=="confirm" and self.background~="starter" and not self.saveWindow)
    if topChoice then
      if not upper then return end
    elseif upper and m~="dialogue" and m~="opening" and m~="title" and not Scenes.active(m) then return end
  end
  Route.cancel(self)
  if self.motion then
    self.pendingTap={sx,sy}
    return
  end
  require("src.core.game5.View").tap(self,sx,sy)
end

function Game5:skinAction(action,pressed)
  if self.castleDemo and pressed then return end
  if self.credits or self.musical then return end
  if action=="fast_forward_hold" then self.skinSpeed=pressed and 4 or nil
  elseif pressed and action=="fast_forward_toggle" then self:_cycleSpeed(1)
  elseif pressed and action=="menu" and self.mode=="field" then
    Route.cancel(self)
    self:press("start")
  end
end

function Game5:touchpressed(id,x,y)
  if self.touchControls and id~="companion" then
    self:fitPad()
    if self.touchControls:touchpressed(id,x,y) then return end
  end
  self:pointer(x,y)
end
local function drag(self,x,y)
  local screen=self.mode=="services" and self.service and self.service.screen
  if not (screen and screen.drag) then return end
  local sx,sy=Preferences.touch(x,y,self.dualScreen,false)
  if sx then screen.drag(self,sx/2,sy/2) end
end

local function lift(self)
  local screen=self.mode=="services" and self.service and self.service.screen
  if screen and screen.lift then screen.lift(self) end
end

function Game5:touchmoved(id,x,y)
  if self.touchControls and self.touchControls:touchmoved(id,x,y) then return end
  drag(self,x,y)
end
function Game5:touchreleased(id,x,y)
  if self.touchControls then self.touchControls:touchreleased(id,x,y) end
  lift(self)
end
function Game5:mousepressed(x,y,button,istouch)
  if button==1 and not istouch then self:pointer(x,y) end
end
function Game5:tiltStep()
  if self.mode~="field" or self.script then return end
  self:notice("Tilt   "..Tilt.cycle(self.host))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
  return true
end
function Game5:zoomStep(dir)
  if self.mode~="field" or self.script then return end
  Preferences.zoom(self.host,dir)
  self.field.zoom=Preferences.scale()
  self:notice("Zoom   "..Zoom.label(self.host))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
end
function Game5:wheelmoved(_,y)
  if y~=0 then self:zoomStep(y>0 and 1 or -1) end
end
function Game5:keypressed(key,isrepeat)
  if self.done or self.leaving or self.paused or self.castleDemo then return end
  if self.credits or self.cruise or self.musical then
    if not isrepeat then Input:keypressed(key) end
    return
  end
  if not Input.captureArmed and not (Input.keyBindings and Input.keyBindings[key]) then
    if key=="f1" then return self:quickSave() end
    if key=="f2" then return self:quickLoad() end
    if key=="f3" then
      if isrepeat then return end
      return self:exportSave()
    end
    if key=="f6" then return self:toggleScreens() end
    local hot=Input.hotkeyKey(key)
    if hot=="1" or hot=="0" then
      return self:_cycleSpeed(hot=="1" and 1 or -1)
    end
    if hot=="3" then return self:tiltStep() end
    if hot=="4" then return self:zoomStep() end
    if key=="-" or key=="kp-" then return self:zoomStep(-1) end
    if key=="=" or key=="+" or key=="kp+" then return self:zoomStep(1) end
    if DSPipelines.hotkey(self,key,self.mode=="field" and not self.script,self.host) then return end
  end
  Input:keypressed(key)
end
function Game5:joystickadded() Input:joysticksChanged() end
function Game5:joystickremoved()
  Input:joysticksChanged()
  Input:reset()
  Route.cancel(self)
  if self.touchControls then self.touchControls:joystickremoved() end
end
for name,handler in pairs(require("src.core.ds.Controls")) do Game5[name]=handler end
function Game5:mousemoved(x,y)
  if love.mouse.isDown(1) then drag(self,x,y) end
end
function Game5:mousereleased(_,_,button)
  if button==1 then lift(self) end
end

function Game5:focus(f)
  if self.done then return end
  self.paused=not f and not os.getenv("POKEPORT_DRIVER")
  if self.paused then DeferredWrite.flush("options") end
  self.audio:pause(self.paused)
  self.pending,self.skinSpeed,self.pendingTap,self.musicalTap=nil,nil,nil,nil
  Route.cancel(self)
  if self.touchControls then self.touchControls:reset() end
  Input:reset()
end
Game5.visible=Game5.focus
function Game5:onResume() self:focus(true) end

-- A failed constructor can leave just the first canvas, or audio without
-- a display. Continue tearing down the other owners if one release fails.
local function cleanup(fn,owner)
  local ok,err=pcall(fn,owner)
  if not ok then Logger.warn("Unova session cleanup failed: %s",err) end
end

function Game5:reset()
  if self.done then return end
  self.done=true
  self.clock:endFrame()
  if self.unionRoom then cleanup(UnionPlaza.close,self) end
  if self.credits then releaseCredits(self) end
  if self.musical then releaseMusical(self,true) end
  if self.castleDemo then cleanup(require("src.core.game5.field.CastleDemo").release,self) end
  if self.cruise then cleanup(require("src.core.game5.field.Cruise").release,self) end
  if self.field and self.field.departure then
    cleanup(require("src.core.game5.field.RelicExit").release,self)
  end
  if self.field then cleanup(Story.clearStreet,self) end
  cleanup(Lifecycle.close,self)
  DeferredWrite.flush("options")
  if self.audio then cleanup(self.audio.stop,self.audio) end
  cleanup(Preferences.reset)
  if self.touchControls then
    self.touchControls:setHotkeyHandler(nil)
    cleanup(self.touchControls.reset,self.touchControls)
    self.touchControls:keepClear()
  end
  cleanup(FieldLayer.release,self)
  for _,key in ipairs({"canvas","depth","bottom"}) do
    local canvas=self[key]
    if canvas then cleanup(canvas.release,canvas) end
  end
  Input:reset()
  -- Drop the cartridge, its cached graphics and any suspended script.
  -- Keep the launcher callback and clock for another load on this host.
  for key in pairs(self) do
    if key~="done" and key~="returnToLauncher" and key~="input" and key~="clock" and key~="version" then self[key]=nil end
  end
  self.time=0
end
require("src.mods.DSInput").install(Game5)

return Game5
