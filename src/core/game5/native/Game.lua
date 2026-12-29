-- Full cartridge-backed Black session. Aletheia runs in a windowless game
-- core, while this object owns the DS controls, renderer and player profile.
local GameSpeed=require("src.core.GameSpeed")
local Zoom=require("src.render.Zoom")
local Controls=require("src.core.ds.Controls")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local ModSave=require("src.core.game5.ModSave")
local Client=require("src.core.game5.native.Client")
local Local=require("src.core.game5.native.Local")
local Audio=require("src.core.game5.native.Audio")
local Walk=require("src.core.game5.native.Walk")
local Bindings=require("src.core.game5.native.Bindings")
local Transfer=require("src.core.game5.native.Transfer")
local Single=require("src.core.game5.native.Single")
local Android=require("src.core.game5.native.Android")
local Microphone=require("src.core.game5.native.Microphone")
local Input=require("src.core.Input")
local SaveData=require("src.core.SaveData")
local Preferences=require("src.core.game4.Preferences")
local TouchControls=require("src.core.TouchControls")
local DeferredWrite=require("src.core.DeferredWrite")
local ffi=require("ffi")
local bit=require("bit")
local C=Client.bind()
local Game=setmetatable({},{__index=Controls})
Game.__index=Game
local hz=33513982/560190
local band,bor=bit.band,bit.bor
local function has(bits,mask) return band(bits,mask)~=0 end
local buttons={a=1,b=2,select=4,start=8,right=16,left=32,up=64,down=128,
  r=256,l=512,dsx=1024,dsy=2048,dsstart=8}
local menuKeys={"start","dsstart","b","a","select","up","down","left","right"}
local menuAction={a="z",b="x",start="escape",dsstart="escape"}

function Game.new(paths,rom)
  return setmetatable({paths=paths,rom=rom,time=0,mode="opening",input=Input,
    android=love and love.system and love.system.getOS and love.system.getOS()=="Android",
    field={},menu={},latch={},debt=0,audioDebt=0,loading=true},Game)
end

Game.configureDSBindings=Bindings.configure
Game.modSaveContext=ModSave.current

function Game:load()
  self.host=SaveData.loadOptions()
  -- The dedicated dual-screen shortcut overrides just this launch.
  -- Leave the layout selected in RECOMP alone until the player changes it.
  self.dualScreen=os.getenv("POKEPORT_BLACK_DUAL")=="1"
    or type(self.host.game5)~="table" or self.host.game5.dualScreen~=false
  self.cart=require("src.import.gen5.Cart").cached()
  local Font=require("src.core.game5.Font")
  self.font,self.small=Font.new(self.cart),Font.new(self.cart,1)
  self.text=require("src.core.game5.Text").new(self.cart)
  self.options=require("src.core.game5.Options").new(self.cart,self.font)
  Input:init(true)
  Bindings.apply(self.host)
  Input:reset()
  self.touchControls=TouchControls
  TouchControls:init()
  TouchControls:setHotkeyHandler(function(action,down) self:skinAction(action,down) end)
  self:applyDisplay()
  self.screens,self.textures={},{}
  self.canvas=love.graphics.newCanvas(512,384,{dpiscale=1})
  self.bottom=love.graphics.newCanvas(512,384,{dpiscale=1})
  self.canvas:setFilter("nearest","nearest")
  self.bottom:setFilter("nearest","nearest")
  for i=1,2 do
    self.screens[i]=love.image.newImageData(256,192)
    self.textures[i]=love.graphics.newImage(self.screens[i])
    self.textures[i]:setFilter("nearest","nearest")
  end
  local ok,err=pcall(function()
    local paths,why=Client.prepare(self.paths,self.rom)
    if not paths then self.problem=why return end
    self.native=Client.new(paths,self.screens)
    self.scripted=os.getenv("POKEPORT_DRIVER")~=nil
  end)
  self.audio=Audio.new(self)
  if not ok then self:failed(err) end
  if self.native then
    DSHost.start(self,"black")
    DSHost.ready(self)
  end
end

function Game:failed(err)
  Microphone.clear(self)
  if self.donor then self.donor:stop() end
  print("Black: "..tostring(err).." ("..tostring(self.paths.log)..")")
  Local.release(self)
  if self.native then self.native:close() self.native=nil end
  self.audio:pause(true)
  self.problem="Black stopped. See the session log in saves/black/full."
end

function Game:applyAudio() self.audio:apply() end

function Game:applyDisplay()
  -- Use the DS compositor but keep Black's layout independent of HeartGold.
  local opts=setmetatable({dualScreen=self.dualScreen},{__index=self.host})
  Preferences.apply(opts)
  if self.touchControls then
    self.touchControls:applyOptions(Preferences.touchControls(self.host,5))
    self:fitPad()
  end
  self.field.zoom=Preferences.scale()
