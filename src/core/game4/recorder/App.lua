-- The Vs. Recorder (key item 465, vs_recorder_app.c): Battle Videos and the
-- Frontier record. The menu is on the touch screen, what was chosen above it.
-- A page is a function that goes on by one frame at every yield.
local Page = require("src.core.game4.frontier.Page")
local Art = require("src.core.game4.recorder.Art")
local Cursor = require("src.core.game4.recorder.Cursor")
local Save = require("src.core.game4.recorder.Save")
local Sound = require("src.core.game4.field.Sound")
local App = {}
App.__index = App
local yield=coroutine.yield
local texts,quiet=13,0x2A

-- after is called when it is closed. The Bag or the field shows again then.
-- mode is 0, or what a desk of the Global Terminal opens it for.
function App.open(game,after,mode)
  local self={scheme=Save.scheme(game.player),engines={},mode=mode or 0}
  for _,name in ipairs({"main","sub"}) do
    self.engines[name]={tint={},glass={0,31},cursor=Cursor.new(),lines={}}
  end
  self.main,self.sub=self.engines.main,self.engines.sub
  -- The main engine has the touch screen in the menu, the other on every page.
  self.lower,self.higher=self.main,self.sub
  Page.open(App,game,self,after or function() end)
  self.art=Art.new(game.cart,self.scheme)
  self:hush(true)
  self.run=coroutine.wrap(function()
    require("src.core.game4.recorder.Menu").run(self)
    Save.paint(self.p,self.scheme)
    self:hush(false)
    Sound.ambient(game)
    self:close()
  end)
  return self
end

-- The field's music goes on softly.
function App:hush(on)
  if self.audio and self.audio.fadeMusic then self.audio:fadeMusic(on and quiet or 127,0) end
end
function App:effect(id) if self.audio and self.audio.effect then self.audio:effect(id) end end
function App:text(id,...) return self.game.dialogue:message(texts,id,{...},true) or "" end

-- Which engine has the touch screen. It is the main one in the menu.
function App:flip(menu)
  self.lower,self.higher=menu and self.main or self.sub,menu and self.sub or self.main
end

-- ------- blending

local sets={
  all={"back","logo","words","bars","rows","extra","dots"},
  but={"back","logo","words","bars","rows","extra"}, -- all but the dots
  menu={"back","logo","bars","rows","extra"},        -- the text stays too
}
-- Blends some of an engine's palettes towards a colour, 0 to 16.
function App:blend(engine,what,level,color)
  for _,name in ipairs(sets[what] or {what}) do engine.tint[name]={color or self.art.pale,level} end
end

-- A panel over the background, 0 to 8 parts of it and 16 to 7 of what is
-- behind. True when it is all there, or gone.
function App:glaze(engine,out)
  local g=engine.glass
  local done=true
  if out then
    if g[1]>0 then g[1],done=g[1]-1,false end
    if g[2]<31 then g[2],done=g[2]+3,false end
  else
    if g[1]<8 then g[1],done=g[1]+1,false end
    if g[2]>7 then g[2],done=g[2]-3,false end
  end
  return done
end

-- The panels of a page come or go, and with two of them the buttons too.
function App:veil(engines,out,buttons)
  repeat
    local done=true
    for _,engine in ipairs(engines) do done=self:glaze(engine,out) and done end
    if engines[2] or buttons then
      self.fadeLevel=math.max(0,math.min(16,self.fadeLevel+(out and 2 or -2)))
      self:blend(self.sub,"rows",self.fadeLevel)
    end
    yield()
  until done
end

-- Both screens of a page come, and go again. A Box is not see-through.
function App:unfold(panel,buttons,lines)
  local main,sub=self.main,self.sub
  self.fadeLevel=16
  sub.panel,sub.buttons,sub.lines=panel,buttons,lines or {}
  self:turn({main,sub},false)
  sub.shown,self.at=true,nil
end
function App:fold()
  local main,sub=self.main,self.sub
  sub.shown=false
  if self.keyed then sub.cursor:hide() end
  self:turn({main,sub},true)
  main.paper,main.panel,sub.panel,sub.buttons,main.front,main.lines,sub.lines=nil,nil,nil,nil,nil,{},{}
end
function App:turn(engines,out)
  local main=self.main
  local front=main.front
  if out then
    main.shown,main.front=false,nil
    if main.paper then main.glass={8,7} end
    yield()
  end
  main.front=nil
  self:veil(engines,out)
  main.front=front
  if out then main.front=nil return end
  main.shown=true
  if main.paper then main.glass={16,0} end
end

function App:wait(frames) for _=1,frames do yield() end end
function App:dim(out)
  self:fade(out,1)
  repeat yield() until not self.fading
end

-- ------- input

-- Where the stylus came down in this frame, in DS pixels.
function App:touched(x,y,x2,y2) return Page.within(self.keys.touch,x,y,x2,y2) end
function App:any() return next(self.keys)~=nil end
function App:confirm(x,y)
  self:effect(1403)
  if x then self.lower.cursor:touch(x,y) end
end

