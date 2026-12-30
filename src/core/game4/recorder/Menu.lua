-- The Vs. Recorder's title and menu (vs_recorder_title.c, vs_recorder_menu.c).
-- What is chosen flies to the upper screen and stays there while its own menu
-- comes in.
local Art = require("src.core.game4.recorder.Art")
local Cursor = require("src.core.game4.recorder.Cursor")
local DressUp = require("src.core.game4.DressUp")
local Page = require("src.core.game4.frontier.Page")
local Save = require("src.core.game4.recorder.Save")
local Menu = {}
local yield,floor,min=coroutine.yield,math.floor,math.min

-- {text, sign, a page, a menu or "back" and "leave", the place of a video}
local others={{8,7,"video",1},{8,7,"video",2},{8,7,"video",3},{3,5,"back"}}
local gone={{41,7,"delete",1},{41,7,"delete",2},{41,7,"delete",3},{3,5,"back"}}
local delete={{39,6,"delete",0},{40,7,gone},{3,5,"back"}}
local videos={{4,6,"video",0},{5,7,others},{6,1,delete},{3,5,"back"}}
local root={{0,0,videos},{1,3,"prints"},{2,4,"leave"}}
local short={root[1],root[3]}

-- asm/vs_recorder_screen_data.s
local newest={{105,7,"list","newest"},{106,0,"search"},{107,8,"number"},{3,3,"back"}}
local off={{130,4,"leave"},{131,3,"back"},ask=193}
local desks={
  [2]={{103,2,newest},{104,6,{{130,4,"send"},{3,3,"back"},ask=301},mine=true},{2,9,off}},
  [4]={{78,0,"rankings","current"},{79,1,"rankings","last"},{2,2,off}},
  [5]={{52,0,"photos","view"},{51,0,"photos","send"},{2,2,off}},
  [6]={{59,1,"boxes","view"},{58,1,"boxes","send"},{2,2,off}},
  [3]={{92,0,"list","colosseum"},{93,1,"list","frontier"},{2,2,{{130,5,"leave"},{131,4,"back"},ask=193}}},
}

-- The Frontier's part is there from the first visit to its gatehouse on.
function Menu.root(p,mode) return desks[mode] or p.flags["2507"] and root or short end

local function row(self,entry,x,y)
  local kept=type(entry[4])=="number" and entry[4]>0 and Save.subject(self.p,entry[4])
  return {text=kept and self:text(7,kept.name) or self:text(entry[1]),anim=entry[2],x=x,y=y,entry=entry}
end

-- The rows come from below, one after the other.
local function slide(self)
  local menu=self.menu
  local n=#menu
  local low=(5-n)*16
  self.choices={}
  for i,entry in ipairs(menu) do self.choices[i]=row(self,entry,42,low+169) end
  self:blend(self.main,"rows",16)
  yield()
  local level,angles=16,{}
  repeat
    level=math.max(0,level-1)
    self:blend(self.main,"rows",level)
    local there=0
    for i,one in ipairs(self.choices) do
      local at=angles[i] or {wait=(i-1)*4,angle=90}
      angles[i]=at
      local to=25+(i-1)*36+low
      if at.wait>0 then at.wait=at.wait-1
      elseif one.y==to then there=there+1
      else
        one.y=math.max(to,one.y-8)
        one.x=42+Cursor.wobble(at.angle)*16
        at.angle=at.angle-4
      end
    end
    yield()
  until there==n
  self:blend(self.main,"rows",0)
end

-- Rows that go somewhere in so many frames. step is false once they are there.
local function to(row,x,y,frames,cursor)
  local dx,dy=(x-row.x)/frames,(y-row.y)/frames
  local function whole(v) return v<0 and math.ceil(v) or floor(v) end
  return {row=row,x=x,y=y,dx=whole(dx),dy=whole(dy),left=frames,cursor=cursor}
end
local function step(moves)
  local going=false
  for _,m in ipairs(moves) do
    if m.left>0 then
      m.left,going=m.left-1,true
      local r=m.row
      if m.left==0 then r.x,r.y=m.x,m.y else r.x,r.y=r.x+m.dx,r.y+m.dy end
      if m.cursor then m.cursor:aim(floor(r.x)+16,r.y) end
    end
  end
  return going
end

-- Where the path is on the upper screen when nothing moves.
function Menu.stack(self)
  local d=#self.path
  for i,one in ipairs(self.path) do
    local back=d-i
    one.shown,one.dim=true,back>0
    one.x=back>0 and 50-(back+1)*4 or 50
    one.y=back>0 and back*16+(4-back)*36+25 or 169
  end