end

function Game:writeOptions()
  DeferredWrite.cancel("options")
  -- The launcher and the save system can have updated these since boot.
  local disk=SaveData.loadOptions()
  for _,key in ipairs({"saveSlots","cartSlots","playthroughIds"}) do self.host[key]=disk[key] end
  local saved=SaveData.saveSessionOptions(self.host)
  if not saved then self:notice("Could not save options.") end
  return saved
end

function Game:notice(text)
  self.hint,self.hintTime=text,1.3
end

local function defaultSpeed(game)
  local override=game.skinSpeed or game.speedOverride
  if override then return GameSpeed.clamp(override) end
  -- Keep the movie synced to its score unless speed was explicitly changed.
  if game.mode=="opening" then return game.titleSpeed or 1 end
  return GameSpeed.clamp(game.host[GameSpeed.optionKey(game:speedCategory())])
end

function Game:logicSpeed()
  return DSHost.speed(self,defaultSpeed)
end

function Game:speedCategory()
  if self.mode=="battle" then
    local f=self.native.frame
    return f.battle_screen>0 and (f.battle_busy==0 or f.battle_screen>=190)
      and "menu" or "battle"
  end
  return self.mode=="menu" and "menu" or "overworld"
end

function Game:_cycleSpeed(dir)
  local speed=GameSpeed.step(self.host[GameSpeed.optionKey(self:speedCategory())],dir)
  if self.mode=="opening" then self.titleSpeed=speed end
  for _,category in ipairs(GameSpeed.CATEGORIES) do
    self.host[GameSpeed.optionKey(category)]=speed
  end
  self:notice("Game speed   "..GameSpeed.levelLabel(speed))
  self:writeOptions()
end

function Game:quickSaveAllowed()
  local f=self.native and self.native.frame
  return f and has(f.flags,C.BLACK_FREE)
    and not has(f.flags,bor(C.BLACK_MOVING,C.BLACK_EVENT,C.BLACK_BATTLE,C.BLACK_WRITING,C.BLACK_X_MENU,C.BLACK_SPECIAL_MAP))
    and not (self.request or self.localAction or self.saving or self.menu.recomp or self.route or self.loading)
end

function Game:quickSave()
  if self:quickSaveAllowed() then self.request=C.BLACK_SAVE
  else self:notice("Stand still in the field to save.") end
end

function Game:quickLoad()
  if self:quickSaveAllowed() then self.request=C.BLACK_LOAD
  else self:notice("Stand still in the field to load.") end
end

function Game:gift(file)
  if not self:quickSaveAllowed() then return self:notice("Return to the field first.") end
  if file:getSize()~=204 then return self:notice("Expected a Gen 5 Wonder Card.") end
  local data=file:read(204)
  if type(data)~="string" or #data~=204 then return self:notice("Cannot read the card.") end
  return self:receiveCard(data)
end

function Game:dropMicrophone(file)
  Microphone.drop(self,file)
end

function Game:dropDonor(file,filename)
  local ext=filename:lower():match("%.([a-z0-9]+)$")
  if (ext~="lua" and ext~="pk4") or not Transfer.ready(self) then return false end
  Transfer.request(self,file)
  return true
end

function Game:dropSkin(file)
  return require("src.core.game5.native.Skins").drop(self,file)
end

function Game:receiveCard(data)
  if not self:quickSaveAllowed() then return self:notice("Return to the field first.") end
  if not require("src.core.game5.native.Gifts").valid(data) then
    return self:notice("Invalid Wonder Card.")
  end
  self.native:card(data)
  self.request=C.BLACK_GIFT
end

function Game:atTitleMenu()
  return self.native and not (self.request or self.localAction or self.saving or self.menu.recomp or self.loading)
    and has(self.native.frame.flags,C.BLACK_TITLE_MENU)
end

function Game:importSave(file)
  if self.androidFile then return end
  return self:importSavePath(file:getFilename(),file:getSize())
end

function Game:importSavePath(path,size)
  if not self:atTitleMenu() then return self:notice("Drop the save at the New Game menu.") end
  if size~=524288 or not self.native:importPath(path) then
    return self:notice("Expected a 512 KiB Black .sav file.")
  end
  self.request=C.BLACK_IMPORT
end

function Game:exportSave()
  if not (self:atTitleMenu() or self:quickSaveAllowed()) then
    return self:notice("Export at the title or in the field.")
  end
  self.request=C.BLACK_EXPORT
end

