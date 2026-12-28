-- The marks and words that can be put on a place of the Map Card
-- (application/pokegear/map: pokegear_map_input.c, pokegear_map_gfx.c and
-- pokegear_map_markings.c). GearMap.lua has the map itself. player.mapMarks
-- keeps them, up to four of each by the number of the place's map.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Mail=require("src.core.game4.Mail")
local Screen=require("src.core.game4.mail.Screen")
local Settings=require("src.core.game4.GearSettings")
local Marks=Screen.class()
local g=love and love.graphics
local floor,min=math.floor,math.min
local yield=coroutine.yield
local path="a/1/4/4"
local cursor,cancel,decide,unfold,bin,grab,put=2367,2368,2369,2372,2374,2375,2376
-- The Sinjoh Ruins and the S.S. Aqua can't have any.
local never={[521]=true,[307]=true}
local kinds=8

-- ------- what is kept

function Marks.at(p,map) return p.mapMarks and p.mapMarks[tostring(map)] end
function Marks.allowed(place) return place~=nil and not never[place.map] end

-- With no id it is taken away, and the place once it has nothing left.
local function set(p,map,name,slot,id)
  p.mapMarks=p.mapMarks or {}
  local entry=p.mapMarks[tostring(map)] or {icons={},words={}}
  entry[name][tostring(slot)]=id
  p.mapMarks[tostring(map)]=(next(entry.icons) or next(entry.words)) and entry or nil
end
local function get(self,name,slot)
  local entry=Marks.at(self.player,self.place.map)
  return entry and entry[name][tostring(slot)]
end

-- ------- the buttons

-- From 0: a mark and its word in turn, two of them in each row, and Back.
local links={[0]={left=3,right=1,up=4,down=4},{left=0,right=2,up=5,down=5},{left=1,right=3,up=6,down=6},
  {left=2,right=0,up=8,down=7},{left=7,right=5,up=0,down=0},{left=4,right=6,up=1,down=1},
  {left=5,right=7,up=2,down=2},{left=6,right=4,up=3,down=8},{up=7,down=3}}
local function corner(slot) return 104*((slot-1)%2),21*floor((slot-1)/2) end
local function slotOf(at) return floor(at/2)+1,at%2==0 and "icons" or "words" end

local function onSlot(touch,name)
  for slot=1,4 do
    local x,y=corner(slot)
    if Screen.inside(touch,name=="icons" and 24+x or 40+x,24+y,name=="icons" and 16 or 88,20) then return slot end
  end
end

-- Follows the stylus, and returns where it let go.
local function carry(self,item)
  self:effect(grab)
  self.item=item
  local last={x=self.touch.x,y=self.touch.y}
  item.x,item.y=last.x,last.y
  repeat
    yield()
    local x,y=self:touching()
    if x then
      last={x=x,y=y}
      item.x,item.y=x,y
      self.open=item.slot and Screen.inside(last,44,68,56,28) or false
    end
  until not x
  self.item,self.open=nil,false
  return last
end

local function byStylus(self)
  local touch,p,map=self.touch,self.player,self.place.map
  for _,name in ipairs({"icons","words"}) do
    local slot=onSlot(touch,name)
    if slot then
      self.stylus=true
      local id=get(self,name,slot)
      if not id then
        if name=="words" then
          self:effect(decide)
          return "word",slot
        end
        return
      end
      local item={name=name,slot=slot,id=id,dx=0,dy=0}
      if name=="words" then
        local x,y=corner(slot)
        item.dx,item.dy=40+x-touch.x,31+y-touch.y
      end
      local last=carry(self,item)
      local other=onSlot(last,name)
      if Screen.inside(last,44,68,56,28) then
        set(p,map,name,slot,nil)
        self:effect(bin)
        return
      elseif other and other~=slot then
        local had=get(self,name,other)
        set(p,map,name,other,id)
        set(p,map,name,slot,had)
      end
      return self:effect(put)
    end
  end
  for kind=0,kinds-1 do
    if Screen.inside(touch,32+24*kind,124,16,16) then
      self.stylus=true
      local slot=onSlot(carry(self,{name="icons",id=kind,dx=0,dy=0}),"icons")
      self:effect(put)
      if slot then set(p,map,"icons",slot,kind) end
      return
    end
  end
  if Screen.inside(touch,192,64,40,40) then
    self.stylus,self.pressed=true,true
    self:effect(cancel)
    return "leave"
  end
