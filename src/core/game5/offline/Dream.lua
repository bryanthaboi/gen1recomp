-- Shared offline matching rules. The host chooses how to render a board
-- and what to do on completion. No cartridge I/O or transport is needed.
local Dream={}
local floor=math.floor

-- A local selection from the game's forest table, a/2/2/7. Each is a
-- base form with its own field figure. The core validates invitations
-- independently in native/black/dream.inc.
Dream.areas={
  {name="Pleasant Forest",ids={19,29,32,43,69,102,114,133,161,179,187,234,261,263,270,273,300,399,403,417}},
  {name="Windswept Sky",ids={16,21,41,83,84,142,163,165,177,193,198,207,225,227,276,278,333,396,425,441}},
  {name="Sparkling Sea",ids={72,79,86,90,98,116,118,120,129,131,138,140,147,170,194,211,222,223,341,418}},
  {name="Spooky Manor",ids={52,63,92,96,122,167,200,202,209,228,238,280,302,303,315,353,355,358,434,442}},
  {name="Rugged Mountain",ids={27,37,56,66,74,77,81,104,111,218,231,236,240,246,304,307,328,331,359,449}},
  {name="Icy Cave",ids={50,95,100,124,215,220,299,337,338,343,345,347,361,363,374,408,410,436,443,459}},
  {name="Dream Park",ids={10,13,23,25,35,39,46,48,54,58,60,108,113,115,123,127,128,175,190,216}},
}

local function shuffle(list,random)
  for i=#list,2,-1 do
    local j=random(i)
    list[i],list[j]=list[j],list[i]
  end
end

-- Negative choices identify Berries in the native request. Each of the
-- eight garden beds draws six of eight cards from the Bag's berry pocket.
local function name(game,id)
  return id<0 and game.text:get(54,-id) or game.text:get(70,id)
end