local saves={
  [-4]="A save already exists.",[-3]="No usable save.",[-2]="Cannot save or load here.",
  [-1]="Save failed.",[1]="Saving…",[2]="Game saved.",[3]="Loading…",
}
local gifts={[-3]="The album is full.",[-2]="Card already received.",[-1]="Invalid Wonder Card."}
local transfers={
  [-1]="Not a valid Black save.",[-2]="This save is from another game.",
  [-3]="Cannot read the save.",[-4]="Cannot write the save.",[-5]="Export already exists.",
  [-6]="Try again at the title menu.",[-7]="Save your game first.",
  [2]="Last save copied to saves/exports.",
}

function Game:syncMode()
  local frame=self.native.frame
  self.mode=not has(frame.flags,C.BLACK_IN_GAME) and "opening"
    or has(frame.flags,C.BLACK_BATTLE) and "battle"
    or has(frame.flags,C.BLACK_X_MENU) and "menu"
    or has(frame.flags,C.BLACK_FIELD) and (has(frame.flags,C.BLACK_FREE) and "field" or "event")
    or "menu"
  self.saving=frame.save_status==1 or has(frame.flags,C.BLACK_WRITING)
end

-- At high speed the newest simulated field can be several steps ahead of
-- the picture. Keep the camera and zoom used by the last rendered frame.
-- The native renderer applies each zoom request to the following frame.
local function displayFrame(core)
  local f=core.frame
  if f.video>0 then
    core.displayFrame=core.displayFrame or ffi.new("BlackFrame")
    ffi.copy(core.displayFrame,f,ffi.sizeof(f))
    core.displayZoom=core.nextZoom or 1
  end
  core.nextZoom=has(f.flags,C.BLACK_FREE) and core.input.zoom/4096 or 1
end

function Game:received()
  local frame=self.native.frame
  self.loading=frame.save_status==3 or frame.save_status==4
  if self.loading then
    Single.reset(self)
    self:clearInput()
    self.audio:flush()
    self.debt,self.audioDebt=0,0
  end
  self.time=self.time+1/hz
  self:syncMode()
  if saves[frame.save_status] then self:notice(saves[frame.save_status]) end
  if frame.gift_status~=-100 then
    self:notice(gifts[frame.gift_status] or "Card received. Save, then visit a Center.")
    self.hintTime=4
  end
  if frame.dream_status~=0 then
    require("src.core.game5.native.Dream").result(self,frame.dream_status)
  end
  Transfer.observe(self)
  if frame.transfer~=0 then
    if frame.transfer==1 then
      self:clearInput()
      Single.reset(self)
    end
    self:notice(frame.transfer==1 and ("Imported into slot "..frame.slot..".")
      or transfers[frame.transfer] or "Transfer failed.")
    self.hintTime=3
    if self.androidFile then Android.result(self,frame.transfer) end
  elseif self.slot and self.slot~=frame.slot and frame.slot_count>1 then
    self:notice(("Save %d of %d"):format(frame.slot,frame.slot_count))
  end
  self.slot=frame.slot
  if not self.loading then self.audio:queue(self.native.sound,frame.samples) end
  displayFrame(self.native)
  if self.peer then displayFrame(self.peer) end
  if frame.video>0 then self.dirty=true end
  Walk.after(self,C)
  Lifecycle.received(self)
end

local function clearPen(game)
  game.pen,game.taps,game.liftFrames=nil,nil,nil
end

function Game:clearInput(keepClip)
  Microphone.clear(self,keepClip)
  self.latch={}
  clearPen(self)
  self.route,self.skinSpeed=nil,nil
  self.titleTap,self.choiceTap=nil,nil
  self.exitTime,self.closeTime=nil,nil
  self.pendingMenu,self.pendingExit=nil,nil
  Input:reset()
  if self.touchControls then self.touchControls:reset() end
end

function Game:toggleScreens(deferWrite)
  clearPen(self)
  Single.reset(self)
  self.dualScreen=not self.dualScreen
  if type(self.host.game5)~="table" then self.host.game5={} end
  self.host.game5.dualScreen=self.dualScreen
  self:applyDisplay()
  if not deferWrite then self:writeOptions() end
end

local function waiting(game)
  return game.native.busy or game.peer and game.peer.busy
end

function Game:openRecomp()
  if self.problem or self.menu.recomp or self.donor or self.donorFrames or self.request
      or self.localAction or self.loading or Local.saving(self) then return end
  if waiting(self) then self.pendingMenu=true return end
  self:clearInput()
  self.audio:pause(true)
  self.menu.recomp=require("src.core.game5.Recomp").new(self)
  self.audio:effect(1356)
end

