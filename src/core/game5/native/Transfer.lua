-- The original cartridge handles the Lab event, Relocator password, PC
-- storage and saving. This is the optional local Download Play partner.
local Donor=require("src.core.game5.native.Donor")
local Slingshot=require("src.core.game5.native.Slingshot")
local Input=require("src.core.Input")
local Transfer={}
Transfer.__index=Transfer
local floor=math.floor
local white={color={1,1,1},shadow={0.10,0.12,0.18}}
local center={color=white.color,shadow=white.shadow,align="center"}
local errors={
  [-1]="Check the batch size and score.",[-2]="Make room in your PC Boxes.",
  [-3]="Save your game in this slot first.",[-4]="Incompatible Pokémon.",
  [-5]="A Pokémon is already present.",[-6]="Pokémon conversion failed.",
  [-7]="Save failed. Check your PC Boxes.",
}

function Transfer.ready(game)
  local f=game.native and game.native.frame
  return f and not (game.peer or game.loading or game.saving or game.request or game.localAction
      or game.problem or game.leaving or game.donorFrames) and f.donor_status==1
      and (f.donor_mode==1 or f.donor_mode==2)
end

function Transfer.observe(game)
  local f=game.native.frame
  local status=tonumber(f.donor_status)
  if status==game.donorStatus then return end
  local before=game.donorStatus or 0
  game.donorStatus=status
  local message=errors[status]
  if status==1 and before>=0 and not game.peer then message="F4   Connect a local donor"
  elseif status==3 and f.donor_saved>0 then message=("Saved to PC Boxes: %d"):format(f.donor_saved) end
  if message then game:notice(message) game.hintTime=5 end
end

local function loadFile(file)
  local ext=file:getFilename():lower():match("%.([a-z0-9]+)$")
  if ext~="lua" and ext~="pk4" then return nil,"Use an HG .lua or boxed .pk4." end
  local size=file:getSize()
  if not size or size<=0 or size>Donor.limit then return nil,"Invalid donor file size." end
  if not file:open("r") then return nil,"Could not open donor file." end
  local ok,data=pcall(file.read,file,size)
  file:close()
  if not ok or not data or #data~=size then return nil,"Could not read donor file." end
  return {data=data,extension=ext}
end

function Transfer.request(game,file)
  if not Transfer.ready(game) or game.menu.recomp then
    return game:notice("Wait for the Lab or Relocator.")
  end
  local incoming
  if file then
    local ok,record,why=pcall(loadFile,file)
    if not ok or not record then
      local msg=why or "Could not read donor file."
      if game.donor then game.donor.message=msg else game:notice(msg) end
      return
    end
    incoming=record
  end
  if game.native.busy then
    game.pendingDonor=game.pendingDonor or {}
    if incoming then table.insert(game.pendingDonor,incoming) end
    return
  end
  return Transfer.open(game,incoming and {incoming} or {})
end

function Transfer.open(game,files)
  game.pendingDonor=nil
  if not Transfer.ready(game) or game.menu.recomp then return end
  if not game.donor then
    local ok,art=pcall(function()
      return require("src.core.game5.native.TransferArt").new(game)
    end)
    if not ok then
      print("Black donor artwork: "..tostring(art))
      return game:notice("Re-import the original cartridge.")
    end
    game:clearInput()
    game.audio:pause(true)
    game.hint,game.hintTime=nil,nil
    game.donor=setmetatable({game=game,art=art,lab=game.native.frame.donor_mode==1,
      phase="choose",rows={},known={},picked={},index=1,selected={},ticks=0,
      handle=game.native.handle,slot=game.native.frame.slot},Transfer)
  end
  for _,file in ipairs(files) do game.donor:add(file) end
end

