-- The Dress-Up Shop: the tray and the stage, what goes where, the pictures on
-- the wall and the field commands. Played by stylus and by key, frame by
-- frame. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold dress-up")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
love.mouse={isDown=function() return false end}
local Ops=require("src.core.game4.field.ops.Fashion").ops
local DressUp=require("src.core.game4.DressUp")
local Identity=require("src.core.game4.Identity")
local Mail=require("src.core.game4.Mail")
local Pictures=require("src.core.game4.dressup.Pictures")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local check,eq=T.check,T.eq

local function player(case,backdrops)
  local p=Profile.new(0,"Ethan")
  p.trainerId,p.flags,p.vars,p.settings=4242,{},{},{2}
  p.party={{species=155,level=20,moves={33},pid=12345678,gender=0},{species=25,level=5,moves={33},pid=99,gender=1}}
  Profile.get(p,"accessories")
  for id,many in pairs(case or {}) do p.accessories[tostring(id)]=many end
  Profile.get(p,"fashion").backdrops=backdrops or {}
  return p
end
local function game(p,stylus)
  local self={cart=cart,player=p,sounds={},stylus=stylus~=false}
  self.audio={effect=function(_,id) self.sounds[#self.sounds+1]=id end}
  return self
end
local function run(g,n) for _=1,n or 1 do if g.pc then g.pc:update(1/30) end end end
local function key(g,k,n) g.pc:action(k); run(g,n or 1) end
local function ask(g,no,n) key(g,no and "x" or "z",n or 12) end

-- The stylus rests where rest says, and is lifted when that is nil.
local function open(p,slot,explains,stylus)
  local g=game(p,stylus)
  local e=DressUp.open(g,p.party[slot or 1],explains,function(kept) g.kept=kept end)
  e.touching=function() if g.rest then return g.rest[1],g.rest[2] end end
  run(g,14)
  return g,e
end
local function down(g,x,y) g.pc:pointer(x,y); g.rest={x,y}; run(g) end
local function to(g,x,y) g.rest={x,y}; run(g) end
local function up(g,n) g.rest=nil; run(g,n or 8) end
local function drag(g,x,y,tx,ty,n) down(g,x,y); to(g,tx,ty); up(g,n) end
local function solid(item)
  for y=0,item.h-1 do for x=0,item.w-1 do
    if item.picture:solid(x,y) then return item.x+x,item.y+y,x,y end
  end end
end

-- ------- the pictures
do
  local wrong=0
  for id=0,99 do
    local picture=Pictures.accessory(cart,id)
    local size={[16]=true,[32]=true,[64]=true}
    if not size[picture.w] or not size[picture.h] or picture.colors[3]>2 then wrong=wrong+1 end
  end
  eq(wrong,0,"100 accessories of three sizes")
  for id=0,17 do
    local picture=Pictures.backdrop(cart,id)
    check(picture.w==32 and picture.h==32 and picture:solid(16,16),"backdrop "..id)
  end
  -- A picture in the wrong order is noise from edge to edge.
  for species=1,493 do
    for _,pid in ipairs({0,255}) do
      local gender=Identity.gender(cart,species,pid)
      local ok,picture=pcall(Pictures.mon,cart,species,gender,0,false)
      local drawn=0
      for _,v in ipairs(ok and picture.pixels or {}) do if v~=0 then drawn=drawn+1 end end
      if drawn<150 or drawn>5200 then wrong=wrong+1 end
    end
  end
  eq(wrong,0,"every Pokémon")
  local plain,moved=Pictures.mon(cart,327,0,0,false,0),Pictures.mon(cart,327,0,0,false,0xffffffff)
  local spots,odd=0,0
  for i,v in ipairs(plain.pixels) do
    local to=moved.pixels[i]
    if v~=to then
      spots=spots+1
      if math.abs(v-to)~=5 or math.min(v,to)<1 or math.min(v,to)>3 then odd=odd+1 end
    end
  end
  check(spots>30 and odd==0,"Spinda's spots move with its personality ("..spots..")")
  eq(Pictures.mon(cart,25,0,0,false,1),Pictures.mon(cart,25,0,0,false,2),"nobody else has any")
  T.same({Pictures.files(155,1,0,true)},{"pbr/pokegra.narc",932,935},"females first, then what shines")
  T.same({Pictures.files(201,2,3,false)},{"pbr/otherpoke.narc",15,0x88},"a letter")
  T.same({Pictures.files(479,2,2,true)},{"a/1/1/4",0x8F,0xF1},"a form that came later")
  T.same({Pictures.files(172,0,1,false)},{"a/1/1/4",0x9D,0xFE},"the Pichu of the forest")
  for species,most in pairs({[412]=2,[413]=2,[422]=1,[423]=1,[351]=3,[386]=3,[201]=27,[421]=1,[493]=17,
      [492]=1,[479]=5,[487]=1,[172]=1}) do
    for form=0,most do
      for shiny=0,1 do
        local ok,picture=pcall(Pictures.mon,cart,species,0,form,shiny==1)
        check(ok and picture.edge.left<40,species.." as "..form)
      end
    end
  end
end

-- ------- the tray
do
  local case={}
  for id=0,99 do case[id]=id<61 and 9 or 1 end
  local p=player(case,{17,3,0,1,2,4,5,6,7,8})
  local g,e=open(p)
  local total=0
  for page=1,14 do total=total+#e.pages[0][page] end
  eq(total,61*9+39,"everything in the Case lies there")
  local out=0
  for page=1,14 do for _,item in ipairs(e.pages[0][page]) do
    if DressUp.page(item.id)~=page or item.x<10 or item.x+item.w>118 or item.y<18 or item.y+item.h>143 then
      out=out+1
    end
  end end
  eq(out,0,"on its page and inside")
  eq(#e.pages[1][1],9,"nine backdrops to a page")
  local first=e.pages[1][1][1]
  check(first.id==17 and first.x==16 and first.y==24,"in the order they were given")
  eq(e.pages[1][1][9].x,80,"three across")
  eq(e.pages[1][2][1].id,8,"the tenth")
  eq(e.backdrop,0,"the first backdrop, had or not")
  -- Pages by key.
  key(g,"down",20)
  eq(e.at[0],2,"the next page")
  eq(g.sounds[#g.sounds],1664,"with its sound")
  check(not e.swap,"has fallen in")
  local item=e.pages[0][2][1]
  check(item.y>=18 and item.y+item.h<=143,"to where it belongs")
  local old=e.pages[0][1][1]
  check(old.y>=18 and old.y+old.h<=143,"and the old one is put back")
  key(g,"up",20) key(g,"up",20)
  eq(e.at[0],14,"round to the last one")
  key(g,"right",5)
  check(e.group==1 and g.sounds[#g.sounds]==1660,"backdrops")
  key(g,"left",5)
  check(e.group==0 and e.at[0]==14,"and back to the same page")
  -- And by stylus.
  down(g,60,160) check(e.looks[1]==1,"pressed") up(g,20)
  check(e.at[0]==1 and e.looks[1]==0,"the arrow on the screen")
  down(g,150,170) up(g)
  eq(e.group,1,"the tab")
  down(g,30,40)
  check(e.backdrop==17 and g.sounds[#g.sounds]==1661,"a touch is enough for a backdrop")
  check(e.message.text~="","and names it")
  up(g)
  eq(#e.pages[1][1],9,"it stays on the tray")
end
do
  local p=player({[0]=1,[99]=1})
  local g,e=open(p)
  key(g,"down",20)
  eq(e.at[0],14,"empty pages are left out")
  key(g,"right",5) key(g,"down",20)
  eq(e.at[1],1,"no backdrops, no pages")
  check(not e.swap,"nothing moves")
end

-- ------- on the stage
do
  local p=player({[0]=9,[7]=9},{2})
  local g,e=open(p)
  local mon=e.mon
  check(mon.x==152 and mon.y==16,"in the middle")
  local item=e.pages[0][1][1]
  -- In front of the Pokémon.
  local x,y,dx,dy=solid(item)
  item=nil
  down(g,x,y)
  item=e.carry.item
  local bodyX,bodyY=solid(mon)
  for py=39,45 do if mon.picture:solid(40,py) then bodyX,bodyY=mon.x+40,mon.y+py end end
  local offX,offY=x-item.x,y-item.y
  to(g,bodyX-8+offX,bodyY-8+offY)
  up(g)
  check(e.front[1]==item and #e.front==2 and #e.back==0,"on top of the Pokémon")
  eq(g.sounds[#g.sounds],1514,"it is put down")
  -- Beside it: behind.
  local other=e.pages[0][1][1]
  x,y,dx,dy=solid(other)
  down(g,x,y)
  other=e.carry.item
  to(g,142+x-other.x,124+y-other.y)
  up(g)
  local left=e.back[1]==other
  check(left or e.front[1]==other,"in the corner")
  if left then check(#e.back==1,"which is behind it") end
  -- The Pokémon takes along what is on it.
  local fromX,fromY=item.x-mon.x,item.y-mon.y
  local px,py
  for ty=79,0,-1 do for tx=0,79 do
    local sx,sy=mon.x+tx,mon.y+ty
    if not px and mon.picture:solid(tx,ty) and sy<143 then
      local free=true
      for _,o in ipairs({item,other}) do
        if sx>=o.x-4 and sx<o.x+o.w+4 and sy>=o.y-4 and sy<o.y+o.h+4 then free=false end
      end
      if free then px,py=sx,sy end
    end
  end end
  down(g,px,py)
  eq(e.carry and e.carry.item,mon,"the Pokémon itself")
  to(g,px+200,py+200)
  up(g)
  local edge=mon.picture.edge
  check(mon.x+80-edge.right<=246 and mon.y+80-edge.bottom<=143,"stays inside")
  check(mon.x+80-edge.right==246 or item.x+item.w==246,"at the edge")
  check(item.x-mon.x==fromX and item.y-mon.y==fromY,"with what is on it")
  eq(e.front[#e.front],mon,"and behind that")
  -- Back to the tray.
  local ix,iy=solid(item)
  local held=#e.pages[0][1]
  drag(g,ix,iy,60,60)
  eq(#e.pages[0][1],held+1,"taken off again")
  check(item.x+ix-item.x~=nil and item.x>=10 and item.x+item.w<=118,"where it was let go")
  -- Between the two it flies to somewhere on the tray.
  ix,iy=solid(other)
  drag(g,ix,iy,128,60,12)
  eq(g.sounds[#g.sounds],1666,"nowhere")
  check(other.x>=10 and other.x+other.w<=118 and other.y>=18 and other.y+other.h<=143,"flies back")
  eq(#e.front+#e.back,1,"only the Pokémon is left")
end
do
  -- No more than ten.
  local p=player({[0]=9,[1]=9})
  local g,e=open(p)
  for i=1,11 do
    local item=e.pages[0][1][1]
    local x,y=solid(item)
    down(g,x,y)
    item=e.carry.item
    to(g,180+x-item.x,60+y-item.y)
    up(g,10)
    if i==10 then eq(#e.front+#e.back,11,"ten of them") end
  end
  eq(#e.front+#e.back,11,"and no more")
  eq(e.message.text,"There is no more space.","says so")
  eq(#e.pages[0][1],8,"the last one is back on the tray")
end

-- ------- DONE!
do
  local p=player({[0]=2},{5})
  local g,e=open(p)
  local item=e.pages[0][1][1]
  local x,y=solid(item)
  down(g,x,y)
  item=e.carry.item
  to(g,192-8+x-item.x,60-8+y-item.y)
  up(g)
  local at,mon={item.x,item.y},{e.mon.x,e.mon.y}
  key(g,"z",70)
  eq(e.question,"Is your Pokémon all dressed up?","asked")
  check(e.mon.x==mon[1]-64 and e.mon.y==mon[2]+40,"in the middle of the screen")
  check(e.prompt~=nil,"by the two buttons")
  ask(g,true,90)
  check(g.pc==e and not e.question and e.mon.x==mon[1] and item.x==at[1],"no: on with it")
  eq(e.at[0],1,"from the first page")
  check(not e.swap and e.low==0,"with the buttons back")
  key(g,"z",70) ask(g)
  eq(e.question,"Would you like to save this design?","and kept?")
  ask(g,true,30)
  check(not g.pc and g.kept==false and not DressUp.saved(p,0),"no: nothing is kept")
  eq(Records.get(p,2),0,"or scored")
end
do
  local p=player({[0]=2,[30]=1},{5})
  local g,e=open(p,2,true)
  check(e.above and e.message.text~="","the first time it is explained")
  run(g,200)
  check(e.message.arrow,"page by page")
  local pages=0
  while e.above and pages<20 do key(g,"z",200) pages=pages+1 end
  eq(pages,7,"seven of them")
  check(not e.above and e.message.text=="","until the end")
  check(not e.done,"without pressing DONE!")
  local item=e.pages[0][1][1]
  local x,y=solid(item)
  down(g,x,y)
  item=e.carry.item
  to(g,192-8+x-item.x,60-8+y-item.y)
  up(g)
  local ix,iy=item.x,item.y
  key(g,"z",70) ask(g) ask(g,false,30)
  check(not g.pc and g.kept==true,"kept")
  local picture=DressUp.saved(p,0)
  check(picture.species==25 and picture.trainer=="Ethan" and picture.otId==4242,"whose it is")
  T.same({picture.x,picture.y},{128,96},"with the Pokémon in the middle")
  T.same(picture.items,{{id=0,x=ix-64,y=iy+40}},"and what it wears")
  eq(Records.get(p,2),2,"which scores")
  local ok=Profile.fields.fashion.valid(p.fashion,p)
  check(ok,"the save takes it")
  -- On the wall.
  local w=game(p)
  picture.word=25
  DressUp.show(w,0)
  run(w,10)
  key(w,"z",12)
  check(not w.pc and w.sounds[1]==1501,"looked at")
end

-- ------- with a pad
do
  local p=player({[0]=1,[40]=1},{5,6})
  local g,e=open(p,1,false,false)
  check(e.hand,"a hand to move")
  key(g,"r",2)
  key(g,"z",2)
  check(e.carry and e.carry.item.id==0,"goes to a thing and takes it")
  for _=1,60 do
    if e.hand.x>=192 then break end
    key(g,"right")
  end
  key(g,"z",8)
  eq(#e.front+#e.back,2,"puts it on the stage")
  check(g.pc and not e.done,"while A means that")
  key(g,"x",2)
  check(not e.hand,"away with it")
  key(g,"down",20)
  eq(e.at[0],8,"and the keys turn pages again")
  key(g,"select",2)
  check(e.hand,"Select has it back")
end

-- ------- the field commands
do
  local p=player({[0]=1})
  local g=game(p)
  local s={p=p,game=g,cart=cart,buffers={},vars={},flush=function() end}
  function s:get(v) return self.vars[v] or v end
  function s:set(v,value) self.vars[v]=value==true and 1 or value==false and 0 or value end
  local function op(id,...)
    local args={...}
    local co=coroutine.wrap(function() Ops[id].run(s,unpack(args)) return "over" end)
    return co,co()
  end
  op(255,0,0x8001)
  eq(s.vars[0x8001],0,"no picture yet")
  op(155,0,0x8001)
  check(s.vars[0x8001]==1 and not g.pc,"nothing to look at")
  local co,first=op(154,0,0x8005,0)
  check(first=="wait" and g.pc,"the script waits")
  run(g,14) key(g,"z",70) ask(g) ask(g,false,30)
  eq(co(),"over","and goes on")
  eq(s.vars[0x8005],1,"with a picture")
  op(255,0,0x8001)
  eq(s.vars[0x8001],1,"which hangs there")
  op(255,1,0x8001)
  eq(s.vars[0x8001],0,"alone")
  op(256,25)
  eq(p.fashion.pictures["1"].word,25,"has a name")
  op(494,0,25)
  eq(s.buffers[1],Mail.word(cart,25),"which is said")
  co,first=op(155,0,0x8001)
  check(g.pc and s.vars[0x8001]==0,"is shown")
  run(g,10) key(g,"z",12)
  eq(co(),"over","")
  co=op(492,0,0x8006,0x8004)
  check(g.pc,"the word picker")
  g.pc=nil
  co()
  check(s.vars[0x8006]==0 and s.vars[0x8004]==0xFFFF,"left without a word")
end
T.finish()