function Game:closeRecomp()
  self.menu.recomp=nil
  Input:disarmCapture()
  Bindings.apply(self.host)
  self:clearInput()
  self.audio:pause(false)
  self.debt,self.audioDebt=0,0
end

function Game:leave(confirmed)
  if self.leaving then return end
  self.pendingMenu=nil
  if self.request or self.localAction or self.loading or self.donorFrames or
      self.native.frame.donor_status==2 or Local.saving(self) then
    self.exitTime=nil
    return self:notice("Wait for the game to finish.")
  end
  -- The outstanding reply can be the first indication of an in-game
  -- save. Drain it on the update thread before deciding whether to exit.
  if waiting(self) then self.pendingExit=confirmed or false return end
  if self.peer and has(bor(self.native.frame.flags,self.peer.frame.flags),C.BLACK_SPECIAL_MAP) then
    self.exitTime=nil
    return self:notice("Leave the activity on both screens first.")
  end
  if not confirmed and not self.exitTime and (self.peer or has(self.native.frame.flags,C.BLACK_IN_GAME)) then
    self:notice(self.peer and "F10 again to close both without saving." or "F10 again to leave without saving.")
    self.hintTime,self.exitTime=3,3
    return
  end
  self.leaving=true
  self.returnToLauncher()
end

function Game:menuStep(dt)
  self.time=self.time+dt
  Input:step()
  local menu=self.menu.recomp
  if not menu:captureInput() then
    for _,button in ipairs(menuKeys) do
      if Input:wasPressed(button) then
        self.exitTime=nil
        menu:action(menuAction[button] or button)
        break
      end
    end
  end
  if not self.menu.recomp and not self.donor then self:closeRecomp() end
end

-- A title menu row is 3 tiles high except for the 14-tile Continue
-- card. The game scrolls these rows as it moves the cursor. Ask it
-- to make each move, waiting for selection to settle before confirming.
local function titleRow(f,x,y,layer)
  if x<24 or x>=228 or y<0 or y>=192 then return end
  -- Single-screen commands include rows outside the native viewport.
  if layer and layer.titleIndex then return layer.titleIndex end
  local top=f.title_y
  for i=0,f.title_cursor-1 do top=top-(f.title_rows[i]==0 and 112 or 24) end
  for i=0,7 do
    local kind=f.title_rows[i]
    if kind>=8 then break end
    local h=kind==0 and 112 or 24
    if y>=top and y<top+h then return i end
    top=top+h
  end
end

local function titleKeys(self)
  local tap=self.titleTap
  local f=self.native.frame
  if f.root~=88 or f.frame-tap.start>150 then self.titleTap=nil return 0 end
  if f.frame<tap.next then return 0 end
  if not self:atTitleMenu() then return 0 end
  if f.title_cursor==tap.index then
    self.titleTap=nil
    self.latch.a=3
    return 1
  end
  tap.next=f.frame+12
  return f.title_cursor<tap.index and 128 or 64
end

function Game:keys()
  if self.androidFile then return 0 end
  local held=0
  DSHost.step(self,1/hz)
  Input:step()
  local frame=self.native.frame
  local fieldMenu=has(frame.flags,C.BLACK_X_MENU)
  if has(frame.flags,C.BLACK_RECOMP_BUTTON) and (Input:wasPressed("select")
      or frame.overlay==68 and (Input:wasPressed("l") or Input:wasPressed("r"))) then
    self:openRecomp()
    return 0
  end
  for name,mask in pairs(buttons) do
    if Input:wasPressed(name) then self.latch[name]=math.max(self.latch[name] or 0,3) end
    local ticks=self.latch[name] or 0
    if ticks>0 or Input:isDown(name) then
      if name=="start" and (self.mode=="field" or fieldMenu or self.mode=="event") then mask=1024 end
      held=bor(held,mask)
      if ticks>0 then self.latch[name]=ticks-1 end
    end
  end
  if held~=0 then
    self.titleTap,self.choiceTap=nil,nil
    self.exitTime,self.closeTime=nil,nil
  elseif self.titleTap then return titleKeys(self)
  elseif self.choiceTap then return Single.choiceKeys(self,frame) end
  return held
end