-- One of the buttons of a page. spots are {x,y,x2,y2,dotX,dotY} with a name,
-- for one screen or for two. With buttons the dots show where one is: B is
-- the last, the arrows go through them from the first on. Answers with the name.
function App:press(spots)
  local keys,cursor=self.keys,self.lower.cursor
  local touch=keys.touch
  if touch then
    self.at,self.keyed=nil,nil
    cursor:hide()
    for _,spot in ipairs(spots) do
      if Page.within(touch,spot[1],spot[2],spot[3],spot[4]) then
        self:confirm(touch[1],touch[2])
        return spot.name
      end
    end
    return
  end
  local move=(keys.down or keys.right) and 1 or (keys.up or keys.left) and -1
  local at=math.min(self.at or spots.first or 1,#spots)
  if move then
    if self.keyed then at=(at-1+move)%#spots+1 end
    self.at,self.keyed=at,true
    cursor:show(spots[at][5],spots[at][6])
  elseif keys.a or keys.b then
    if keys.b then at=#spots end
    self.at,self.keyed=at,true
    self:confirm()
    return spots[at].name
  elseif self.keyed and not cursor.seen then
    self.at=at
    cursor:show(spots[at][5],spots[at][6])
  end
end

-- ------- frames

function App:frame(keys)
  if self.child then return end
  self.keys=keys
  self.run()
  if self.bars then self.bars:update() end
  self.main.cursor:update()
  self.sub.cursor:update()
end

-- A battle counts its own time.
function App:update(dt)
  if self.child then
    if not self.child:update(dt) then return end
    self.child=nil
  end
  Page.methods.update(self,dt)
end
function App:action(key)
  if self.child then return self.child:action(key) end
  Page.methods.action(self,key)
end
function App:pointer(x,y)
  if self.child then return self.child:pointer(x,y) end
  Page.methods.pointer(self,x,y)
end

-- ------- drawing

function App:backdrop(g,engine)
  local art,logo=self.art,self.titled and engine==self.sub
  local image=art:screen(67,logo and (self.mode==0 and 69 or 55) or 70)
  art:with(engine.tint.back,nil,g.draw,image)
  if logo then self:logo(g,72,80) end
  -- With one screen it is at the top of the menu, behind the rows that pass.
  if self.titled and engine==self.main and self.lower==engine and not self.game.dualScreen then self:logo(g,72,-2) end
end
-- VS. RECORDER, BROWSE MODE. It has its own colours.
function App:logo(g,x,y)
  self.emblem=self.emblem or g.newQuad(72,80,112,24,256,192)
  self.art:with(self.sub.tint.logo,nil,g.draw,self.art:screen(67,69),self.emblem,x,y)
end

-- Something with a sign and a word on it.
function App:row(g,engine,row)
  self.art:with(engine.tint.rows,nil,function()
    local x,y=math.floor(row.x),math.floor(row.y)
    self.art:sprite(row.sheet or self.mode==0 and "rows" or "rows"..self.mode).draw(row.anim,0,x,y,row.dim and 2 or 1)
    self.art:write(row.text,x+36,y-8,14,13,true)
  end)
end

function App:rows(g,engine)
  if engine==self.main then
    for i=#(self.choices or {}),1,-1 do self:row(g,engine,self.choices[i]) end
  else
    local path=self.path or {}
    for _,row in ipairs(path) do if row.shown then self:row(g,engine,row) end end
    if path.last then self:row(g,engine,path.last) end
  end
  for _,button in ipairs(engine.buttons or {}) do self:row(g,engine,button) end
end

-- The panel of a page, or a part of it.
function App:panel(g,engine,...)
  local image=engine.paper and self.art:paper(engine.paper) or engine.panel and self.art:screen(engine.tiles or 62,engine.panel)
  if image then self.art:with(engine.tint.back,engine.glass,g.draw,image,...) end
end
function App:swing(g,engine)
  if self.bars then self.art:with(engine.tint.bars,nil,self.bars.draw,self.bars,g,self.art) end
end
function App:lines(g,engine)
  if engine.shown then
    self.art:with(engine.tint.words,nil,function() for _,line in ipairs(engine.lines) do line(self.art) end end)
  end
end
function App:front(g,engine)
  if engine.front then self.art:with(engine.tint.extra,nil,engine.front,g) end
end
-- Two lines at the bottom.
function App:notice(g,engine)
  if not engine.notice then return end
  self.art:with(engine.tint.words,nil,function()
    g.draw(self.art:screen(45,2))
    self.art:write(engine.notice,8,152,15,13)
  end)
end
function App:dots(g,engine) self.art:with(engine.tint.dots,nil,engine.cursor.draw,engine.cursor,self.art) end

function App:paint(g,engine)
  for _,part in ipairs({"backdrop","rows","panel","swing","lines","front","notice","dots"}) do self[part](self,g,engine) end
end

-- One screen shows the touch screen and with it what the other has to say.
-- Pages put both together themselves (alone).
function App:single(g)
  local low,high=self.lower,self.higher
  if self.game.dualScreen then return self:paint(g,low) end
  if self.alone then return self:alone(g) end
  self:paint(g,low)
  self:notice(g,high)
end

local function darken(self,g)
  if self.level<=0 then return end
  g.setColor(0,0,0,self.level/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function App:draw()
  if self.child then return self.child:draw() end
  local g,game=love.graphics,self.game
  g.setColor(1,1,1)
  self:single(g)
  darken(self,g)
  if not game.dualScreen then return end
  g.push("all")
  game:screen(1)
  g.origin()
  g.scale(2)
  self:paint(g,self.higher)
  darken(self,g)
  g.pop()
end

return App
