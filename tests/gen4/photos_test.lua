-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/photos_test.lua
-- Cameron, the studio and Jasmine take a photo with the real scripts, and the
-- album shows, moves and deletes them by key and by touch.
local T=require("tests.harness").suite("HeartGold photos")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Actors=require("src.core.game4.Actors")
local Binary=require("src.import.gen5.Binary")
local Index=require("src.core.game4.field.ops.Index")
local Maps=require("src.core.game4.Maps")
local PhotoAlbum=require("src.core.game4.PhotoAlbum")
local Profile=require("src.core.game4.Profile")
local Script=require("src.core.game4.field.Script")
local Travel=require("src.core.game4.field.Travel")
local check,eq=T.check,T.eq
local CAMERON,TAKING=0x27E,0x189

-- 2027-01-06 is a Wednesday.
local date,today=os.date,{year=2027,month=1,day=6,wday=4,hour=9,min=5,sec=0}
os.date=function(format,time)
  if time then return date(format,time) end
  if format=="*t" then local now=date(format);for k,v in pairs(today) do now[k]=v end;return now end
  if format=="%Y%m%d" then return ("%04d%02d%02d"):format(today.year,today.month,today.day) end
  return date(format)
end

local function start(map,x,z,dir,change)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir,p.name=map,x,z,dir,"Ethan"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i) s.said[#s.said+1]=b.."/"..i end})
  r.said={}
  -- Where the music goes and which sounds are heard, in order.
  r.heard,r.played={},{}
  r.game.audio.effect=function(_,id) r.heard[#r.heard+1]=id end
  r.game.audio.play=function(_,map) r.played[#r.played+1]=map end
  return r
end
local function said(r) local t=table.concat(r.said," ");r.said={};return t end

-- 1. Every place on the cartridge.
for id=0,92 do
  local r=Binary.reader(cart:member("a/2/5/4",id))
  local subject=r.u16(10)
  local ok=r.u16(2)<10 and (subject==0 or pcall(function()
    assert(Actors.new(cart):frame(subject,"down",0))
  end))
  check(ok,"place "..id)
end

-- 2. Every script that comes to a photo can run, and takes one of its own map.
do
  local photos
  Index.ops[615].read=function(r) local id=r.h();photos[#photos+1]=id;return id end
  Index.ops[617].read=function() photos[#photos+1]="album" end
  local scripts=0
  for map in pairs(Maps.all) do
    for id=1,80 do
      photos={}
      local missing=Maps[map] and Script.missing(cart,map,id)
      if missing and photos[1] then
        scripts=scripts+1
        eq(table.concat(missing,","),"","script "..id.." of map "..map)
      end
    end
  end
  check(scripts>=40,"the scripts were found, "..scripts)
  Index.ops[615].read,Index.ops[617].read=nil,nil
end

-- 3. Cameron stands on Route 45 on Wednesdays and Saturdays.
local ROUTE45,CX,CZ=47
local function cameron(r)
  for _,o in ipairs(r.w:allObjects(ROUTE45)) do if o.flag==CAMERON then return o end end
end
for wday=1,7 do
  today.wday=wday
  local r=start(ROUTE45,648,254,"down")
  local o=cameron(r)
  CX,CZ=o.x,o.z
  eq(r:shown(o.id),wday==4 or wday==7,"Cameron on day "..wday)
end
today.wday=4
local function meet(change) return start(ROUTE45,CX+1,CZ,"left",change) end
do
  local r=meet(function(p)
    p.party[2]={species=25,level=9,experience=729,hp=20,maxHp=20,nickname="Zap",shiny=true}
    p.party[3]={egg=true,species=172,level=1,experience=1,hp=10,maxHp=10}
    p.party[1].nickname="Blaze"
  end)
  local id=cameron(r).id
  r.game.follower={x=r.p.x+1,z=r.p.z,dir="left"}
  r:talk()
  eq(said(r),"30/0 30/1 30/2","what Cameron says")
  local photos=PhotoAlbum.photos(r.p)
  local photo=photos[1]
  eq(#photos,1,"one photo")
  check(photo.map==ROUTE45 and photo.x==648 and photo.z==254 and photo.icon==7,"of the waterfall")
  eq(("%d-%d-%d %d:%02d"):format(photo.year,photo.month,photo.day,photo.hour,photo.min),"2027-1-6 9:05","when")
  check(photo.nick=="Blaze" and photo.subject==0 and photo.state==0,"who and how")
  check(#photo.mons==3 and photo.mons[1].species==r.p.party[1].species and not photo.mons[1].shiny
    and photo.mons[2].species==25 and photo.mons[2].shiny==true and photo.mons[3].species==0,"the party, and an Egg")
  -- The scene walks the player up beside him.
  check(r:at(ROUTE45,648,254) and r.p.dir=="down","where the scene put the player")
  local partner=r.game.follower
  check(partner and partner.x==649 and partner.z==254 and partner.dir=="down" and partner.turned and not partner.hidden,
    "and the Pokémon beside, looking the same way")
  check(not r:flag(TAKING) and r:shown(id),"and Cameron is still there")
  check(not r.game.shade and not r.game.pc,"the field is lit again")
  local shot
  for _,sound in ipairs(r.heard) do if sound==2335 then shot=(shot or 0)+1 end end
  eq(shot,1,"one click")
  local text=PhotoAlbum.caption(r.game.dialogue,r.p,photo)
  check(text:find("Ethan",1,true) and text:find("Route 45",1,true) and text:find("Blaze",1,true)
    and text:find("01/06/2027",1,true),"the words below it: "..text)
  check(text~=PhotoAlbum.caption(r.game.dialogue,r.p,{map=47,x=1,z=1,nick="Blaze",mons={{species=155}},year=2027,month=1,day=6}),
    "alone or with friends")
  -- Egg and all, everyone is in place.
  local cast=PhotoAlbum.cast(r.p,photo)
  check(#cast==3 and cast[1].sprite==0 and cast[2].x==650 and cast[2].z==254 and cast[3].x==649 and cast[3].z==253
    and cast[3].shiny==true,"where they stand")
  check(r:continue(),"Continue keeps the photo")
  eq(#PhotoAlbum.photos(r.p),1,"after Continue")
  -- On the Bicycle.
  photo.state=1
  eq(PhotoAlbum.cast(r.p,photo)[1].sprite,21,"on the Bicycle")
  photo.state=3
  eq(PhotoAlbum.cast(r.p,photo)[1].sprite,258,"in uniform")
end
do
  -- No thanks, and an album that is full.
  local r=meet()
  r.refuse[r.p.map..":"..cameron(r).script]=true
  r:talk()
  eq(said(r),"30/0 30/5","no, thank you")
  eq(PhotoAlbum.count(r.p),0,"no photo")
  r=meet(function(p)
    p.photos={}
    for i=1,36 do p.photos[i]={map=60,x=695,z=399} end
  end)
  r:talk()
  eq(said(r),"30/0 30/3","the album is full")
  eq(PhotoAlbum.count(r.p),36,"still 36")
  check(not PhotoAlbum.take(r.game,47) and not r.game.pc,"and the camera does nothing by itself")
end
do
  -- On the Bicycle. The song of the ride ends as at every other warp.
  local r=meet(function(p) p.travel,p.song="bike",Travel.song end)
  r:talk()
  eq(PhotoAlbum.photos(r.p)[1].state,1,"taken on the Bicycle")
  check(r.p.travel=="bike" and not r.game.follower and not r.game.audio.override and r.played[#r.played]==ROUTE45,"and riding on")
end

-- 4. The studio under Goldenrod, and Jasmine in the café.
do
  local r=start(199,20,8,"right",function(p) p.vars[tostring(0x40F8)]=1 end)
  r:talk("right")
  local photo=PhotoAlbum.photos(r.p)[1]
  check(photo and photo.map==199 and photo.state==3 and photo.hide[2]==0 and photo.hide[1]==131,"the studio, in uniform")
  check(r:at(199,20,8) and r.p.sprite==0,"and out of it again")
  -- She has her lunch there at noon, for those who have her number.
  today.hour=12
  r=start(231,9,6,"up",function(p)
    p.flags["2404"],p.contacts["38"]=true,true
  end)
  local her=r.w:object(231,4)
  check(r:shown(her.id),"Jasmine is in the café")
  r:talk()
  today.hour=9
  photo=PhotoAlbum.photos(r.p)[1]
  check(photo and photo.subject==357 and #photo.mons==1,"Jasmine and one Pokémon")
  local cast=PhotoAlbum.cast(r.p,photo)
  check(cast[2].sprite==357 and cast[2].x==9 and cast[2].z==5 and cast[3].x==8 and cast[3].z==4,"side by side")
  check(not r.game.shade and r.p.map==231,"back in the café")
end

-- 5. The album in the PC.
local function book(count,dual)
  local r=start(ROUTE45,CX+1,CZ,"left",function(p)
    p.photos={}
    for i=1,count do p.photos[i]={map=60+i%2*7,x=690,z=400,icon=i%10,nick="Mon"..i,mons={{species=i}},hour=i%24,min=0,
      year=2027,month=1,day=i%28+1} end
  end)
  r.game.dualScreen=dual~=false
  r.heard,r.played={},{}
  PhotoAlbum.open(r.game)
  local a=r.game.pc
  local function step(n) for _=1,n or 1 do if r.game.pc==a then a:update(1/60+1e-9) end end end
  local function press(key,n) a:action(key);step(n or 2) end
  local function touch(x,y,n) a:pointer(x,y);step(n or 2) end
  step(12)
  return r,a,press,touch,step
end
local function order(r) local t={};for i,photo in ipairs(r.p.photos) do t[i]=photo.nick:sub(4) end;return table.concat(t," ") end

do
  local r,a,press,touch,step=book(14)
  check(a.page==0 and a.x==0 and a.y==0 and a:last()==1,"two pages")
  for _=1,3 do press("right") end
  eq(a.x,3,"along the top row")
  press("right",14)
  check(a.page==1 and a.x==3,"over the edge to the next page, in the same column")
  press("right");eq(a.page,1,"which is the last")
  press("z",12);check(not a.list,"nothing in an empty place")
  touch(16,60,14);eq(a.page,0,"the left arrow")
  touch(240,60,14);eq(a.page,1,"the right arrow")
  local flips=0
  for _,id in ipairs(r.heard) do if id==2336 then flips=flips+1 end end
  eq(flips,3,"a sound for each page")
  press("down");press("down");press("down")
  check(a.y==3,"down to EXIT")
  press("left");check(a.x==3 and a.y==3,"no way sideways from there")
  press("down");eq(a.y,0,"and round to the top")
  -- The second of the two on this page.
  touch(90,20,6)
  check(a.list and a.shown==r.p.photos[14],"the last one by touch")
  press("x",12)
end
do
  -- The left page goes down in twos before the right one begins.
  local r,a,press,touch=book(14)
  touch(40,60,4)
  check(a.list and a.shown==r.p.photos[3] and a.marked.index==2,"the third is on the second row")
  press("x",4)
  check(not a.list and not a.shown and a.cursor,"B closes the list")
  touch(150,20,4)
  check(a.shown==r.p.photos[7],"the seventh is on the right page")
  -- Move it to the other page.
  press("down");press("down");press("z",16)
  check(a.moving and not a.list,"where to")
  press("right");press("right",14)
  check(a.page==1 and a.x==0,"while moving the cursor goes over the edge")
  press("z",200)
  eq(order(r),"1 2 3 4 5 6 13 8 9 10 11 12 7 14","the two changed places")
  check(a.cursor and not a.moving and a.page==1,"on the page it went to")
  -- EXIT only ends the moving.
  press("z",4);press("down");press("down");press("z",16)
  check(a.moving,"moving again")
  press("x",14)
  check(not a.moving and r.game.pc==a and order(r)=="1 2 3 4 5 6 13 8 9 10 11 12 7 14","EXIT leaves everything")
  -- Delete, with NO chosen at first.
  press("z",4);press("down");press("z",16)
  check(a.prompt and a.prompt.no,"is it OK")
  press("z",16)
  eq(#r.p.photos,14,"no")
  press("z",4);press("down");press("z",16);press("up");press("z",16)
  eq(order(r),"1 2 3 4 5 6 13 8 9 10 11 12 14","gone, and the rest move up")
  press("z",4);press("down");press("z",16);touch(210,140,16)
  eq(#r.p.photos,12,"yes by touch")
  check(a.page==0 and a.x==3 and a.y==2 and a:last()==0,"the page is gone with its last photo")
  touch(220,170,20)
  check(not r.game.pc,"EXIT")
  check(r:continue() and #r.p.photos==12,"Continue keeps the album")
end
do
  -- Looking at them.
  local r,a,press,touch=book(3)
  press("z",4);press("z",30)
  check(a.set and a.set.photo==r.p.photos[1] and a.dark==0,"the first photo")
  eq(r.played[#r.played],67,"with the music of its place")
  press("left",20);check(a.set.photo==r.p.photos[1] and not a.tapped,"nothing before it")
  press("right",30);check(a.set.photo==r.p.photos[2],"the next")
  eq(a.set.hour,2,"at its own hour")
  touch(168,40,30);check(a.set.photo==r.p.photos[3],"and the next by touch")
  press("right",20);check(a.set.photo==r.p.photos[3],"which is the last")
  touch(88,40,30);check(a.set.photo==r.p.photos[2],"back by touch")
  touch(130,100,10);check(a.set and not a.tapped,"nothing in the middle")
  touch(220,170,40)
  check(not a.set and a.page==0 and a.x==1 and a.y==0 and a.cursor,"the album opens at the photo")
  eq(r.played[#r.played],ROUTE45,"and the music is that of here")
  press("x",20);check(not r.game.pc,"B leaves")
  -- With one screen the picture itself takes the touches.
  r,a,press,touch=book(3,false)
  press("z",4);press("z",30)
  check(a.above,"the picture is in front")
  touch(230,90,30);check(a.set.photo==r.p.photos[2],"right for the next")
  touch(20,90,30);check(a.set.photo==r.p.photos[1],"left for the one before")
  touch(128,90,40);check(not a.set and not a.above,"the middle for the album")
end
do
  -- The last one.
  local r,a,press=book(1)
  press("z",4);press("down");press("z",16);press("up");press("z",16)
  check(#r.p.photos==0 and a.page==0 and a.y==3,"no photo is left")
  press("z",20);check(not r.game.pc,"only EXIT")
end

-- 6. The PC offers the album once there is a photo. Its script is the original's.
do
  local r=start(ROUTE45,CX+1,CZ,"left",function(p) p.photos={{map=60,x=695,z=399}} end)
  local s={p=r.p,game=r.game,set=function(_,var,v) r.p.vars[tostring(var)]=v==true and 1 or v or 0 end}
  Index.ops[616].run(s,0x4001);Index.ops[618].run(s,0x4002)
  check(r:var(0x4001)==1 and r:var(0x4002)==0,"one photo, not full")
  -- Such a photo is all that some saves have.
  check(PhotoAlbum.caption(r.game.dialogue,r.p,r.p.photos[1]):find("New Bark Town",1,true),"its place is known")
  eq(#PhotoAlbum.cast(r.p,r.p.photos[1]),1,"and the player is on it")
end
T.finish()