function Game:submit(draw,sound)
  local req=self.native.input
  Microphone.frame(self)
  req.flags=bor(draw and C.BLACK_VIDEO or 0,sound and 0 or C.BLACK_HOLD_AUDIO,self.request or 0)
  if DSHost.active(self) then req.flags=bor(req.flags,C.BLACK_MODS) end
  req.zoom=math.floor(self.field.zoom*4096+0.5)
  if self.donorFrames then
    -- One neutral sample submits the batch. The next one reads the
    -- receiving game's decision without reusing the confirmation tap.
    req.buttons=0
    local sent,err=self.native:send()
    req.donor_action,req.donor_count,req.donor_score=0,0,0
    ffi.fill(req.donor,ffi.sizeof(req.donor))
    self.donorFrames=self.donorFrames==2 and 1 or nil
    if not sent then self:failed(err) end
    return sent
  end
  req.buttons=self:keys()
  if self.menu.recomp then return false end
  if req.buttons~=0 and req.buttons~=2 then self.route=nil end
  req.buttons=bor(req.buttons,Walk.input(self,req,C))
  -- Keep rapid clicks distinct even if both arrive between native samples.
  -- The stylus must be lifted for the game to register a second touch.
  local pen=self.taps and self.taps[1]
  if pen and pen.released and pen.frames>=4 then
    table.remove(self.taps,1)
    self.liftFrames=2
  end
  if self.liftFrames then
    self.liftFrames=self.liftFrames-1
    if self.liftFrames==0 then self.liftFrames=nil end
  elseif pen then
    req.flags=bor(req.flags,C.BLACK_TOUCH)
    req.touch_x,req.touch_y=pen.x,pen.y
    -- Feeling Check samples a resistive screen. Two contacts yield one
    -- point between the thumbs. Mouse users can add the other thumb
    -- with the right button or the mapped A button on a trackpad.
    if self.native.frame.overlay==101 then
      local second=pen.second
      if second then
        req.touch_x=math.floor((pen.x+second.x)/2)
        req.touch_y=math.floor((pen.y+second.y)/2)
      elseif pen.x<85 and (pen.mirror or has(req.buttons,1)) then
        req.touch_x=127
      end
    end
    pen.frames=pen.frames+1
  end
  self.request=nil
  if self.peer then
    local sent,err=Local.send(self,draw)
    if not sent then self:failed(err) return false end
  end
  local sent,err=self.native:send()
  if not sent then self:failed(err) end
  return sent
end

function Game:update(dt)
  if self.paused or self.problem or self.leaving then return end
  DeferredWrite.tick()
  dt=math.min(dt,0.1)
  if self.androidFile and Android.poll(self,dt) then return end
  if self.closeTime then
    self.closeTime=self.closeTime-dt
    if self.closeTime<=0 then self.closeTime=nil end
  end
  if self.exitTime then
    self.exitTime=self.exitTime-dt
    if self.exitTime<=0 then self.exitTime=nil end
  end
  if self.hintTime then
    self.hintTime=self.hintTime-dt
    if self.hintTime<=0 then self.hint,self.hintTime=nil,nil end
  end
  if self.donor then return self.donor:update(dt) end
  if self.menu.recomp then return self:menuStep(dt) end
  local start=love.timer.getTime()
  local speed=self:logicSpeed()
  -- A driver observes exactly one frame per step. In normal play the
  -- presentation rate and the cartridge's 59.826 Hz clock are independent.
  local real=self.scripted and 1 or dt*hz
  self.debt=math.min(self.debt+real*speed,math.max(6,2*speed))
  self.audioDebt=math.min(self.audioDebt+real,5)
  local drawn=false
  while true do
    if waiting(self) then
      local wait=self.scripted and 30000 or self.loading and 0 or 6
      if self.native.busy then
        local ready,err=self.native:receive(wait)
        if err then return self:failed(err) end
        if not ready then return end
      end
      if self.peer and self.peer.busy then
        local ready,err=self.peer:receive(wait)
        if err then return self:failed("Partner: "..err) end
        if not ready then return end
      end
      self:received()
      if self.androidFile and self.androidFile.timeout then return end
      if self.pendingExit~=nil then
        local confirmed=self.pendingExit
        self.pendingExit=nil
        return self:leave(confirmed)
      end
      if self.pendingDonor then return Transfer.open(self,self.pendingDonor) end
      if self.pendingMenu then
        self.pendingMenu=nil
        return self:openRecomp()
      end
      drawn=drawn or self.native.frame.video>0
      if self.scripted or self:logicSpeed()~=speed then self.debt=0 return end
    end
    if self.localAction then Local.apply(self) end
    if self.debt<1 or love.timer.getTime()-start>0.013 then break end
    local sound=self.audioDebt>=1
    if not self:submit(not drawn,sound) then break end
    self.debt=self.debt-1
    if sound then self.audioDebt=self.audioDebt-1 end
  end
end

