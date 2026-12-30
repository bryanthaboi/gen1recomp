-- The pictures of the Ball Capsule editor (ball_capsule_editor.c, a/0/8/7).
-- One screen shows the twelve capsules, and the messages while decorating. The
-- other shows one large capsule and the seal case, on the lower screen only
-- while decorating. With one screen the lower one is shown.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Capsules=require("src.core.game4.BallCapsules")
local Dialogue=require("src.core.game4.Dialogue")
local Font=require("src.core.game4.Font")
local Hud=require("src.core.game4.Hud")
local MotionView=require("src.core.game4.battle.MotionView")
local Particles=require("src.core.game4.battle.Particles")
local Portrait=require("src.core.game4.battle.Portrait")
local Shiny=require("src.core.game4.battle.Shiny")
local Widgets=require("src.core.game4.battle.Widgets")
local View={}
local path,menus="a/0/8/7","a/1/6/5"
local floor=math.floor
local g

local function load(self)
  local cart=self.cart
  local art={seals={},cells={},font=Font.new(cart,0),label=Font.new(cart,2),bold=Font.new(cart,4),
    text=Dialogue.new(cart),ui=Widgets.new(cart),hud=Hud.new(cart)}
  -- Both screens lie over each other in either order: list, then case.
  art.list={Art.screen(cart,path,9,13,2,{opaque=true}),Art.screen(cart,path,8,12,2)}
  art.case={Art.screen(cart,path,7,10,1),Art.screen(cart,path,7,11,1)}
  art.capsule={[0]=Art.cell(cart,path,17,19,0,3,nil,2),Art.cell(cart,path,17,19,1,3,nil,2)}
  art.cursor={[0]=Art.cell(cart,path,32,34,0,5,nil,2),Art.cell(cart,path,32,34,1,5,nil,2)}
  -- Pages back and forth, preview, OK and Cancel: tiles, cells and palette.
  for i,file in ipairs({{26,28,1},{29,31,1},{23,25,1},{20,22,0},{20,22,0}}) do
    art.cells[i]={}
    for frame=0,2 do art.cells[i][frame]=Art.cell(cart,path,file[1],file[2],frame,4,file[3]) end
  end
  art.arrow={}
  for i=0,8 do art.arrow[i]=Art.cell(cart,path,14,16,i,4,2) end
  art.arrows=assert(Animation.nanr(Art.member(cart,path,15)))
  -- gBallCapsuleEditorWindowFrameTiles: the window's edge out of the tiles.
  art.edge={}
  local tiles=Art.member(cart,path,8)
  for i,tile in ipairs({24,25,27,40,41,43,72,73,75}) do
    art.edge[i]=Art.tiles(cart,path,tiles,2,1,1,{first=tile,palette=2})
  end
  art.ink=Widgets.colors(cart,"a/0/1/6",8)
  art.count=Widgets.colors(cart,path,0)
  art.menu,art.menuInk=Art.tiles(cart,menus,1,0,3,9),Widgets.colors(cart,menus,0)
  art.quads={}
  for i=0,26 do art.quads[i]=g.newQuad(i%3*8,floor(i/3)*8,8,8,24,72) end
  self.art=art
end

-- The third colour of a letter, at the edges of this font: Font leaves it out,
-- but on OK and Cancel the original prints it.
local function edges(font,text)
  local data,at=love.image.newImageData(font:width(text),font.rows*8),0
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    for id=1,0x1de do
      if Font.character(id)==ch then
        for y=0,font.rows*8-1 do
          for x=0,font:width(ch)-1 do
            if floor(font:row(id,y,floor(x/8))/4^(7-x%8))%4==3 then data:setPixel(at+x,y,1,1,1,1) end
          end
        end
        at=at+font:width(ch)
        break
      end
    end
  end
  local image=g.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

local function line(self,id) return type(id)=="number" and self.art.text:message(11,id,nil,true) or id or "" end

