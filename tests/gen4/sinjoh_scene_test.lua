-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/sinjoh_scene_test.lua
-- Arceus in the Ruins of Alph, the way to the Sinjoh Ruins, the choice on the
-- Mystri Stage with its film, and the second visit with the other Arceus.
local T=require("tests.harness").suite("HeartGold Sinjoh Ruins")
local check,eq,same=T.check,T.eq,T.same
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Event=require("tests.gen4.support.event_run")
Event.open("sinjoh")
local EventMons=require("src.core.game4.EventMons")
local ArceusFilm=require("src.core.game4.field.Legend.ArceusFilm")
local Mystri=require("src.core.game4.field.Legend.Mystri")
local Props=require("src.core.game4.Props")

-- Every script of these maps can run, and those of the deliveryman.
if Event.hooked() then
  local Script,Scripts=require("src.core.game4.field.Script"),require("tests.gen4.support.scripts")
  local world=require("src.core.game4.World").new(cart)
  local n=0
  local function runs(map,id,what)
    n=n+1
    local missing=Script.missing(cart,map,id)
    check(missing and not missing[1],("map %d %s, script %d misses %s"):format(map,what,id,
      tostring(missing and table.concat(missing," "))))
  end
  for _,map in ipairs({298,521,522,523}) do
    for _,s in ipairs(Scripts.of(world,cart,map)) do if s.id>0 and s.id<65535 then runs(map,s.id,s.what) end end
  end
  for id=10200,10203 do runs(68,id,"deliveryman") end
  check(n>15,"scripts read: "..n)
end

-- What is on the cartridge: the clips and how long they are.
do
  local function lengths(clips)
    local list={}
    for i,clip in ipairs(clips) do list[i]=Props.load(cart,clip,"a/1/7/4").frames end
    return list
  end
  for i=0,2 do same(lengths(Mystri.eggs[i][2]),{250,90},"egg "..i) end
  for i,want in ipairs({{300,300},{300,300},{180,180}}) do same(lengths(Mystri.unown[i][2]),want,"circle "..i) end
  for _,p in ipairs(Mystri.pictures) do same(lengths({p[2],p[2]+1}),{61,61},"picture "..p[1]) end
end