local white={color={1,1,1},shadow={0.09,0.12,0.18},align="center"}
local function display(self,i,target)
  local g=love.graphics
  g.setCanvas(target)
  g.origin()
  g.scale(2)
  g.clear(0,0,0,1)
  g.setColor(1,1,1,1)
  if self.problem or self.loading then
    if i==1 then
      local text=self.problem or (self.paths.rom and "Preparing Pokémon Black…" or "Starting Pokémon Black…")
      local lines=self.font:wrap(text,232)
      for n,line in ipairs(lines) do self.font:draw(line,128,82+16*(n-1),white) end
      if self.problem then self.small:draw(self.android and "Tap to return to launcher" or "Esc   Return to launcher",128,151,white) end
    end
  elseif self.donor then self.donor:draw(i)
  elseif i==2 and self.menu.recomp then self.menu.recomp:draw()
  else
    if self.dualScreen then g.draw(self.textures[i]) else Single.draw(self) end
    local f=self.native.frame
    -- Preserve the game's own shortcut toggle and return button in
    -- Options. Its sixth row is free. The X menu uses the footer.
    local shown=self.native.displayFrame or f
    if i==2 and has(shown.flags,C.BLACK_RECOMP_BUTTON) then
      local y=shown.overlay==68 and 144 or 168
      self.options.buttons:draw("RECOMP",0,y,88,false)
      self.small:draw("F5 / Select",125,y+6,white)
    end
    if i==1 and self.mode=="field" and self.route then Walk.draw(self) end
    if f.slot_count>1 and self:atTitleMenu() and f.title_rows[f.title_cursor]==0 then
      if i==2 then
        self.font:draw(("<   Save %d of %d   >"):format(f.slot,f.slot_count),128,81,white)
        self.small:draw("Left / Right    Change save",128,106,white)
      elseif not self.dualScreen then
        local y=Single.get(self).layout.titleArrow or f.title_y+50
        self.font:draw("<",12,y,white)
        self.font:draw(">",243,y,white)
      end
    end
  end
  if self.hint and (i==1 or not self.dualScreen) then
    local width=math.min(256,18+self.small:width(self.hint))
    g.setColor(0,0,0,0.78)
    g.rectangle("fill",256-width,0,width,20)
    self.small:draw(self.hint,256-math.floor(width/2),3,white)
  end
  g.setCanvas()
end

function Game:singleIndex()
  if self.loading or self.problem then return 1 end
  if self.donor then return 2 end
  if self.menu.recomp then return 2 end
  return Single.get(self).index
end

function Game:fitPad()
  if self.android then
    self.androidView=Android.fit(self)
    if self.androidView then return end
  end
  if not self.dualScreen then return self.touchControls:keepClear() end
  local x,y,s=Preferences.viewport(true)
  self.touchControls:keepClear(x,y+384*s,512*s,384*s)
end

local function hudViewport(game)
  local view=Preferences.hudViewport(game)
  local v=game.androidView
  if v then
    view.gameX,view.gameY=v.x+v.k*view.gameX,v.y+v.k*view.gameY
    view.gameWidth,view.gameHeight=v.k*view.gameWidth,v.k*view.gameHeight
    view.scale=v.k*view.scale
  end
  return view
end

function Game:draw()
  local g=love.graphics
  g.push("all")
  if self.dirty then
    for i=1,2 do self.textures[i]:replacePixels(self.screens[i]) end
    self.dirty=nil
  end
  local dual=self.dualScreen
  display(self,dual and 1 or self:singleIndex(),self.canvas)
  if dual then display(self,2,self.bottom) end
  g.origin()
  g.setColor(1,1,1,1)
  self:fitPad()
  local v=self.androidView
  if v then g.translate(v.x,v.y) g.scale(v.k) end
  Preferences.present(self.canvas,dual and self.bottom or nil)
  if v then Android.toolbar(self,v) end
  g.pop()
  DSHost.hud(self,hudViewport)
  self.touchControls:draw()
end

function Game:zoomStep(dir)
  if self.mode~="field" then return end
  Preferences.zoom(self.host,dir)
  self.field.zoom=Preferences.scale()
  self:notice("Zoom   "..Zoom.offsetLabel(self.host.zoom))
  DeferredWrite.schedule("options",function() self:writeOptions() end)
end

function Game:wheelmoved(_,y)
  if y~=0 then self:zoomStep(y>0 and 1 or -1) end
end