function Transfer:add(file)
  if self.phase~="choose" then return end
  local list,err=Donor.read(self.game.cart,file.data,file.extension,self.lab and 1 or 2)
  if not list then self.message=err return end
  local first=#self.rows+1
  local blocked
  for _,row in ipairs(list) do
    if row.reason then blocked=blocked or row.reason
    elseif not self.known[row.key] and #self.rows<540 then
      self.known[row.key]=true
      self.rows[#self.rows+1]=row
    end
  end
  if #self.rows<first then
    self.message=blocked or (#self.rows>=540 and "Box list is full." or "Already in this list.")
    return
  end
  self.message=nil
  self.index=first
end

function Transfer:stop()
  if self.audio then self.audio:stop() self.audio=nil end
  local game=self.game
  game.donor=nil
  game:clearInput()
  game.audio:pause(game.paused or false)
  game.debt,game.audioDebt=0,0
end

function Transfer:submit()
  local game=self.game
  if not Transfer.ready(game) or game.native.handle~=self.handle or game.native.frame.slot~=self.slot then
    self:stop()
    return game:notice("The receiving game changed.")
  end
  local rows=self.play and self.play.caught or self.selected
  if #rows>game.native.frame.donor_space then
    self.message=errors[-2]
    return
  end
  Donor.write(game.native.input,rows,self.play and self.play.score or 0)
  game.donorFrames=2
  self:stop()
end

function Transfer:choose()
  local row=self.rows[self.index]
  if not row then return end
  if self.picked[row] then
    for i,selected in ipairs(self.selected) do
      if row==selected then table.remove(self.selected,i) break end
    end
    self.picked[row]=nil
  elseif #self.selected<6 then
    self.picked[row]=true
    table.insert(self.selected,row)
  else self.message="Choose up to six Pokémon." end
end

function Transfer:proceed()
  if self.lab and #self.selected~=6 then self.message="Choose six boxed Pokémon." return end
  if not self.lab and #self.selected==0 then self.message="Choose an eligible event Pokémon." return end
  if #self.selected>self.game.native.frame.donor_space then self.message=errors[-2] return end
  self.phase,self.yes="confirm",false
end

function Transfer:confirm()
  if not self.yes then
    if self.play then self:stop() else self.phase="choose" end
    return
  end
  if not self.lab or self.play then return self:submit() end
  self.phase,self.pointer,self.yes="play",nil,false
  self.audio=self.art:audio()
  self.audio:play(1000)
  self.play=Slingshot.new(self.selected,love.math.random,function(id) self.audio:effect(id) end)
  self.game:clearInput()
end

function Transfer:back()
  if self.phase=="play" then
    self.phase,self.yes,self.pointer="quit",false,nil
    self.play.grip=nil
    self.audio:pause(true)
  elseif self.phase=="quit" then
    self.phase="play"
    self.audio:pause(false)
  elseif self.phase=="confirm" and not self.play then self.phase="choose"
  else self:stop() end
end

local function page(self) return floor((self.index-1)/5)*5 end
function Transfer:action(key)
  self.message=nil
  if key=="b" then return self:back() end
  if self.phase=="confirm" or self.phase=="quit" then
    if key=="a" then
      if self.phase=="confirm" then return self:confirm() end
      if self.yes then self:stop() else self:back() end
    elseif key=="left" or key=="right" or key=="up" or key=="down" then self.yes=not self.yes end
  elseif self.phase=="choose" then
    if key=="a" then self:choose()
    elseif key=="start" or key=="dsstart" then self:proceed()
    elseif #self.rows>0 then
      local n=#self.rows
      if key=="up" then self.index=(self.index-2)%n+1
      elseif key=="down" then self.index=self.index%n+1
      elseif key=="left" then self.index=page(self)>0 and page(self)-4 or floor((n-1)/5)*5+1
      elseif key=="right" then self.index=page(self)+5<n and page(self)+6 or 1 end
    end
  end
end

function Transfer:point(id,x,y,drag)
  if self.phase=="play" then
    if self.pointer==id then self.play:drag(x,y)
    elseif not drag and not self.pointer then
      local compact=not self.game.dualScreen
      if compact and x<64 and y>=168 and not self.play.finished then return self:back() end
      if self.play:pull(x,y,compact) then self.pointer=id end
    end
  elseif not drag and (self.phase=="confirm" or self.phase=="quit") then
    if y>=144 and y<168 then self.yes=x<128 self:action("a") end
  elseif not drag and self.phase=="choose" then
    if y>=168 then
      self:action(x<80 and "start" or x<128 and "left" or x<176 and "right" or "b")
    elseif y>=24 and y<144 then
      local index=page(self)+floor(y/24)
      if self.rows[index] then self.index=index self:action("a") end
    end
  end
end

function Transfer:lift(id)
  if id==self.pointer and self.phase=="play" then
    self.play:release()
    self.pointer=nil
  end
end

function Transfer:update(dt)
  local game=self.game
  game.time=game.time+dt
  Input:step()
  local p=self.play
  if self.audio then self.audio:update(dt) end
  if self.phase=="play" then
    if Input:wasPressed("b") then return self:back() end
    if not self.pointer and Input:wasPressed("a") and p:pull(128,70) then
      self.pointer="pad"
      p:drag(128,115)
    end
    if self.pointer=="pad" then
      if not Input:isDown("a") then self:lift("pad")
      elseif p.grip then
        local dx=(Input:isDown("left") and 1 or 0)-(Input:isDown("right") and 1 or 0)
        local dy=(Input:isDown("up") and 1 or 0)-(Input:isDown("down") and 1 or 0)
        p:drag(p.grip.x+dx*dt*60,p.grip.y+dy*dt*60)
      end
    end
    self.ticks=self.ticks+dt*60
    while self.ticks>=1 do
      p:step()
      self.ticks=self.ticks-1
    end
    if p.finished and p.tick-p.finished>=75 then
      self.phase,self.yes="confirm",false
      self.audio:stopMusic()
    end
    return
  end
  for _,key in ipairs({"b","a","start","dsstart","up","down","left","right"}) do
    if Input:wasPressed(key) then
      game.audio:effect(key=="b" and 1361 or key=="a" and 1356 or 1352)
      return self:action(key)
    end
  end
end

function Transfer:focus(active)
  self.pointer=nil
  if self.play then self.play.grip=nil end
  if self.audio then self.audio:pause(not active or self.phase=="quit") end
end

local function block(font,text,y)
  for _,line in ipairs(font:wrap(text,240)) do
    font:draw(line,128,y,center)
    y=y+16
  end
end

function Transfer:draw(screen)
  local game,g=self.game,love.graphics
  if self.phase=="play" then
    if not game.dualScreen then return self.art:single(self.play) end
    return self.art:render(self.play,screen)
  end
  if screen==1 then
    if self.play then self.art:render(self.play,screen) else g.draw(game.textures[1]) end
    return
  end
  local ui,font,small=game.options,game.font,game.small
  ui:drawHeader(self.lab and "Poké Transfer" or "Relocator")
  local rows=self.play and self.play.caught or self.selected
  small:draw(("%d / 6"):format(#rows),207,6,white)
  if self.phase=="confirm" or self.phase=="quit" then
    if self.phase=="quit" then
      if not game.dualScreen then
        block(small,("Score  %d     Caught  %d / 6"):format(self.play.score,#rows),32)
      end
      block(font,game.text:get(72,9),58)
      block(small,"No Pokémon will be sent.",88)
    else
      for i,row in ipairs(rows) do self.art:icon(row,28+40*(i-1),46,game.time*60) end
      if self.play then
        block(small,("Score  %d     Caught  %d / 6"):format(self.play.score,#rows),70)
      end
      block(font,self.lab and not self.play and "Start the catching game?" or
        #rows==0 and "Return without any Pokémon?" or "Send this selection to Black?",91)
      block(small,"Your source file will stay unchanged.",116)
    end
    ui.buttons:draw(game.text:get(29,34),0,144,128,self.yes)
    ui.buttons:draw(game.text:get(29,35),128,144,128,not self.yes,true)
    if self.message then block(small,self.message,171) end
    return
  end
  local start=page(self)
  if #self.rows==0 then
    block(font,self.lab and "Drop a HeartGold RECOMP save or a decoded .pk4 box file here."
      or "Drop a decoded event .pk4 box file here.",38)
    block(small,self.lab and "Choose six Pokémon. Eggs and Pokémon with HM moves cannot transfer."
      or "Only eligible event Celebi, Raikou, Entei and Suicune can use the Relocator.",93)
  end
  for i=1,5 do
    local row=self.rows[start+i]
    if row then
      local active,y=start+i==self.index,24*i
      ui:drawBar(y,active,i%2==1 and 3 or 1,floor(game.time*60))
      local ink=ui.ink[active and 7 or 0]
      self.art:icon(row,19,y+10,game.time*60,false,.75)
      local label=row.nickname and row.nickname~="" and row.nickname or game.text:get(70,row.species)
      font:draw(label,35,y+4,ink)
      small:draw("Lv. "..row.level,134,y+6,ink)
      if self.picked[row] then small:draw("Selected",194,y+6,ink)
      else small:draw(row.ot,194,y+6,ink) end
    end
  end
  g.draw(ui.blurb,0,144)
  local row=self.rows[self.index]
  local hint=row and row.held and "Held items stay with the source file." or
    row and ("A   Select      Start   Continue      "..self.index.." / "..#self.rows) or "The source file stays unchanged."
  small:draw(self.message or hint,128,150,center)
  ui.buttons:draw(self.lab and "Play" or "Next",0,168,80,#self.selected>0)
  if #self.rows>5 then
    ui.buttons:draw("<",80,168,48,false)
    ui.buttons:draw(">",128,168,48,false)
  end
  ui.buttons:draw(game.text:get(9,66),176,168,80,false,true)
end

return Transfer
