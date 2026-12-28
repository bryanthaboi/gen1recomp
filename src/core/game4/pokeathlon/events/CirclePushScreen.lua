-- What the upper screen shows during Circle Push: the board with the points
-- while they are counted, a picture of whoever has just been pushed out, and
-- between them short films (pokeathlon_circle_push_display.c).
local Kit=require("src.core.game4.dex.Kit")
local Binary=require("src.import.gen5.Binary")
local UiArt=require("src.core.game4.UiArt")
local floor=math.floor
local Screen={}
Screen.__index=Screen
local art="a/1/6/7"
-- Where the plate and the name of each team are, the player's own first.
local plates={{32,136,48,128},{152,72,168,64},{152,104,168,96},{152,136,168,128}}
local films={"zoom","match","match"}
local paths={{{296,24},{168,120},{176,112},{104,-24}},{{40,232},{104,136},{96,136},{168,272}}}

function Screen.new(ui,course)
  return setmetatable({ui=ui,course=course,kit=Kit.new(ui.cart,ui),score=0,round=1,frame=0,shown={},events={},film=0,
    kind="board",board=true,scroll=0,back="board",alpha=1},Screen)
end

function Screen:setRound(n) self.round=n end
-- The points are those of one team at a time; the board has only the own ones.
function Screen:setScore(team,points) if team==1 then self.score=points end end
function Screen:event(team,effect) self.events[team]={seq=17+effect,at=self.ui.tick} end

function Screen:stop()
  self.kind,self.frame,self.board,self.front,self.alpha,self.scroll,self.pictures=nil,0,nil,nil,1,0,nil
  self.events={}
end

function Screen:match()
  local random=self.ui.random
  local a,b=random(0,3)
  for try=1,11 do
    if try==11 then b=(a+1)%4 else b=random(0,3) end
    if a~=b then break end
  end
  a=self.course.teams[a+1].mons[random(0,2)+1]
  b=self.course.teams[b+1].mons[random(0,2)+1]
  self.kind,self.back,self.pictures="match","match",{{mon=a,x=paths[1][1][1],y=paths[1][1][2]},
    {mon=b,x=paths[2][1][1],y=paths[2][1][2]}}
end

local function along(path,frame)
  local from,at,length=path[1],frame,5
  local to=path[2]
  if frame>45 then from,to,at=path[3],path[4],frame-45
  elseif frame>5 then from,to,at,length=path[2],path[3],frame-5,40 end
  return from[1]+(to[1]-from[1])*at/length,from[2]+(to[2]-from[2])*at/length
end

local steps={}
function steps:match()
  local n=self.frame
  if n>50 then return self:stop() end
  if n==5 then self.front=24 end
  if n>15 then self.alpha=1-math.min(4,n-15)/4 end
  for i,picture in ipairs(self.pictures) do picture.x,picture.y=along(paths[i],n) end
end
function steps:zoom()
  local n=self.frame
  if n>80 then return self:stop() end
  self.scale=40/math.min(40,n)
  if n>60 then self.alpha=1-floor((n-60)*16/20)/16 end
end
-- It drops into the picture, stays and drops out.
function steps:fallen()
  local n=self.frame
  if n>70 then return self:stop() end
  self.pictures[1].y=n<=15 and -40+160*n/15 or n<=60 and 120 or 120+176*(n-60)/10
  self.scroll=(self.scroll+32)%256
end

function Screen:tick(counting,out)
  local new
  for i=0,11 do
    if out[i] and not self.shown[i] then self.shown[i]=true;new=new or i end
  end
  if not counting and self.counted then
    self.shown,self.counted={},nil
    self:stop()
  end
  if self.kind and self.started then
    if counting then
      if not self.counted then
        self:stop()
        self.counted,self.kind,self.back,self.board=true,"board","board",true
      end
    elseif new and self.kind~="fallen" and self.kind~="board" then
      self:stop()
      self.ui:effect(2206)
      local mon=self.course.teams[floor(new/3)+1].mons[new%3+1]
      self.kind,self.back,self.pictures="fallen","fallen",{{mon=mon,x=128,y=-40}}
    end
  else
    self:stop()
    self.started=true
    if films[self.film+1]=="match" then self:match()
    else self.kind,self.back,self.front="zoom","zoom",23 end
    self.film=(self.film+1)%3
  end
  if steps[self.kind] then
    self.frame=self.frame+1
    steps[self.kind](self)
  end
end

-- ------- the picture

-- The maps of the layer that grows have one byte for each tile.
local function plain(ui,id)
  local key="circlePlain"..id
  if not ui.shared[key] then
    local map=UiArt.member(ui.cart,art,id)
    local from=Binary.sections(map,"RCSN").NRCS.dataOffset+12
    ui.shared[key]=map:sub(1,from)..map:sub(from+1):gsub(".","%0\0")
  end
  return ui.shared[key]
end
local backs={board=18,match=19,zoom=17,fallen=20}

function Screen:number()
  local g,ui=love.graphics,self.ui
  local image,quads=ui:image(art,15,16,14),ui.shared.circleDigits
  if not quads then
    quads={}
    for i=0,9 do quads[i]=g.newQuad(i%5*32,floor(i/5)*64,32,64,image:getDimensions()) end
    ui.shared.circleDigits=quads
  end
  for i,div in ipairs{100,10,1} do g.draw(image,quads[floor(self.score/div)%10],24+(i-1)*32,56) end
end

function Screen:draw()
  local g,ui=love.graphics,self.ui
  local back=ui:image(art,15,backs[self.back],14,{opaque=true,height=256})
  g.draw(back,0,-self.scroll)
  if self.scroll>0 then g.draw(back,0,256-self.scroll) end
  if self.back=="board" then self:number() end
  for i=#(self.pictures or {}),1,-1 do
    local v=self.pictures[i]
    g.draw(self.kit:picture(v.mon.species,v.mon.form,false,v.mon.gender==1,v.mon.shiny,nil,v.mon.pid),floor(v.x)-40,floor(v.y)-40)
  end
  if self.front and self.alpha>0 then
    local s=self.scale and self.kind=="zoom" and self.scale or 1
    g.setColor(1,1,1,self.alpha)
    g.draw(ui:image(art,22,plain(ui,self.front),21,{key="plain"..self.front,height=256}),128-128*s,96-96*s,0,s,s)
    g.setColor(1,1,1)
  end
  g.draw(ui:image(art,12,13,11))
  local sprites=ui:sprites(art,29,32,31,30)
  if self.board then
    for i=4,1,-1 do sprites:draw(13+i,0,plates[i][1],plates[i][2]) end
    for i=4,1,-1 do
      local v=self.events[i]
      if v then sprites:draw(v.seq,ui.tick-v.at,plates[i][1],plates[i][2]) end
    end
    for i,team in ipairs(self.course.teams) do ui:write(team.name,plates[i][3],plates[i][4],{ink=15,shade=14}) end
    ui:write(ui:text(309,152,{self.round}),144,160,{ink=15,shade=14})
  end
  if self.kind=="zoom" and self.frame>40 and self.frame<=60 then
    sprites:draw(13,self.frame-41,56+floor((self.frame-40)*144/20),144)
  end
  if self.board then for i=0,1 do sprites:draw(11+i,ui.tick,48+160*i,24) end end
  sprites:draw(0,0,128,32)
  sprites:draw(self.round,0,152,32)
end

return Screen