local function black(alpha)
  if alpha<=0 then return end
  g.setColor(0,0,0,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

local function spot(number) return (number-1)%4*56+40,floor((number-1)/4)*53+27 end

local function drawSeal(self,id,x,y)
  local art=self.art
  if not art.seals[id] then
    art.seals[id]=Art.cell(self.cart,path,(Capsules.seal(self.cart,id)),38,0,6,0)
  end
  art.seals[id](x,y)
end

-- The seals of a capsule from the back to the front.
local function drawSeals(self,dx,dy)
  local order={}
  for i=1,Capsules.slots do
    local seal=self.slots[i]
    if seal then order[#order+1]={seal,i} end
  end
  table.sort(order,function(a,b)
    if a[1].rank~=b[1].rank then return a[1].rank>b[1].rank end
    return a[2]>b[2]
  end)
  for _,one in ipairs(order) do
    local seal=one[1]
    local away=one[2]==self.held and floor(math.sqrt((seal.x-Capsules.x)^2+(seal.y-Capsules.y)^2))>60
    if away then g.setColor(1,1,1,0.5) end
    drawSeal(self,seal.id,seal.x+dx,seal.y+dy)
    g.setColor(1,1,1)
  end
end

local function message(self,text)
  local art,w=self.art,240
  for y=160,184,8 do
    for x=0,8+w,8 do
      local tile=(y==160 and 0 or y==184 and 6 or 3)+(x==0 and 1 or x==8+w and 3 or 2)
      g.draw(art.edge[tile],x,y)
    end
  end
  g.setColor(art.ink[15])
  g.rectangle("fill",8,168,w,16)
  g.setColor(1,1,1)
  art.font:draw(text,8,168)
end

-- TouchscreenListMenu, as wide as its longest line and at most eight tiles.
local function drawMenu(self)
  local art,menu=self.art,self.menu
  local count=#menu.items
  local x,w=176,64
  local top=(23-3*count)*8
  local function row(y,tile)
    for i=0,w+8,8 do
      g.draw(art.menu,art.quads[tile+(i==0 and 0 or i==w+8 and 2 or 1)],x+i,y)
    end
  end
  for i=0,count do
    local above,below=menu.choice==i,menu.choice==i+1
    row(top+24*i,i==0 and (below and 12 or 0) or i==count and (above and 21 or 9)
      or above and 18 or below and 24 or 6)
  end
  for i,item in ipairs(menu.items) do
    local y,active=top+24*i-16,menu.choice==i
    for j=0,8,8 do
      g.draw(art.menu,art.quads[active and 15 or 3],x,y+j)
      g.draw(art.menu,art.quads[active and 17 or 5],x+w+8,y+j)
    end
    local ink=active and menu.lit~=false and menu.lit~=nil and 3 or 0
    g.setColor(art.menuInk[ink+3])
    g.rectangle("fill",x+8,y,w,16)
    g.setColor(1,1,1)
    art.bold:draw(line(self,item),x+8+w/2,y,{color=art.menuInk[ink+1],shadow=art.menuInk[ink+2],align="center"})
  end
end

-- BALL_CAPSULE_EDITOR_MODE_SELECT
local function drawList(self)
  local art=self.art
  g.draw(art.list[1])
  g.draw(art.list[2])
  for i=1,Capsules.count do
    local x,y=spot(i)
    art.capsule[Capsules.design(self.player,i) and 1 or 0](x,y)
  end
  -- The cursor that moves is in front of the one that stays.
  local x,y=spot(self.number)
  art.cursor[self.other and 1 or 0](x,y)
  if self.other then
    x,y=spot(self.other)
    art.cursor[0](x,y)
  end
  for _,record in ipairs(self.player.party) do
    if record.capsule then
      x,y=spot(record.capsule)
      art.ui:icon(record,x-32,y-4,self.time)
    end
  end
  g.setColor(art.ink[15])
  g.rectangle("fill",8,168,160,16)
  g.setColor(1,1,1)
  art.font:draw(line(self,self.prompt),8,168)
  if self.message then message(self,line(self,self.message))
  else
    art.bold:draw(line(self,17),216,168,{color=art.ink[1],shadow=art.ink[15],align="center"})
  end
  if self.menu then drawMenu(self) end
end

local function drawCapsule(self)
  local art=self.art
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  g.draw(art.case[1])
  g.draw(art.case[2])
  drawSeals(self,-56,16)
end

local function frameOf(self,button)
  local pressed=self.pressed
  if not pressed or pressed.button~=button then return 0,0 end
  if pressed.tick<3 then return 1,-1 end
  return 2,-2
end

-- BALL_CAPSULE_EDITOR_MODE_EDIT: the case beside the capsule.
local function drawCase(self)
  local art=self.art
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  g.draw(art.case[2])
  g.draw(art.case[1])
  for place=1,8 do
    local id=self:kind(place)
    if id then
      local x,y=19+(place-1)%2*56,22+floor((place-1)/2)*24
      drawSeal(self,id,x,y)
      art.font:draw(tostring(Capsules.owned(self.player,id)),x+30,y-6,
        {color=art.count[1],shadow=art.count[2],align="right"})
    end
  end
  for i,button in ipairs(self.buttons) do
    local frame,lift=frameOf(self,i)
    art.cells[i][frame](button[1],button[2])
    if i>=4 then
      local text=line(self,i+1)
      art.edges=art.edges or {}
      art.edges[i]=art.edges[i] or edges(art.label,text)
      g.setColor(art.ink[2])
      g.draw(art.edges[i],floor(button[1]-art.label:width(text)/2),165+lift)
      g.setColor(1,1,1)
      art.label:draw(text,button[1],165+lift,{color=art.ink[15],shadow=art.ink[13],align="center"})
    end
  end
  local frame=Animation.frame(art.arrows,0,self.arrows)
  for _,at in ipairs({{136,16,-1,1},{136,128,-1,-1},{240,16,1,1},{240,128,1,-1}}) do
    g.push()
    g.translate(at[1],at[2])
    g.scale(at[3],at[4])
    art.arrow[frame.cell_id](0,0)
    g.pop()
  end
  drawSeals(self,0,0)
  local focus=self:focused()
  if focus and not self.held then
    -- Around the whole picture of a seal, which is larger than its area.
    local more=focus.button and 0 or 13-focus.w/2
    art.ui:cursor({focus.x-more,focus.y-more,focus.w+2*more,focus.h+2*more},self.time)
  end
  if self.dark>0 then black(self.dark/16) end
  local q=self.question
  if not q then return end
  -- The user's window at tile (2,1), 27 tiles wide.
  g.push()
  g.translate(0,-144)
  art.ui:partyMessage(line(self,14),self.player.settings and self.player.settings[6],27,4)
  g.pop()
  g.push()
  g.translate(-8,-32)
  art.hud:yesNo((q.choice==2)~=(q.plain or false))
  g.pop()
end

-- The Pokémon at the opponent's place, its Ball and the seals.
local function drawShow(self)
  local show=self.show
  local a,mon=show.anim,show.mon
  if show.size>0 then
    local pose=show.entry and Portrait.pose(self.cart,mon.species,false,(a.frame-show.entry)/30)
      or {frame=1,x=0,y=0,sx=1,sy=1,rotation=0}
    local lift,scale=Portrait.lift(self.cart,Portrait.of(mon),false,mon.gender==1),show.size/8
    g.draw(Portrait.get(self.cart,Portrait.of(mon),false,pose,mon.gender==1,Shiny.of(self.player,mon)),
      floor(a.toX+pose.x+.5),floor(48+lift+floor((40-lift)*(1-scale))+pose.y+.5),pose.rotation,
      pose.sx*scale,pose.sy*scale,40,40)
  end
  MotionView.ball(g,{cart=self.cart,anim=a,player=self.player,foe=mon},self.art)
  Particles.draw(g,a)
  Capsules.draw(g,a)
end

-- The upper screen while decorating holds only the message.
local function drawMessage(self)
  g.draw(self.art.list[2])
  g.draw(self.art.list[1])
  message(self,line(self,self.message))
  if self.show then drawShow(self) end
end

local function label(self,text)
  if text=="" then return end
  g.setColor(0.08,0.17,0.39,0.85)
  g.rectangle("fill",4,144,self.art.font:width(text)+20,20,4,4)
  g.setColor(1,1,1)
  self.art.font:draw(text,14,146,{color={1,1,1},shadow={0.48,0.48,0.48}})
end

function View.draw(self)
  g=love.graphics
  if not self.art then load(self) end
  g.setColor(1,1,1)
  local dual=self.game.dualScreen
  if dual then
    self.game:screen(1)
    if self.editing then drawMessage(self) else drawCapsule(self) end
    self.game:screen(2)
  end
  if not self.editing then return drawList(self) end
  -- One screen has room for the preview only in place of the case.
  if not dual and self.show then return drawMessage(self) end
  drawCase(self)
  if not dual and not self.question then label(self,line(self,self.message)) end
end

-- The black between scenes, over both screens.
function View.cover(self)
  g=love.graphics
  if self.black<=0 then return end
  if self.game.dualScreen then
    self.game:screen(1)
    black(self.black)
    self.game:screen(2)
  end
  black(self.black)
end

return View
