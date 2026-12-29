-- The Boxes without a display: keys, taps and drags, with the frames between.
local Screens=require("tests.gen4.support.screens")
local Boxes={}
Boxes.__index=Boxes

-- For other tests: keys for a Box that is already there. It has to fade in
-- first, and every key moves something.
function Boxes.press(pc,...)
  for _,key in ipairs({false,...}) do
    if key then pc:action(key) end
    for _=1,90 do if not pc.closed then pc:update(1/30) end end
  end
end

-- opts: dual, over (called when it closes), game (more fields for the game).
function Boxes.open(cart,p,mode,opts)
  opts=opts or {}
  local heard={}
  local game={cart=cart,player=p,dualScreen=opts.dual,screen=function() end,time=0,
    dialogue=require("src.core.game4.Dialogue").new(cart),font=require("src.core.game4.Font").new(cart),
    hud={message=function() end,focusIndicator=function() end},
    audio={effect=function(_,id) heard[#heard+1]=id end,cry=function() end}}
  function game:effect(id) self.audio:effect(id) end
  for name,value in pairs(opts.game or {}) do game[name]=value end
  local self=setmetatable({game=game,heard=heard},Boxes)
  self.pc=require("src.core.game4.field.PC").new(game,function() self.over=true end,mode)
  -- A pen that goes along a path, one point each frame, and is lifted.
  local pen={}
  function pen:press(x,y) self.x,self.y=x,y end
  function pen:held()
    local at=self.path and table.remove(self.path,1)
    if not at then return end
    self.x,self.y=at[1],at[2]
    return self.x,self.y
  end
  self.pc.stylus=pen
  self:run()
  return self
end
function Boxes:run(frames)
  for _=1,frames or 90 do
    if self.over then return self end
    self.game.time=self.game.time+1/30
    self.pc:update(1/30)
  end
  if love.graphics then self.pc:draw() end
  return self
end
function Boxes:keys(...)
  for _,key in ipairs({...}) do
    if self.over then return self end
    self.pc:action(key)
    self:run()
  end
  return self
end
function Boxes:tap(x,y,frames)
  self.pc:pointer(x,y)
  return self:run(frames)
end
-- From one place to another, with time for the panels on the way.
function Boxes:drag(x,y,...)
  local path={}
  for _,to in ipairs({...}) do for _=1,45 do path[#path+1]=to end end
  self.pc.stylus.path=path
  self.pc:pointer(x,y)
  return self:run(#path+120)
end
-- What a window says, on one line.
function Boxes:says(window) return (self.pc.words[window] or ""):gsub("%s+"," ") end
function Boxes:asked(id,window,vars)
  return self.pc.words[window or "low"]==self.game.dialogue:message(25,id,vars)
end
function Boxes:sound() return self.heard[#self.heard] end

-- Where a slot of the Box and the party's two panels are.
function Boxes.slot(i) return 24+i%6*24,48+math.floor(i/6)*24 end
return Boxes