end

-- What A picked waits for a second choice: which mark to put there, or
-- whether to throw it away. A touch calls it off as well.
local function second(self,kind)
  self.sub={kind=kind,at=0,since=self.tick}
  self.open=kind=="bin"
  local slot,name=slotOf(self.at)
  while true do
    yield()
    if self.key=="z" then
      self:effect(kind=="bin" and bin or decide)
      set(self.player,self.place.map,name,slot,kind~="bin" and self.sub.at or nil)
      if kind=="bin" then break end
    elseif self.key=="x" or self.key=="escape" or self.touch then
      self:effect(cancel)
      self.stylus=self.touch~=nil
      break
    elseif kind~="bin" and (self.key=="left" or self.key=="right") then
      self:effect(cursor)
      self.sub.at=(self.sub.at+(self.key=="left" and -1 or 1))%kinds
    end
  end
  self.sub,self.open=nil,false
end

local function byKey(self)
  local key=self.key
  if self.stylus then
    -- The first key only shows where the cursor is.
    self.stylus=false
    return self:effect(cursor)
  elseif key=="x" or key=="escape" then
    self:effect(cancel)
    return "leave"
  elseif key=="z" then
    self:effect(decide)
    if self.at==8 then return "leave" end
    local slot,name=slotOf(self.at)
    if get(self,name,slot) then second(self,"bin")
    elseif name=="icons" then second(self,"icons")
    else return "word",slot end
  elseif key=="left" or key=="right" or key=="up" or key=="down" then
    self:effect(cursor)
    self.at=links[self.at][key] or self.at
  end
end

-- ------- the whole visit

-- The lower screen goes dark while the panel on the upper one sinks, or both
-- the other way round.
local function dim(self,out)
  for i=1,6 do
    self.dark=out and i/6 or 1-i/6
    self.sunk=out and min(128,32*i) or math.max(0,128-32*i)
    yield()
  end
end
local function unroll(self,out)
  self:effect(unfold)
  self.rolled=true
  for i=1,4 do
    self.lift=out and 28*i or 112-28*i
    yield()
  end
  self.rolled=out
end

function Marks:run()
  self:effect(decide)
  yield()
  dim(self,true)
  self.page,self.rolled=true,true
  self:fade(false,6)
  unroll(self,false)
  while true do
    yield()
    local what,slot
    if self.touch then what,slot=byStylus(self) elseif self.key then what,slot=byKey(self) end
    if what=="leave" then break end
    if what=="word" then
      self.both=true
      self:fade(true,6)
      local back,picked
      require("src.core.game4.mail.EasyChat").pick(self.game,{},1,function(words) back,picked=true,words end)
      repeat yield() until back
      local word=picked and picked[1]
      if word and word~=Mail.none then set(self.player,self.place.map,"words",slot,word) end
      self.at=2*slot-1
      self:fade(false,6)
      self.both=nil
    end
  end
  unroll(self,true)
  self:fade(true,6)
  self.page=nil
  dim(self,false)
end

-- place is a row of gear.places and name what it is called. stylus says that
-- a touch opened this, so that no cursor shows. done runs back at the map.
function Marks.new(game,place,name,stylus,done)
  local self=Screen.begin(Marks,game,{place=place,title=name,stylus=stylus or false,at=0,sunk=0,lift=112},done)
  self.dark=0
  return self
end

-- ------- drawing

local icons={path=path,tiles=4,cells=5,anims=6,colors=0,palette=0}
local plates={path=path,tiles=7,cells=8,anims=9,colors=0,palette=1}
local signs={path=path,tiles=1,cells=2,anims=3,colors=0,palette=0}
local corners={path=path,tiles=1,cells=2,anims=3,colors=0,palette=2}

local function part(self,image,u,v,cols,rows,x,y)
  self.quads=self.quads or {}
  local id=u.." "..v
  self.quads[id]=self.quads[id] or g.newQuad(8*u,8*v,8*cols,8*rows,image:getDimensions())
  g.draw(image,self.quads[id],8*x,8*y)
end

local function drawWord(self,id,x,y)
  self:sprite(plates,0,x,y,0)
  local c=self:colors(path,0)
  self:font(0):draw(Mail.word(self.cart,id) or "",x+4,y-6,{color=c[51],shadow=c[52]})