end

local function choose(self,index)
  local chosen,n,d=self.choices[index],#self.choices,#self.path
  local cursor=self.main.cursor
  cursor:show(floor(chosen.x)+16,chosen.y)
  yield()
  local moves,up={},nil
  for i,one in ipairs(self.choices) do
    if i==index then up=to(one,one.x,-48,8,cursor) moves[i]=up
    else moves[i]=to(one,one.x,min(221,205+(5-n)*16),8) end
  end
  local level,path=0,nil
  repeat
    level=min(16,level+2)
    self:blend(self.main,"rows",level)
    local going=step(moves)
    if path then going=step(path) or going end
    if up.left==2 and not path then
      path={}
      for i,one in ipairs(self.path) do
        path[i]=to(one,one.x-4,(d-i+1)*16+(4-(d-i+1))*36+25,4)
        one.dim=true
      end
      local new=row(self,chosen.entry,50,(5-n)*16+201)
      new.shown,self.path[d+1]=true,new
      path[d+1]=to(new,50,169,4)
    end
    yield()
  until not going
  cursor:hide()
  self.choices=nil
end

local function back(self)
  local d,n=#self.path,#self.choices
  local moves={}
  for i,one in ipairs(self.path) do
    local deep=d-i+1
    moves[i]=i==d and to(one,one.x,217,4,self.main.cursor) or to(one,one.x+4,(5-deep)*36+29+deep*16,4)
  end
  yield()
  repeat
    step(moves)
    yield()
  until moves[d].left<=2
  self.path[d]=nil
  for i,one in ipairs(self.path) do one.dim=i<d-1 end
  self.path.last=moves[d].row
  for _,one in ipairs(self.choices) do moves[#moves+1]=to(one,one.x,min(221,(5-n)*16+205),8) end
  local level=0
  repeat
    level=min(16,level+2)
    self:blend(self.main,"rows",level)
    local going=step(moves)
    yield()
  until not going
  self.path.last=nil
end

-- The edges of the touch screen change the colours, for as long as the stylus
-- rests there. L and R do too.
local function dye(self,by)
  self:effect(1403)
  local scheme=(self.scheme+by)%Save.schemes
  yield()
  self.scheme=scheme
  local new=Art.paleOf(scheme) -- what it fades to is already the new one's
  for level=2,16,2 do
    for _,engine in pairs(self.engines) do self:blend(engine,"all",level,new) end
    yield()
  end
  self.art:dye(scheme)
  self:wait(2)
  for level=14,0,-2 do
    for _,engine in pairs(self.engines) do self:blend(engine,"all",level,new) end
    yield()
  end
  self:blend(self.sub,"logo",0)
end

-- src/application/vs_recorder/vs_recorder_ui.c:198
local function nothing(self,entry)
  if entry[4]~="send" then return end
  if entry[3]=="photos" and not DressUp.saved(self.p,0) then return 290 end
  if entry[3]=="boxes" and self.boxSent then return 273 end
end

local function pick(self,index)
  local entry=self.choices[index].entry
  local why=nothing(self,entry)
  if why then
    self:effect(1404)
    self.sub.notice=self:text(why)
    return
  end
  local slot=entry.mine and 0 or type(entry[4])=="number" and entry[4]
  if slot and not Save.subject(self.p,slot) then
    self:effect(1404)
    self.sub.notice=self:text(entry.mine and 129 or 269)
    return
  end
  self:effect(1403)
  return index
end

-- Waits for a choice.
local function wait(self)
  local cursor,at=self.main.cursor,self.at or 1
  local function point()
    local one=self.choices[at]
    cursor:show(floor(one.x)+16,one.y)
  end
  if self.keyed then point() end
  while true do
    self.idle=true
    yield()
    self.idle=nil
    local keys=self.keys
    if self:any() and not self.menu.ask then self.sub.notice=nil end
    local rest=self.mode==0 and self:stylus()
    local touch=keys.touch or rest and {self:stylus()}
    if self.mode==0 and (keys.l or keys.left or touch and touch[1]<8) then
      cursor:hide() dye(self,-1)
      if self.keyed then point() end
    elseif self.mode==0 and (keys.r or keys.right or touch and touch[1]>=248) then
      cursor:hide() dye(self,1)
      if self.keyed then point() end
    elseif keys.touch then
      self.keyed=nil
      cursor:hide()
      for i,one in ipairs(self.choices) do
        if Page.within(keys.touch,floor(one.x),one.y-16,floor(one.x)+160,one.y+16) then
          at=i
          if pick(self,i) then return i end
        end
      end
    elseif keys.up or keys.down then
      if self.keyed then at=(at-1+(keys.up and -1 or 1))%#self.choices+1 end
      self.keyed=true
      point()
    elseif keys.a or keys.b then
      if keys.b then at=#self.choices end
      self.keyed=true
      point()
      if pick(self,at) then return at end
    end
  end
end

-- ------- the title

local function title(self)
  local main,sub,art=self.main,self.sub,self.art
  self:flip(true)
  self:blend(main,"menu",16,art.dark)
  self:blend(sub,"but",16,art.dark)
  main.cursor.anim,sub.cursor.anim=1,1
  self:dim(false)
  sub.cursor:place(128,16) sub.cursor:aim(128,216)
  sub.cursor.seen,sub.cursor.on=true,true
  self:effect(1398)
  self:wait(26)
  main.cursor:place(128,-16) main.cursor:aim(128,96)
  main.cursor.seen,main.cursor.on=true,true
  self:wait(18)
  main.lines={function(a) a:middle(self:text(192),64,128,128,1,14) end}
  main.shown=true
  sub.cursor:hide()
  for _,level in ipairs({4,8,12,16,16,12,8,4,0}) do
    self:blend(main,"words",level,art.white)
    yield()
  end
  repeat yield() until self:any()
  if not self.keys.touch then self.keyed=true end
  main.shown=false
  main.cursor:hide()
  main.cursor.anim,sub.cursor.anim=0,0
  yield()
  self.bars=Cursor.Bars.new()
  self:effect(1395)
  yield()
  for level=14,0,-2 do
    self:blend(main,"but",level,art.dark)
    self:blend(sub,"but",level,art.dark)
    yield()
  end
  self:blend(sub,"logo",16)
  yield()
  self.titled=true
  repeat yield() until self.bars:settled()
  main.cursor:show(128,96)
  for _,level in ipairs({15,14,15}) do self:blend(sub,"logo",level) yield() end
  for level=14,0,-1 do self:blend(sub,"logo",level) yield() end
end

-- CANCEL.
local function leave(self)
  self.main.cursor:hide()
  self.sub.cursor:hide()
  yield()
  for level=2,16,2 do
    self:blend(self.main,"but",level,self.art.dark)
    self:blend(self.sub,"but",level,self.art.dark)
    yield()
  end
  self:wait(5)
  self:dim(true)
end

local pages={video="Video",delete="Delete",prints="Prints",list="List",search="Search",number="Pad",send="Send",photos="DressUp",boxes="Boxes",rankings="Rankings"}

function Menu.run(self)
  self.menu,self.path,self.menus=Menu.root(self.p,self.mode),{},{}
  title(self)
  while true do
    slide(self)
    self.main.cursor:hide()
    if self.menu.ask then self.sub.notice=self:text(self.menu.ask) end
    local index=wait(self)
    local entry=self.choices[index].entry
    local what=entry[3]
    self.sub.notice=nil
    if what=="leave" then return leave(self) end
    self.at=nil
    if what=="back" then
      back(self)
      self.choices,self.menu=nil,table.remove(self.menus)
    else
      choose(self,index)
      if type(what)=="table" then self.menus[#self.menus+1],self.menu=self.menu,what
      else
        self.selection=entry[4]
        require("src.core.game4.recorder."..pages[what]).run(self)
        self.at=nil
      end
    end
  end
end

-- What is on every way into a page and out of it: the menu fades, the engines
-- change places, unless the page has its buttons where the menu was.
function Menu.away(self,stay)
  for level=2,16,2 do
    self:blend(self.main,"rows",level)
    self:blend(self.sub,"rows",level)
    self:blend(self.sub,"logo",level)
    yield()
  end
  yield()
  self.hidden,self.path=self.path,{}
  if not stay then self:flip(false) end
  yield()
end
-- One level up, as it was before the page was chosen.
function Menu.home(self)
  self.path=self.hidden
  self.path[#self.path]=nil
  Menu.stack(self)
  for _,engine in pairs(self.engines) do
    engine.paper,engine.panel,engine.lines,engine.front,engine.buttons,engine.shown,engine.tiles=nil,nil,{},nil,nil,nil,nil
    engine.glass={0,31}
  end
  self.alone=nil
  self.main.cursor:hide()
  self.sub.cursor:hide()
  self:flip(true)
  self:blend(self.sub,"rows",16)
  self:blend(self.sub,"logo",16)
  yield()
  for level=14,0,-2 do
    self:blend(self.sub,"rows",level)
    self:blend(self.sub,"logo",level)
    yield()
  end
end

return Menu
