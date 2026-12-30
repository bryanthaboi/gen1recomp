-- The search: a menu of seven wishes, a page for each of them, and the list
-- of what was found, whose first slot is the search itself.
local Data = require("src.core.game4.dex.Data")
local Entry = require("src.core.game4.dex.Entry")
local Language = require("src.core.game4.dex.Language")
local List = require("src.core.game4.dex.List")
local Sound = require("src.core.game4.field.Sound")
local Search = {}
local floor = math.floor
local types={[0]=58,50,60,56,54,48,63,53,59,61,62,51,55,49,52,57,47,64}

local function value(self,kind,which)
  local want=self.want
  if kind=="order" then return self:message(41+want.order)
  elseif kind=="name" then return self:message(want.letter==26 and 113 or 69+want.letter)
  elseif kind=="type" then return self:message(types[want["type"..which]])
  elseif kind=="area" then return self:message(65+want.area) end
  local whole,part=self.data:slider(kind,want[kind..which])
  if kind=="height" then return self:message(175,{("%d"):format(whole),("%02d"):format(part)}) end
  return self:message(38,{("%d"):format(whole),tostring(part)})
end

-- All wishes at once: on the menu, and beside the results on the upper screen.
local function sheet(self,kit,pal,dy)
  local g=love.graphics
  g.draw(kit:layer(58,57,pal,{key="sheet"..(self.lit and self.lit[1]=="wish" and table.concat(self.lit[2],",") or ""),
    at=self.lit and self.lit[1]=="wish" and function(col,row,entry)
      local box=self.lit[2]
      if col>=box[1] and row>=box[2] and col<box[1]+box[3] and row<box[2]+box[4] then return entry%4096+3*4096 end
    end}),0,dy)
  -- src/application/pokedex/pokedex_windows.c:642
  local function label(id,x,y) kit:print(self:message(id),x,y+dy,pal,2,2,1,"center") end
  label(26,68,8) label(27,28,32) label(28,28,56) label(29,28,80) label(30,28,104) label(31,28,128) label(32,224,32)
  local function show(text,x,y) kit:print(text,x,y+dy,pal,2,2,1,"center",4) end
  show(value(self,"order"),172,8) show(value(self,"name"),92,32)
  show(value(self,"type",1),85,56) show(value(self,"type",2),149,56)
  show(value(self,"height","Min"),80,80) show(value(self,"height","Max"),144,80)
  show(value(self,"weight","Min"),92,104) show(value(self,"weight","Max"),180,104)
  show(value(self,"area"),84,128)
  if self.want.body~=14 then kit:sprite("body",self.want.body,224,72+dy) end
end