end

local function drawCorners(self,x,y,left,right,top,bottom,tick)
  for i,at in ipairs({{left,top},{left,bottom},{right,top},{right,bottom}}) do
    self:sprite(corners,4+i,x+at[1],y+at[2],tick)
  end
end

local function drawCursor(self)
  if self.rolled or self.stylus then return end
  local still=self.sub and self.sub.since
  if self.at==8 then drawCorners(self,208,84,-16,16,-9,3,still)
  else
    local slot,name=slotOf(self.at)
    local x,y=corner(slot)
    if name=="icons" then drawCorners(self,32+x,32+y,-6,6,-6,6,still)
    else drawCorners(self,40+x,31+y,6,80,-6,6,still) end
  end
  if not self.sub then return end
  if self.sub.kind=="bin" then drawCorners(self,72,84,-18,18,-12,6)
  else drawCorners(self,40+24*self.sub.at,132,-8,8,-8,8) end
end

local function drawPage(self)
  local skin=Settings.skin(self.player)
  local function screen(first,opaque)
    return self:picture(first.."/"..skin,function() return Art.screen(self.cart,path,26+skin,first+skin,20+skin,{opaque=opaque}) end)
  end
  local panel,item=screen(38),self.item
  g.setColor(1,1,1)
  g.draw(screen(44,true))
  g.push("all")
  local ax,ay=g.transformPoint(0,0)
  local bx,by=g.transformPoint(256,112)
  g.intersectScissor(ax,ay,bx-ax,by-ay)
  g.translate(0,-self.lift)
  part(self,panel,0,0,32,14,0,0)
  if self.open then part(self,panel,22,16,8,5,5,8) end
  if self.pressed then part(self,panel,7,16,6,5,23,8) end
  local c=self:colors(path,20+skin)
  self:font(0):draw(self.title,24,5,{color=c[161],shadow=c[162]})
  for slot=1,4 do
    local x,y=corner(slot)
    local icon,word=get(self,"icons",slot),get(self,"words",slot)
    local taken=item and item.slot==slot and item.name
    if word and taken~="words" then drawWord(self,word,40+x,31+y) end
    if icon and taken~="icons" then self:sprite(icons,0,32+x,32+y,0,icon) end
  end
  g.pop()
  for kind=0,kinds-1 do
    if not (item and not item.slot and item.id==kind) then self:sprite(icons,0,40+24*kind,132,0,kind) end
  end
  if not self.rolled then self:sprite(signs,3,128,108) end
  drawCursor(self)
  if not item then return end
  if item.name=="icons" then self:sprite(icons,0,item.x,item.y,0,item.id)
  else drawWord(self,item.id,item.x+item.dx,item.y+item.dy) end
end

-- Over the lower screen of the Pokégear, its strip included.
function Marks:drawOver()
  if self.page then drawPage(self) end
  self:shade()
end

-- For GearMap.lua. at turns a square of the map into a place on the screen:
-- the sign that something is written there.
local function pose(map,art,sequence,frame,x,y)
  map.marked=map.marked or {}
  local key=art.tiles.."/"..sequence.."/"..frame
  if not map.marked[key] then
    local moves=assert(Animation.nanr(Art.member(map.cart,path,art.anims)))
    local id=moves.animations[sequence+1].frames[frame+1].cell_id
    map.marked[key]=Art.cell(map.cart,path,art.tiles,art.cells,id,art.colors,art.palette)
  end
  map.marked[key](x,y)
end
function Marks.drawSigns(map,at)
  if not map.player.mapMarks then return end
  for _,place in ipairs(map.places) do
    if Marks.at(map.player,place.map) then pose(map,signs,4,0,at(place.x,place.y,place.dx,place.dy)) end
  end
end
-- On the upper screen, below what is known about the place. colors is the
-- palette of that panel.
function Marks.drawPanel(map,place,colors)
  local entry=place and Marks.at(map.player,place.map)
  if not entry then return end
  for slot=1,4 do
    local x,y=corner(slot)
    local icon,word=entry.icons[tostring(slot)],entry.words[tostring(slot)]
    if icon then pose(map,icons,0,icon,32+x,155+y) end
    if word then map.gear.font:draw(Mail.word(map.cart,word) or "",44+x,146+y,{color=colors[19],shadow=colors[20]}) end
  end
end

return Marks
