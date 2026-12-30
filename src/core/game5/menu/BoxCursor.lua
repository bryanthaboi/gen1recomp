-- Where the PC Box pointer rests, overlay 170 0x021ef274 to 0x021f13fc.
-- Slots count from 1. A place names its neighbors for up, down, left and
-- right, and a neighbor in a table goes back to where the pointer came from.
local Cursor={}
local floor=math.floor
local opposite={up="down",down="up",left="right",right="left"}

local function add(t,id,x,y,up,down,left,right,box)
  t[id]={x=x,y=y,up=up,down=down,left=left,right=right,box=box}
  t.order[#t.order+1]=id
end

local lists={{"l1"},{"l2"},{"l3"},{"l4"},{"l4"}}
local trays={{"t1"},{"t1"},{"t3"},{"t5"},{"t5"}}
local listLeft={"l1","l2","l3","l4","l4"}
local trayLeft={"t2","t2","t4","t6","t6"}

local function grid(t,side,footer)
  local rights=side=="list" and lists or side=="tray" and trays
  local lefts=side=="list" and listLeft or side=="tray" and trayLeft
  for n=1,30 do
    local c,r=(n-1)%6,floor((n-1)/6)
    add(t,n,24+24*c,36+24*r,r==0 and "title" or n-6,r<4 and n+6 or footer and "footer" or "title",
      c==0 and (lefts and lefts[r+1] or n+5) or n-1,c==5 and (rights and rights[r+1] or n-5) or n+1,
      {12+24*c,40+24*r,35+24*c,63+24*r})
  end
  add(t,"title",84,16,footer and "footer" or 25,{1},nil,nil,{27,18,140,38})
end

local function rows(t,first,last)
  for i=first,last do
    add(t,"r"..i,212,24*i-12,"r"..(i==first and last or i-1),"r"..(i==last and first or i+1),nil,nil,
      {168,24*i-8,255,24*i+15})
  end
end

local function button(t,width) add(t,"footer",44,168,{25},"title",nil,nil,{0,168,width,191}) end

local function tray(t,x,left)
  local at={{24,16},{64,24},{24,48},{64,56},{24,80},{64,88}}
  for i,v in ipairs(at) do
    local row=floor((i-1)/2)
    local up,down="t"..((i-3)%6+1),"t"..((i+1)%6+1)
    local before,after="t"..(i-1),"t"..(i+1)
    if left then
      if i%2==1 then before={({6,18,24})[row+1]} else after={({1,13,25})[row+1]} end
    end
    add(t,"t"..i,x+v[1],36+v[2],up,down,before,after,{x+v[1]-10,40+v[2],x+v[1]+13,63+v[2]})
  end
end

local function list(t,free)
  local back,ahead={6,12,18,24},{1,7,13,19}
  for i=1,4 do
    add(t,"l"..i,212,34*i-12,i>1 and "l"..(i-1) or "above",i<4 and "l"..(i+1) or "below",
      not free and {back[i]} or nil,not free and ahead[i] or nil,{200,34*i-12,223,34*i+11})
  end
end

local made={}
local function make(name,build)
  if not made[name] then
    made[name]={order={}}
    build(made[name])
  end
  return made[name]
end

-- The box, with the box list or a tray at the right while something is held.
function Cursor.box(side,footer)
  return make("box"..tostring(side)..tostring(footer),function(t)
    if side=="list" then list(t) elseif side=="tray" then tray(t,168,true) end
    grid(t,side,footer)
    if footer then button(t,side and 87 or 95) end
  end)
end

-- The party or Battle Box over the box.
function Cursor.tray(footer)
  return make("tray"..tostring(footer),function(t)
    tray(t,16)
    t.t1.left,t.t6.right=footer and "t1" or "t6",footer and "footer" or "t1"
    if footer then
      t.t1.up,t.t2.up,t.t5.down,t.t6.down="footer","footer","footer","footer"
      add(t,"footer",44,168,{"t6"},"t1","t6","t1",{0,168,95,191})
    end
  end)
end

function Cursor.rows(first,last)
  return make("rows"..first..last,function(t) rows(t,first,last) end)
end

function Cursor.list() return make("list",function(t) list(t,true) end) end

-- 0x021f0284
function Cursor.marks()
  return make("marks",function(t)
    for i=1,6 do
      local c,r=(i-1)%2,floor((i-1)/2)
      add(t,"m"..i,200+32*c,36+24*r,r>0 and "m"..(i-2) or nil,r<2 and "m"..(i+2) or "ok",
        "m"..(i-c),"m"..(i-c+1),{188+32*c,44+24*r,203+32*c,59+24*r})
    end
    add(t,"ok",212,108,{"m5"},"no",nil,nil,{168,112,255,135})
    add(t,"no",212,132,"ok",nil,nil,nil,{168,136,255,159})
  end)
end

function Cursor.place(slot)
  return make("place"..slot,function(t)
    local c,r=(slot-1)%6,floor((slot-1)/6)
    add(t,slot,24+24*c,36+24*r,"title","title","title","title",{12+24*c,40+24*r,35+24*c,63+24*r})
    add(t,"title",84,16,nil,nil,nil,nil,{27,18,140,38})
  end)
end

-- Moves from a place, returning the next one and what to go back to.
function Cursor.move(t,at,from,key)
  local place=t[at]
  local to=place and place[key]
  if not to then return at,from end
  if type(to)=="table" then to=t[from] and from or to[1] end
  local back=t[to] and t[to][opposite[key]]
  return to,type(back)=="table" and at or nil
end

function Cursor.at(t,x,y)
  for _,id in ipairs(t.order) do
    local b=t[id].box
    if x>=b[1] and x<=b[3] and y>=b[2] and y<=b[4] then return id end
  end
end

return Cursor