local first={[0]=12,12,12,12,12,12,12,12,12,12,23}
local second={[0]=13,15,16,17,18,20,19,22,21,25,24}
local function message(self,kit)
  local page=self.notice or 0
  love.graphics.draw(kit:layer(58,60,18))
  kit:print(self:message(page==1 and 14 or first[page]),128,158,18,2,2,1,"center")
  kit:print(self:message(second[page],{("%03d"):format(self.found and #self.found or 0)}),128,174,18,2,2,1,"center")
end

-- The buttons of the menu, or OK and CANCEL of a page.
local function strip(self,kit,name,map,labels)
  local bar=self.bars[name]
  if not bar or bar.row>=24 then return end
  local lit=self.lit and self.lit[1]==name and self.lit
  love.graphics.draw(kit:layer(4,map,2,{key=lit and "lit"..lit[2],at=lit and function(col,_,entry)
    if col>=lit[2] and col<lit[2]+lit[3] then return entry%4096+5*4096 end
  end}),0,bar.row*8)
  for x,id in pairs(labels) do kit:print(self:message(id),x,bar.row*8+8,2,4,2,1,"center",4) end
end

local menu={}
function menu.lower(self,kit)
  kit:back(2)
  for y=0,4 do love.graphics.draw(kit:layer(3,10,2,{w=32,h=5}),0,y*40) end
  local rise=self.rise or 0
  if self.sorting then List.grid(self,kit) end
  if rise<24 then kit:clip(0,0,256,192-rise*8,function() sheet(self,kit,2,-rise*8) end) end
end
function menu.upper(self,kit)
  local g=love.graphics
  g.draw(kit:layer(58,59,18))
  if self.sorting then kit:clip(0,0,256,152,function() sheet(self,kit,18,192-(self.rise or 0)*8) end)
  else kit:sprite("badge",self.glass or 0,128,80,{tick=self.tick-(self.glassAt or 0)}) end
  if self.seeking then kit:sprite("badge",2,128,80,{tick=self.tick-self.glassAt}) end
  message(self,kit)
end
function menu.buttons(self,kit)
  strip(self,kit,"menu",69,{[40]=35,[128]=36,[216]=37})
  if self.at then Search.cursor(self,kit) end
end

-- Where the cursor stands and which of its shapes it has there.
function Search.cursor(self,kit)
  local spot=self.spots[self.at]
  kit:sprite("main",spot.anim,spot.x,spot.y,{tick=self.tick})
end

local function spot(x,y,anim) return {x=x,y=y,anim=anim} end
local menuSpots={[0]=spot(172,16,39),spot(92,40,35),spot(116,64,36),spot(112,88,59),spot(136,112,60),spot(84,136,38),
  spot(224,72,34),spot(40,176,35),spot(128,176,35),spot(216,176,35)}
-- Up, down, left and right from each. back is whatever it came from.
local back=-1
local ways={[0]={0,1,0,0},{0,2,1,6},{1,3,2,6},{2,4,3,6},{3,5,4,4},{4,8,5,5},{0,4,back,6},{5,7,7,8},{5,8,7,9},{5,9,8,9}}
local menuBoxes={{8,23,128,215},{32,47,56,127},{56,71,56,177},{80,95,56,183},{104,119,56,239},{128,143,56,111},
  {56,87,208,239},{164,187,4,75},{164,187,92,163},{164,187,180,251}}
local wishes={[0]={16,1,11,2},{7,4,9,2},{7,7,16,2},{7,10,14,2},{7,13,20,2},{7,16,7,2},{26,7,4,4}}
local names={[0]="order","name","type","height","weight","area","body"}
local direction={up=1,down=2,left=3,right=4}

local function reset(self) self.want=Data.criteria() end

function Search.open(self)
  self.want=Data.criteria()
  return Search.menu(self,0)
end

function Search.menu(self,at)
  self:page(menu)
  self.view=2
  self.notice,self.sorting,self.rise,self.seeking,self.glass=0,nil,nil,nil,0
  self.scroll,self.spots,self.at=0,menuSpots,nil
  self:bar("menu",20,24)
  self:fade(0)
  self:settle("menu")
  self.at=at
  local came=1
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(menuBoxes,x,y)
    local chosen=box and box-1 or key=="z" and self.at
    if key=="escape" then chosen=8 elseif key=="x" then chosen=9 end
    if box then self.at=box-1 end
    if x and not box then self:missed() end
    if direction[key] then
      local to=ways[self.at][direction[key]]
      if to==back then to=came end
      if to~=self.at then
        came,self.at=self.at,to
        self:effect(self.move)
      end
    elseif chosen and chosen<=6 then
      self:effect(self.open)
      self:light("wish",wishes[chosen])
      return Search.leave(self,"menu",function() return Search[names[chosen]](self) end)
    elseif chosen==7 then
      self:effect(self.open)
      self:light("menu",0,10)
      reset(self)
    elseif chosen==8 then
      self:effect(self.open)
      self:light("menu",11,10)
      if Search.run(self) then return Search.results(self) end
    elseif chosen==9 then
      self:effect(Sound.cancel)
      self:light("menu",22,10)
      return Search.leave(self,"menu",function() return List.back(self) end)
    end
  end
end

function Search.leave(self,bar,after)
  self.at=nil
  self:bar(bar,24)
  self:fade(16)
  self:settle(bar)
  return after()
end

function Search.run(self)
  self.at,self.seeking,self.glassAt,self.notice=nil,true,self.tick,9
  if not self:dual() then self.view=1 end
  self:bar("menu",24)
  self:effect(1534)
  local found=self.data:search(self.national,self.want)
  self:wait(math.max(8,self:kit():length("badge",2)))
  self.seeking,self.glassAt=nil,self.tick
  if #found==0 then
    self.glass=3
    self:wait(self:kit():length("badge",3))
    self.notice=10
    self:effect(1522)
    for _=1,60 do
      local key,x=self:poll()
      if key=="z" or key=="x" or x then break end
    end
    self.notice,self.view,self.glass=0,2,0
    self:bar("menu",20)
    self:settle("menu")
    self.at=8
    return
  end
  self.glass=1
  self:wait(32)
  self.found,self.entries=found,self.data:entries(self.national,found,true)
  self.results,self.cursor,self.first,self.notice=true,0,0,1
  self.language=Language.english
  self.searched=(self.searched or 0)+1
  self.sorting,self.hideCursor,self.view=true,true,2
  self:effect(2288)
  for i=1,24 do self.rise=i;self:wait() end
  self.hideCursor=nil
  return true
end

local results={}
function results.lower(self,kit)
  List.grid(self,kit)
  if self.named then List.nameBar(self,kit) end
end
function results.upper(self,kit)
  if self.first==0 and self.cursor==0 then
    love.graphics.draw(kit:layer(58,59,18))
    kit:clip(0,0,256,152,function() sheet(self,kit,18,0) end)
    message(self,kit)
  else
    kit:back(18)
    Entry.draw(self,kit,List.species(self),not List.species(self))
  end
end
function results.buttons(self,kit)
  List.strip(self,kit,"results",71,self.first==0 and self.cursor==0 or not List.species(self))
end

local boxes={{4,123,27,226},{-1,-1,0,0},{5,20,231,252},{131,146,231,252},{21,130,231,252},
  {152,187,0,63},{152,187,64,127},{152,187,128,191},{152,187,192,255},{128,143,48,79},{128,143,168,199}}
function Search.results(self)
  self:page(results)
  self.view,self.named,self.scroll=2,true,0
  self:bar("results",19,24)
  self:fade(0)
  self:settle("results")
  while true do
    local what,touched=List.choose(self,boxes)
    local species=List.species(self)
    local itself=self.first==0 and self.cursor==0
    if what=="open" and itself and touched then what="search";self:effect(self.open) end
    if what=="open" and species and not itself then
      self:effect(self.open)
      self:light("results",16,8)
      List.remember(self)
      self.named=nil
      local kept={self.found,self.entries,self.cursor,self.first}
      return Search.leave(self,"results",function()
        return require("src.core.game4.dex.Pages").enter(self,species,function()
          self.found,self.entries,self.cursor,self.first=unpack(kept)
          self.results,self.notice=true,1
          return Search.results(self)
        end)
      end)
    elseif what=="cry" and species and not itself then
      Entry.cry(self,species)
      self:light("results",8,8)
    elseif what=="search" then
      List.remember(self)
      self:light("results",0,8)
      self.named=nil
      return Search.leave(self,"results",function()
        List.fill(self)
        return Search.menu(self,0)
      end)
    elseif what=="back" then
      -- The cover comes in from the left, and then opens again.
      List.remember(self)
      self:light("results",24,8)
      self.named,self.hideCursor=nil,true
      self:bar("results",24)
      self.show={lower=function(dex,kit) results.lower(dex,kit);List.cloak(dex,kit) end,
        upper=function(dex,kit) results.upper(dex,kit);List.lid(dex,kit) end,buttons=results.buttons}
      for i=1,18 do self.scroll=288-16*i;self:wait() end
      self.hideCursor,self.scroll=nil,0
      List.fill(self)
      self:page(List.page)
      return List.open(self)
    end
  end
end

-- The pages. opts: title and where, the picture, the message, how many choices
-- in how many columns, where they are and how a touch finds them.
local function pageOf(opts)
  local page={}
  function page.lower(self,kit)
    kit:back(2)
    for y=0,4 do love.graphics.draw(kit:layer(3,10,2,{w=32,h=5}),0,y*40) end
    local lit=opts.lit and opts.lit(self) or {}
    local key={}
    for _,box in ipairs(lit) do key[#key+1]=table.concat(box,",") end
    love.graphics.draw(kit:layer(58,opts.map,2,{key=table.concat(key,"/")..tostring(self.player.nationalDex),
      at=function(col,row,entry,source)
        if opts.at then entry=opts.at(self,col,row,entry,source) end
        for _,box in ipairs(lit) do
          if col>=box[1] and row>=box[2] and col<box[1]+box[3] and row<box[2]+box[4] then return entry%4096+3*4096 end
        end
        return entry
      end}))
    kit:print(self:message(opts.title[1]),opts.title[2],opts.title[3],2,2,2,1,"center")
    opts.draw(self,kit)
  end
  page.upper=menu.upper
  function page.buttons(self,kit)
    strip(self,kit,"page",70,{[40]=39,[216]=40})
    if self.at then Search.cursor(self,kit) end
  end
  return page
end

local function enter(self,page,notice,at)
  self:page(page)
  self.notice,self.at=notice,nil
  self:bar("page",20,24)
  self:fade(0)
  self.at=at or 0
end
local function finish(self,ok,at,old)
  if ok then self:effect(self.open)
  else
    self:effect(Sound.cancel)
    for k,v in pairs(old) do self.want[k]=v end
  end
  self:light("page",ok and 0 or 22,10)
  return Search.leave(self,"page",function() return Search.menu(self,at) end)
end
local function copy(want) local old={};for k,v in pairs(want) do old[k]=v end;return old end

local okBox,cancelBox={164,187,4,75},{164,187,180,251}
-- A page of n choices, columns wide. Those left of split lead down to OK, the
-- others to CANCEL, and from there the way back is the column it came from.
local function choices(self,page,opts)
  local n,columns=opts.count,opts.columns
  local old,came=copy(self.want),nil
  self.spots={}
  local hits={}
  for i=0,n-1 do
    local x,y=opts.place(i)
    self.spots[i]=spot(x,y,opts.anim)
    hits[i+1]=opts.box(x,y)
  end
  self.spots[n],self.spots[n+1]=spot(40,176,35),spot(216,176,35)
  hits[n+1],hits[n+2]=okBox,cancelBox
  enter(self,page,opts.notice)
  local function column(i) return opts.column and opts.column(i) or i%columns end
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(hits,x,y)
    if box and opts.off and opts.off(self,box-1) then box=nil end
    if x and not box then self:missed() end
    local chosen=box and box-1 or key=="z" and self.at
    if box then self.at=box-1 end
    if key=="escape" then chosen=n elseif key=="x" then chosen=n+1 end
    if direction[key] then
      local at,to=self.at,nil
      if at>=n then
        if key=="left" or key=="right" then to=at==n and n+1 or n
        else
          local side=at==n
          local c=came and (came<opts.split)==side and came or side and 0 or columns-1
          if key=="down" then to=c
          else
            for i=0,n-1 do if column(i)==c then to=i end end
            to=to or side and opts.last or n-1
          end
        end
      else
        local row,c=floor(at/columns),column(at)
        if key=="left" or key=="right" then
          local by=key=="left" and -1 or 1
          local begin=row*columns
          local wide=math.min(columns,n-begin)
          to=begin+(at-begin+by)%wide
        else
          to=at+(key=="up" and -columns or columns)
          for i=0,n-1 do
            if floor(i/columns)==row+(key=="up" and -1 or 1) and column(i)==c then to=i end
          end
          if to<0 or to>=n or column(to)~=c then to=c<opts.split and n or n+1;came=c end
        end
      end
      if opts.off and opts.off(self,to) then to=at end
      if to~=at then self.at=to;self:effect(self.move) end
    elseif chosen==n or chosen==n+1 then
      if chosen==n and opts.close then opts.close(self) end
      return finish(self,chosen==n,opts.from,old)
    elseif chosen then
      self:effect(self.open)
      opts.pick(self,chosen)
    end
  end
end

local function text(self,kit,id,x,y,font) kit:print(type(id)=="number" and self:message(id) or id,x,y,2,2,2,1,"center",font) end

local order=pageOf({map=62,title={26,68,8},
  lit=function(self) local i=self.want.order;return {{i%2==0 and 3 or 18,6+4*floor(i/2),11,2}} end,
  draw=function(self,kit)
    text(self,kit,value(self,"order"),188,8,4)
    for i=0,5 do text(self,kit,41+i,i%2==0 and 68 or 188,48+32*floor(i/2),4) end
  end})
function Search.order(self)
  return choices(self,order,{count=6,columns=2,split=1,anim=39,from=0,notice=2,
    place=function(i) return i%2==0 and 68 or 188,56+32*floor(i/2) end,
    box=function(x,y) return {y-8,y+7,x-44,x+43} end,
    pick=function(self,i) self.want.order=i end})
end

local function letter(i) return i==26 and 27 or i end
local name=pageOf({map=63,title={27,80,8},
  lit=function(self) local i=letter(self.want.letter);return {{4*(i%7)+3,4*floor(i/7)+5,2,2}} end,
  draw=function(self,kit)
    text(self,kit,value(self,"name"),156,8,4)
    for i=0,26 do text(self,kit,i==26 and 113 or 69+i,letter(i)%7*32+32,floor(letter(i)/7)*32+40,4) end
  end})
function Search.name(self)
  return choices(self,name,{count=27,columns=7,split=4,anim=40,from=1,notice=3,last=21,
    column=function(i) return letter(i)%7 end,
    place=function(i) return letter(i)%7*32+32,floor(letter(i)/7)*32+48 end,
    box=function(x,y) return {y-8,y+7,x-8,x+7} end,
    pick=function(self,i) self.want.letter=i end})
end

local kinds=pageOf({map=64,title={28,52,8},
  lit=function(self)
    local out={}
    for _,i in ipairs({self.want.type1,self.want.type2}) do out[#out+1]={i%4*8,5+3*floor(i/4),8,2} end
    return out
  end,
  draw=function(self,kit)
    text(self,kit,value(self,"type",1),133,8,4)
    text(self,kit,value(self,"type",2),203,8,4)
    for i=0,17 do text(self,kit,types[i],i%4*64+32,40+24*floor(i/4),4) end
  end})
function Search.type(self)
  return choices(self,kinds,{count=18,columns=4,split=2,anim=38,from=2,notice=4,
    place=function(i) return i%4*64+32,48+24*floor(i/4) end,
    box=function(x,y) return {y-8,y+7,x-29,x+28} end,
    -- Any takes away the later wish. A third type pushes out the first.
    pick=function(self,i)
      local want=self.want
      if i==17 then
        if want.type2~=17 then want.type2=17 else want.type1=17 end
      elseif want.type1==17 then want.type1=i
      elseif want.type2==17 then if want.type1~=i then want.type2=i end
      elseif want.type2~=i then want.type1,want.type2=want.type2,i end
    end,
    close=function(self) if self.want.type1==self.want.type2 then self.want.type2=17 end end})
end

local area=pageOf({map=67,title={31,80,8},
  lit=function(self) local i=self.want.area;return {{i%2==0 and 6 or 19,i<2 and 8 or 15,7,2}} end,
  -- Before the National Pokédex there is no word of Kanto.
  at=function(self,col,row,entry,source)
    if self.player.nationalDex or col<18 or col>26 or row<7 or row>10 then return entry end
    return source[(row==10 and 5 or 6)*32+col]
  end,
  draw=function(self,kit)
    text(self,kit,value(self,"area"),156,8,4)
    for i=0,3 do
      if i~=1 or self.player.nationalDex then text(self,kit,65+i,i%2==0 and 76 or 180,i<2 and 64 or 120,4) end
    end
  end})
function Search.area(self)
  return choices(self,area,{count=4,columns=2,split=1,anim=38,from=5,notice=7,
    place=function(i) return i%2==0 and 76 or 180,i<2 and 72 or 128 end,
    box=function(x,y) return {y-8,y+7,x-28,x+27} end,
    off=function(self,i) return i==1 and not self.player.nationalDex end,
    pick=function(self,i) self.want.area=i end})
end

local body=pageOf({map=68,title={32,88,8},
  lit=function(self) local i=self.want.body;return {{6*(i%5)+2,5*(floor(i/5)+1),4,4}} end,
  draw=function(self,kit)
    if self.want.body~=14 then kit:sprite("body",self.want.body,152,20) end
    for i=0,13 do kit:sprite("body",i,32+48*(i%5),56+40*floor(i/5)) end
  end})
function Search.body(self)
  return choices(self,body,{count=15,columns=5,split=3,anim=34,from=6,notice=8,
    place=function(i) return 32+48*(i%5),56+40*floor(i/5) end,
    box=function(x,y) return {y-16,y+15,x-16,x+15} end,
    pick=function(self,i) self.want.body=i end})
end

-- Two sliders: the largest above and the smallest below.
local sliderBoxes={{49,70,230,245},{49,70,10,25},{121,142,230,245},{121,142,10,25},{46,73,26,229},{118,145,26,229},
  okBox,cancelBox}
local digitAt={height={-20,-12,4,12},weight={-20,-12,-4,4,20}}
local function sliderPage(kind)
  return pageOf({map=kind=="height" and 65 or 66,title={kind=="height" and 29 or 30,kind=="height" and 44 or 32,8},draw=function(self,kit)
    text(self,kit,value(self,kind,"Min"),kind=="height" and 108 or 100,8,4)
    text(self,kit,value(self,kind,"Max"),kind=="height" and 180 or 188,8,4)
    for i,which in ipairs({"Max","Min"}) do
      local step,y=self.want[kind..which],i==1 and 68 or 132
      local x=step+52
      local pressed=self.arrow
      local arrowY=i==1 and 60 or 132
      kit:sprite("main",pressed and pressed[1]==2*i and 57 or step==0 and 58 or 56,18,arrowY,
        {pal=1,tick=pressed and self.tick-pressed[2] or 0})
      kit:sprite("main",pressed and pressed[1]==2*i-1 and 54 or step==152 and 55 or 53,238,arrowY,
        {pal=1,tick=pressed and self.tick-pressed[2] or 0})
      kit:sprite("main",(kind=="height" and 67 or 41)+i-1,x,y,{pal=1})
      local whole,part=self.data:slider(kind,step)
      local digits=kind=="height" and ("%2d%02d"):format(whole,part) or ("%4d%d"):format(whole,part)
      for j=1,#digits do
        local n=tonumber(digits:sub(j,j))
        if n then kit:sprite("main",43+n,x+digitAt[kind][j],i==1 and 64 or 136) end
      end
    end
    if self.at and self.at<2 then self.spots[self.at].x=self.want[kind..(self.at==0 and "Max" or "Min")]+52 end
  end})
end
local pages={height=sliderPage("height"),weight=sliderPage("weight")}

local function slide(self,kind)
  local want,old=self.want,copy(self.want)
  local top,bottom=kind.."Max",kind.."Min"
  self.spots={[0]=spot(52,60,62),spot(204,132,62),spot(40,176,35),spot(216,176,35)}
  enter(self,pages[kind],kind=="height" and 5 or 6)
  local held=0
  -- One step, and more the longer it is held: 8, 16 and 32 at a time.
  local function push(which)
    local name,by=which<=2 and top or bottom,which%2==1 and 1 or -1
    local low,high=which<=2 and want[bottom] or 0,which<=2 and 152 or want[top]
    if by>0 and want[name]>=high or by<0 and want[name]<=low then return end
    self:effect(self.open)
    self.arrow={which,self.tick}
    self:wait(math.max(1,self:kit():length("main",by>0 and 54 or 57)))
    self.arrow=nil
    held=math.min(24,held+1)
    want[name]=math.max(low,math.min(high,want[name]+by*(held>=24 and 32 or held>=16 and 16 or held>=8 and 8 or 1)))
  end
  local ways={[0]={2,1},{0,back},{1,0},{1,0}}
  local came=2
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(sliderBoxes,x,y)
    if x and not box then self:missed() end
    if not key and not x and not self.holding and not (self.stylus and self.stylus:held()) then held=0 end
    if box and box<=4 then
      self.at=box<=2 and 0 or 1
      push(box)
      while self.stylus and self.stylus:held() do
        local px,py=self.stylus:held()
        if px and self.hit(sliderBoxes,px,py)==box then push(box) end
        self:wait()
      end
      held=0
    elseif box==5 or box==6 then
      -- The handle goes where the finger is. Past the other it springs back.
      local which=box==5 and top or bottom
      local before=want[which]
      self.at=box-5
      while true do
        local px=self.stylus and self.stylus:held() or not self.stylus and x
        if not px then break end
        local to=math.max(0,math.min(152,floor(px)-52))
        if to~=want[which] then want[which]=to;self:effect(self.move) end
        self:wait()
      end
      if want[top]<want[bottom] then want[which]=before end
    elseif box==7 or key=="escape" or key=="z" and self.at==2 then
      return finish(self,true,kind=="height" and 3 or 4,old)
    elseif box==8 or key=="x" or key=="z" and self.at==3 then
      return finish(self,false,kind=="height" and 3 or 4,old)
    elseif (key=="left" or key=="right") and self.at<2 then push(self.at*2+(key=="right" and 1 or 2))
    elseif direction[key] then
      local to
      if key=="left" or key=="right" then to=self.at==2 and 3 or 2
      else to=ways[self.at][direction[key]] end
      if to==back then to=came end
      if self.at>=2 and to<2 then came=self.at end
      self.at=to
      self:effect(self.move)
    end
  end
end
function Search.height(self) return slide(self,"height") end
function Search.weight(self) return slide(self,"weight") end

return Search