local function beds(game)
  local list={}
  for first=149,212,8 do
    local ids={}
    for i=1,8 do ids[i]=-(first+i-1) end
    local left=name(game,ids[1]):gsub(" Berry$","")
    local right=name(game,ids[8]):gsub(" Berry$","")
    list[#list+1]={name=left.." - "..right,ids=ids}
  end
  return list
end

local Board={}
Board.__index=Board

function Dream.board(game,menu,area,random,choose,tables)
  random=random or love.math.random
  local pool={(table.unpack or unpack)(area.ids)}
  shuffle(pool,random)
  local cards,ids={},{}
  for i=1,6 do
    ids[i]=pool[i]
    cards[i],cards[i+6]=pool[i],pool[i]
  end
  shuffle(cards,random)
  return setmetatable({game=game,menu=menu,tables=tables,choose=choose,title="DREAM MATCH",view=cards,garden=ids[1]<0,
    ids=ids,index=1,matched={},pairs=0,turns=0},Board)
end

function Board:clearMiss()
  if self.missUntil and self.game.time>=self.missUntil then
    self.first,self.second,self.missUntil=nil,nil,nil
  end
end

function Board:update()
  local menu,key=self.menu,self.menu.key
  if key=="b" then return menu:pop() end
  if self.pairs==6 then
    if key=="a" then
      menu:pop()
      self.choose(self.game,menu,self.ids)
    end
    return
  end
  self:clearMiss()
  local index=self.index
  if key=="left" or key=="right" then
    local row=4*floor((index-1)/4)
    self.index=row+(index-1+(key=="left" and -1 or 1))%4+1
  elseif key=="up" or key=="down" then
    self.index=(index-1+(key=="up" and -4 or 4))%12+1
  elseif key=="a" and not self.missUntil and not self.matched[index] and self.first~=index then
    if not self.first then
      self.first=index
    else
      self.turns=self.turns+1
      if self.view[self.first]==self.view[index] then
        self.matched[self.first],self.matched[index]=true,true
        self.pairs=self.pairs+1
        self.first=nil
      else
        self.second=index
        self.missUntil=self.game.time+0.85
      end
    end
  end
end

function Board:dreamTap(x,y)
  if y>=168 and x>=184 then return self.menu:action("x") end
  if self.pairs==6 then
    if y>=168 and x<112 then self.menu:action("z") end
  elseif x>=0 and x<256 and y>=24 and y<144 then
    self.index=floor((y-24)/40)*4+floor(x/64)+1
    self.menu:action("z")
  end
end

local function loadArt(game,ids,tables)
  local Art=require("src.core.game4.UiArt")
  local palettes,tableData=tables(game)
  local function item(id)
    local a,b,c,d=tableData:byte(4*id+1,4*id+4)
    return Art.tiles(game.cart,"a/0/2/5",a+256*b,c+256*d,4,4)
  end
  local images={icons={},cards={}}
  for _,id in ipairs(ids) do
    local frames={}
    if id<0 then
      frames[0]=item(-id)
    else
      for k=0,1 do
        frames[k]=Art.tiles(game.cart,"a/0/0/7",id*2+7,0,4,4,
          {palette=palettes:byte(id+1)%16,first=k*16})
      end
    end
    images.icons[id]=frames
  end
  images.ball=item(576)
  for bank=0,1 do
    local tiles={}
    for i=0,8 do tiles[i]=Art.tiles(game.cart,"a/0/8/3",32,31,1,1,{first=i,palette=bank}) end
    local canvas=love.graphics.newCanvas(64,40,{dpiscale=1})
    canvas:setFilter("nearest","nearest")
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.origin()
    love.graphics.clear(0,0,0,0)
    love.graphics.setColor(1,1,1,1)
    for y=0,4 do
      for x=0,7 do
        local tile=(y==0 and 0 or y==4 and 6 or 3)+(x==0 and 0 or x==7 and 2 or 1)
        love.graphics.draw(tiles[tile],8*x,8*y)
      end
    end
    love.graphics.pop()
    images.cards[bank]=canvas
  end
  return images
end

local text={color={1,1,1},shadow={0.12,0.12,0.18}}
local center={color=text.color,shadow=text.shadow,align="center"}
function Board:drawDream()
  self:clearMiss()
  local game,g=self.game,love.graphics
  local ui,small=game.options,game.small
  ui:drawHeader(self.title)
  if not self.images then self.images=loadArt(game,self.ids,self.tables) end
  local a=self.images
  local complete=self.pairs==6
  small:draw("Pairs   "..self.pairs.." / 6",190,6,text)
  for i,id in ipairs(self.view) do
    local x,y=(i-1)%4*64,24+floor((i-1)/4)*40
    local selected=not complete and i==self.index
    local matched=self.matched[i]
    local open=matched or i==self.first or i==self.second
    g.setColor(1,1,1,1)
    g.draw(a.cards[selected and 0 or 1],x,y)
    if open then
      if self.garden then g.draw(a.icons[id][0],x+20,y+8)
      else
        local frame=(selected or complete) and floor(game.time*3)%2 or 0
        g.draw(a.icons[id][frame],x+16,y+2)
      end
      if matched then small:draw("♪",x+46,y+6,text) end
    else
      g.draw(a.ball,x+20,y+8)
    end
  end
  g.draw(ui.blurb,0,144)
  local hint=complete and (self.finishedText or (self.garden and "All six pairs! Pick a Berry." or "All six pairs! Choose one visitor."))
    or self.missUntil and "Try again!"
    or self.first and "Find a match for "..name(game,self.view[self.first]).."."
    or "Turn over two cards to find a pair."
  small:draw(hint,128,150,center)
  if complete then ui.buttons:draw(self.finishedButton or self.garden and "Pick" or "Invite",0,168,112,true)
  else small:draw("Turns   "..self.turns,8,174,text) end
  ui.buttons:draw(game.text:get(9,66),184,168,72,false,true)
end

Dream.name,Dream.beds=name,beds
return Dream