function Game:keypressed(key,isrepeat,scancode)
  -- The bundled Android SDL backend translates AC_BACK to Escape,
  -- while a physical Escape key remains a regular DS binding.
  local back=self.android and (key=="appback" or scancode=="acback")
  if self.problem then
    if back or key=="escape" or key=="return" then self.returnToLauncher() end
    return
  end
  if self.androidFile then return end
  if key~="f10" then self.exitTime,self.pendingExit=nil,nil end
  if key~="f9" then self.closeTime=nil end
  if back then
    if isrepeat then return end
    if self.donor then return self.donor:back() end
    if not self.menu.recomp then return self:openRecomp() end
    self.menu.recomp:action("x")
    if not self.menu.recomp and not self.donor then self:closeRecomp() end
    return
  end
  if self.donor then
    if key=="f4" or key=="escape" then
      if not isrepeat then self.donor:back() end
    else Input:keypressed(key) end
    return
  end
  if not Input.captureArmed and not Input.keyBindings[key] then
    if key=="m" and not self.menu.recomp and not self.loading and not isrepeat then
      self.micHeld=1
      return
    end
    -- Closing a profile or leaving the game must take two deliberate
    -- presses. A held key can repeat even while a warning is onscreen.
    if isrepeat and (key=="f9" or key=="f10") then return end
    if key=="f1" then return self:quickSave()
    elseif key=="f2" then return self:quickLoad()
    elseif key=="f3" then return self:exportSave()
    elseif key=="f4" and not self.menu.recomp and not isrepeat and Transfer.ready(self) then
      return Transfer.request(self)
    elseif key=="f5" then
      if self.menu.recomp then return self:closeRecomp() end
      return self:openRecomp()
    elseif key=="f6" then return self:toggleScreens()
    elseif key=="f7" and not self.dualScreen and not self.menu.recomp and not self.loading then
      if isrepeat then return end
      Single.toggle(self)
      clearPen(self)
      self.choiceTap=nil
      return
    elseif key=="f8" and not self.menu.recomp then return Local.request(self)
    elseif key=="f9" and not self.menu.recomp then return Local.finish(self)
    elseif key=="f10" then return self:leave()
    end
    local hot=Input.hotkeyKey(key)
    if hot=="1" or hot=="0" then return self:_cycleSpeed(hot=="1" and 1 or -1) end
    if hot=="4" then return self:zoomStep() end
    if key=="-" or key=="kp-" then return self:zoomStep(-1) end
    if key=="=" or key=="+" or key=="kp+" then return self:zoomStep(1) end
  end
  Input:keypressed(key)
end

function Game:keyreleased(key)
  if key=="m" then self.micHeld=nil end
  Controls.keyreleased(self,key)
end

function Game:joystickadded() Input:joysticksChanged() end
function Game:joystickremoved()
  Input:joysticksChanged()
  Input:reset()
  self.route=nil
  if self.touchControls then self.touchControls:joystickremoved() end
end