-- The stage by the tick.
do
  local game={player={map=522,x=16,z=20,vars={[tostring(0x40FB)]=7},party={}},world={height=function() return 16 end}}
  Mystri.enter(game)
  local stage=game.world.legend
  eq(#stage:models(),3,"three pictures")
  stage:update(10/30)
  eq(stage:choose(2),20,"a loop ends first")
  stage:update(19/30)
  same({stage:models()[1].tick,stage:models()[2].tick},{29,29},"until then nothing changes")
  stage:update(1/30)
  same({stage:models()[1].tick,stage:models()[2].tick,stage:models()[3].tick},{0,30,0},"then Palkia's glows")
  stage:update(30/30)
  eq(stage:models()[2].tick,30,"over and over")
  stage:choose(0)
  stage:update(30/30)
  eq(stage:models()[2].tick,0,"or no more")
  stage:whirl()
  stage:update(2/30)
  same({#stage:models(),stage:light()},{3,1},"white after two steps")
  stage:update(1/30)
  eq(#stage:models(),5,"two circles of Unown")
  stage:update(3/30)
  same({#stage:models(),stage:models()[6].tick,stage:light()},{6,0,0},"and the third stands still")
  stage:update(101/30)
  same({stage:models()[4].tick,stage:models()[6].tick},{101,1},"until 100 pictures later")
  stage:update((Mystri.circle-107)/30)
  same({#stage:models(),stage:light()},{3,1},"white again and gone")
  game.player.map=521
  game.world.legend=nil
  Mystri.enter(game)
  eq(game.world.legend,nil,"only on its own map")
end

-- Which Arceus it is.
local function movie() return Event.mon(cart,493,100,{fateful=true,otId=5082,ot="TOP"}) end
local function hall() return Event.mon(cart,493,80,{otId=5082,ot="TOP",metLocation=EventMons.origin,metGame=12}) end
do
  local p={trainerId=1,party={movie(),hall(),Event.mon(cart,493,80)}}
  same({EventMons.trigger(p,2,0),EventMons.trigger(p,1,0)},{true,false},"the gift")
  same({EventMons.trigger(p,2,1),EventMons.trigger(p,1,1)},{false,true},"the one from the Hall of Origin")
  same({EventMons.trigger(p,2,2),EventMons.trigger(p,1,2),EventMons.trigger(p,2,5)},{false,false,false},"any other")
  p.party[1].egg=true
  eq(EventMons.trigger(p,2,0),false,"an Egg")
  p.party[1].egg=nil
  p.party[2].otId=1
  eq(EventMons.trigger(p,1,1),false,"nobody catches it alone")
end

-- The film's commands from beginning to end, and its length.
do
  local played,resumed={},0
  local game={cart=cart,player={party={movie()}},world={},audio={play=function(_,id) played[#played+1]=id end,
    stopMusic=function() end},events={resume=function() resumed=resumed+1 end}}
  ArceusFilm.start(game)
  local film,most,shown=game.pc,0,0
  while game.pc and film.n<9000 do
    film:update(1/30)
    film:action("z")
    most=math.max(most,#film:layers())
    if film.arceus then shown=shown+1 end
    for _,id in pairs(film.pictures) do assert(id>=0 and id<68,"picture "..id) end
    if film.mix then assert(film.mix[1]>=0 and film.mix[1]<=16,"strength "..film.mix[1]) end
  end
  eq(resumed,1,"the field comes back once")
  check(film.n>600 and film.n<6000,"the film takes "..film.n.." ticks")
  check(most>=2 and shown>0,"layers and Arceus")
  eq(played[1],1176,"its song")
  check(game.shade.out and game.shade.time>=game.shade.length,"in the dark")
  print("The film takes "..film.n.." ticks")
end

if not Event.hooked() then
  print("The scripts wait for the shared files (branch requests)")
  T.finish()
  return
end

local ALPH,SINJOH,STAGE,CABIN=113,521,522,523
local MYSTRI,TILES,MADE,KIND,REPORT=0x40FB,0x4104,0x4103,0x4102,0x403E
-- People of these scenes whom a new game hides.
local hidden={0x2DC,0x2E6,0x2E7}

local tile={[483]={12,15},[484]={20,15},[487]={16,8}}
local made={[483]=1,[484]=2,[487]=3}
local items={[483]=135,[484]=136,[487]=112}

-- From the door of the Research Center to the first choice.
local function arrive(mon,level,hall)
  local r=Event.start(cart,{mon},ALPH,441,287,"up",{vars={[REPORT]=level},flags={[0x189]=true}})
  for _,id in ipairs(hidden) do r.p.flags[tostring(id)]=true end
  r:load(r.p)
  eq(r:var(MYSTRI),1,"the ruins wait for an Arceus")
  r:press("up")
  same({r.p.map,r:var(MYSTRI)},{STAGE,4},"through hall "..hall.." to the stage")
  local said=r:said()
  local bank=hall==315 and "76/6 76/7 76/8" or hall==490 and "84/1 84/2 84/3" or "86/1 86/2 86/3"
  check(said:match("^72/1 72/2 72/3 72/4 72/5 72/6 "..bank.."$"),"what the hiker says: "..said)
  check(r:continue(),"saved on the way")
  return r
end

local function cabin(r)
  -- The man leads to the cabin, and Cynthia from there to the stage.
  r:walk(STAGE,16,30)
  r:press("down")
  same({r.p.map,r:var(MYSTRI)},{SINJOH,5},"out in the snow")
  eq(r:said(),"145/0 145/1","the hiker wonders where they are")
  r:walk(SINJOH,13,27,"down")
  same({r:said(),r:var(MYSTRI),r:flag(0x2DB)},{"145/2",6,true},"and goes in first")
  r:walk(SINJOH,20,26)
  r:press("up")
  eq(r.p.map,CABIN,"the cabin")
  r:walk(CABIN,8,7,"up")
  same({r:said(),r:var(MYSTRI),r:flag(0x9E),r:flag(0x2DD),r:shown(0)},
    {"147/0 147/1 147/3 147/4",7,true,true,false},"Cynthia sees Arceus")
  r:walk(CABIN,4,7)
  r:press("down")
  r:walk(SINJOH,13,8)
  r:press("up")
  eq(r.p.map,STAGE,"back to the stage")
  eq(#r.w.legend:models(),3,"where the pictures are now")
  check(r:continue() and #r.w.legend:models()==3,"after Continue too")
end

local script={[483]=5,[484]=4,[487]=6}
-- Steps on the picture, from the side a player comes from.
local function choose(r,species,no)
  local at=tile[species]
  r:walk(STAGE,at[1],at[2]+1,nil,true)
  r.refuse[STAGE..":"..script[species]]=no
  r:press("up")
end

-- The first visit, with each of the two that open the way.
for _,case in ipairs({{483,movie,1,5,315},{484,movie,1,6,490},{487,hall,2,7,492}}) do
  local species,which,kind,level,back=case[1],case[2],case[3],case[4],case[5]
  local name="#"..species.." "
  local r=arrive(which(),level,back)
  cabin(r)
  -- Without a party of one Cynthia asks for it.
  r.p.party[2]=Event.mon(cart,16,5)
  r:walk(STAGE,16,20,"up")
  eq(r:said(),"146/0 146/2",name.."only Arceus alone")
  r.p.party[2]=nil
  r:go(STAGE,16,20,"up")
  same({r:said(),r:var(MYSTRI),r:var(TILES)},
    {"146/0 146/6 146/4 146/5 146/7 146/8 146/9 146/10 146/11",8,1},name.."Cynthia tells")
  local question="146/"..(species==483 and 13 or species==484 and 14 or 15)
  choose(r,species,true)
  same({r:said(),r:var(MYSTRI),#r.p.party},{question,8,1},name.."no")
  r.w.legend:update(1)
  eq(r.w.legend.choice,0,name.."the light goes out")
  local films,start=0,ArceusFilm.start
  function ArceusFilm.start(game)
    films=films+1
    eq(r.w.legend.choice,0,name.."nothing chosen")
    return start(game)
  end
  r:walk(STAGE,tile[species][1],tile[species][2]+1,nil,true)
  choose(r,species)
  ArceusFilm.start=start
  eq(films,1,name.."the film")
  same({r.p.map,r:var(MYSTRI),r:var(TILES),r:var(MADE),r:var(KIND)},{back,10,0,made[species],kind},name.."back in hall")
  local said=r:said()
  eq(said,"146/"..question:match("%d+$").." 146/25 146/26 146/32 146/16 146/17 146/18 146/19 "
    ..(back==315 and "76/9 76/10" or back==490 and "84/4 84/5" or "86/4 86/5"),name.."the messages")
  local mon=r.p.party[2]
  same({mon.species,mon.level,mon.item,mon.ball,mon.form or 0},
    {species,1,items[species],4,species==487 and 1 or 0},name.."the new one")
  check(r:continue(),name.."saved")
  -- The second needs the other of the two.
  r.p.party[2]=nil
  r:go(back,9,20)
  r:load(r.p)
  eq(r:var(MYSTRI),10,name.."the same Arceus again")
  r.p.party[1]=(which==movie and hall or movie)()
  require("src.core.game4.battle.Roster").prepare(cart,r.p)
  r:load(r.p)
  same({r.p.map,r:var(MYSTRI),r:var(TILES)},{STAGE,13,1},name.."the other one opens the way at once")
  r:said()
  choose(r,species)
  same({r:said(),r:var(MYSTRI)},{"146/30",13},name.."not twice the same")
  local other=species==484 and 487 or 484
  choose(r,other)
  same({r.p.map,r:var(MYSTRI),r:var(MADE),r.p.party[2].species},{back,14,made[other],other},name.."a second one")
  eq(r:said(),"146/"..(other==484 and 28 or 29).." 146/25 146/26 146/32",name.."without Cynthia")
  check(r:continue(),name.."and saved")
  r:load(r.p)
  eq(r.p.map,back,name.."that was all")
end

-- The old man brings the player home, and the ruins open again.
do
  local r=arrive(movie(),5,315)
  r:walk(STAGE,16,30)
  r:press("down")
  check(not r:reaches(SINJOH,20,26),"the hiker is in the way until he goes in")
  r:walk(SINJOH,13,27,"down")
  r:walk(SINJOH,20,26)
  r:press("up")
  r:walk(CABIN,2,4,"up")
  same({r.p.map,r.p.x,r.p.z,r:var(MYSTRI),r:flag(0x2DD),r:flag(0x2DC)},{60,695,397,1,false,true},"home to New Bark")
  r:go(CABIN,3,4,"up")
  check(r:said():match("147/13"),"his Abra")
end

T.finish()