function Game:point(id,x,y,drag)
  self.exitTime,self.closeTime,self.pendingExit=nil,nil,nil
  if self.problem then if not drag then self.returnToLauncher() end return end
  if self.loading or self.androidFile then return end
  local px,py=x,y
  if self.androidView then
    x,y=Android.point(self,self.androidView,x,y,drag)
    if not x then return end
  end
  local dual=self.dualScreen
  local upper=dual and Preferences.touch(x,y,true,true)~=nil
    or not dual and self:singleIndex()==1
  local sx,sy=Preferences.touch(x,y,dual,upper)
  if not sx then return end
  sx,sy=math.floor(sx/2),math.floor(sy/2)
  if self.donor then
    if not upper then self.donor:point(id,sx,sy,drag) end
    return
  end
  if self.menu.recomp then
    if not upper and not drag then
      local p=self.menu.recomp:top()
      if p.dreamTap then return p:dreamTap(sx,sy) end
      self.menu.recomp:pointer(sx,sy)
      if not self.menu.recomp and not self.donor then self:closeRecomp() end
    end
    return
  end
  local f=self.native.frame
  local stroke
  if not dual then
    local v=Single.get(self)
    local contact=self.pen
    if contact and contact.id~=id then contact=contact.second end
    local screen,action
    screen,sx,sy,action,stroke=Single.map(v.layout,sx,sy,drag and contact and contact.stroke)
    if action then
      if drag or action=="none" then return end
      if action=="other" then
        clearPen(self)
        Single.toggle(self)
      elseif buttons[action] then
        self.latch[action]=4
      end
      return
    end
    upper=screen==1
  end
  if not upper and not drag and has(f.flags,C.BLACK_RECOMP_BUTTON) and
      ((has(f.flags,C.BLACK_X_MENU) and sx<88 and sy>=168) or
       (f.overlay==68 and sy>=144 and sy<168)) then
    return self:openRecomp()
  end
  if self:atTitleMenu() then
    if drag then return end
    local f=self.native.frame
    self.titleTap=nil
    if upper then
      if not dual and f.slot_count>1 and f.title_rows[f.title_cursor]==0
          and (sx<24 or sx>=228) and sy>=f.title_y and sy<f.title_y+112 then
        self.latch[sx<128 and "left" or "right"]=4
        return
      end
      local index=titleRow(f,sx,sy,stroke)
      if index then self.titleTap={index=index,start=f.frame,next=f.frame} end
    elseif f.slot_count>1 and f.title_rows[f.title_cursor]==0 and sy>=66 and sy<125 then
      self.latch[sx<128 and "left" or "right"]=4
    end
  elseif not upper then
    self.route=nil
    if self.pen and self.pen.id~=id and self.native.frame.overlay==101 then
      local second=self.pen.second
      if not drag and not second then
        self.pen.second={id=id,x=sx,y=sy,stroke=stroke}
      elseif second and second.id==id then
        second.x,second.y=sx,sy
      end
    elseif drag then
      if self.pen and self.pen.id==id then self.pen.x,self.pen.y=sx,sy end
    elseif not self.pen then
      self.taps=self.taps or {}
      if #self.taps>=3 then return end
      self.pen={id=id,x=sx,y=sy,frames=0,stroke=stroke}
      self.taps[#self.taps+1]=self.pen
    end
  elseif not drag and not self.touchControls:near(px,py) then
    if has(f.flags,C.BLACK_FIELD_CHOICE) then
      Single.choice(self,f,sx,sy)
    elseif self.mode=="field" then
      local k=self.native.displayZoom or self.field.zoom
      Walk.tap(self,128+(sx-128)/k,96+(sy-96)/k)
    else self.latch.a=4 end
  end
end

function Game:touchpressed(id,x,y)
  if self.androidFile then return end
  self:fitPad()
  if not self.touchControls:touchpressed(id,x,y) then self:point(id,x,y) end
end
function Game:touchmoved(id,x,y)
  self.touchControls:touchmoved(id,x,y)
  if self.donor then return self:point(id,x,y,true) end
  local pen=self.pen
  if pen and (pen.id==id or pen.second and pen.second.id==id) then self:point(id,x,y,true) end
end
function Game:lift(id,x,y)
  if self.donor then
    -- A short pull can end before a separate motion event arrives.
    if x and y and self.donor.pointer==id then self:point(id,x,y,true) end
    return self.donor:lift(id)
  end
  if self.pen and self.pen.id==id then
    self.pen.released=true
    self.pen=nil
  elseif self.pen and self.pen.second and self.pen.second.id==id then
    self.pen.second=nil
  end
end
function Game:touchreleased(id,x,y)
  self.touchControls:touchreleased(id,x,y)
  self:lift(id,x,y)
end
function Game:mousepressed(x,y,b,touch)
  if b==1 and not touch then self:point("mouse",x,y) end
  if b==2 and not touch and self.pen and self.native.frame.overlay==101 then self.pen.mirror=true end
end
function Game:mousemoved(x,y)
  if self.donor or self.pen and self.pen.id=="mouse" then self:point("mouse",x,y,true) end
end
function Game:mousereleased(x,y,b)
  if b==1 then self:lift("mouse",x,y) end
  if b==2 and self.pen then self.pen.mirror=nil end
end
function Game:skinAction(action,pressed)
  if action=="menu" and pressed then
    if self.menu.recomp then return self:closeRecomp() end
    self.route=nil
    self.latch.start=4
  elseif action=="fast_forward_hold" then self.skinSpeed=pressed and 4 or nil
  elseif pressed and action=="fast_forward_toggle" then self:_cycleSpeed(1) end
end

function Game:focus(active)
  self.paused=not active and not self.scripted
  if self.paused then DeferredWrite.flush("options") end
  self.audio:pause(self.paused or self.menu.recomp~=nil or self.donor~=nil)
  if self.donor then self.donor:focus(active) end
  -- The OS can deliver a file drop just before the focus-gained event.
  -- Release all held controls while retaining the player's WAV.
  self:clearInput(true)
  self.debt,self.audioDebt=0,0
end
Game.visible=Game.focus
function Game:onResume() self:focus(true) end

function Game:reset()
  if self.done then return end
  if self.donor then self.donor:stop() end
  self.done=true
  DSHost.close(self)
  DeferredWrite.flush("options")
  Input:disarmCapture()
  Input:applyBindings(self.host.bindings)
  self:clearInput()
  Local.release(self)
  if self.native then self.native:close() end
  if self.audio then self.audio:stop() end
  Preferences.reset()
  self.touchControls:setHotkeyHandler(nil)
  self.touchControls:keepClear()
  self.canvas:release()
  self.bottom:release()
  for i=1,2 do self.textures[i]:release() self.screens[i]:release() end
end

return Game
