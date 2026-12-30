-- HEARTGOLD_ROM or SOULSILVER_ROM points to the player's cartridge.
-- The GTS of the Global Terminal: its counter on both sides of a connection,
-- and every way a Pokémon can go there and come back.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." GTS")
love=require("tests.gen4.support.screens").love()
local cart=Johto.open()
if not cart then T.finish();return end
local check,eq=T.check,T.eq
local own=cart.version=="soulsilver" and 8 or 7
local other=own==8 and 7 or 8
local App=require("src.core.game4.gts.App")
local Cargo=require("src.online.global.Cargo")
local GameVersion=require("src.core.GameVersion")
local Identity=require("src.core.game4.Identity")
local Link=require("src.core.game4.global.Link")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local SaveCheck=require("src.core.game4.SaveCheck")
local WifiClub=require("src.core.game4.field.WifiClub")

local function mon(species,more)
  local out={species=species,level=30,moves={33,45},ivs={9,8,7,6,5,4},pid=species*7919}
  for k,v in pairs(more or {}) do out[k]=v end
  return out
end
local onix=mon(95,{level=27,item=233,ot="KAZ",otId=4,otGender=0,nickname="ROCKY",metGame=other})
local server=require("tests.gen4.support.gts").new({{id="one",record=onix,
  mon={species=95,level=27,gender=1,form=0,nickname="ROCKY",ot="KAZ",item=233,shiny=false,pid=5},
  wanted={species=25,gender=0,min=10,max=100},trainer={name="KAZ",gender=0,version=other==7 and "heartgold" or "soulsilver"}}})
Link.transport=server.transport

local r=Run.new(cart,(function()
  local p=Profile.new(0,"Ethan",cart.version)
  p.starter,p.spawn,p.seen,p.caught=155,7,{},{}
  p.party={mon(155,{isStarter=true,nickname="EMBER"}),mon(64),mon(175,{egg=true,eggCycles=5}),mon(25,{item=17})}
  p.box={mon(11,{pcSlot=2}),mon(22,{pcSlot=40})}
  for i=1,251 do p.seen[tostring(i)]=true end
  Roster.prepare(cart,p)
  for _,one in ipairs(p.box) do require("src.core.game4.boxes.Storage").rest({cart=cart,p=p},one) end
  p.map,p.x,p.z,p.dir=207,8,5,"up"
  return p
end)())
local p,game=r.p,r.game
for _,list in ipairs({p.party,p.box}) do for _,one in ipairs(list) do Identity.prepare(cart,one) end end
local writes,broken=0,false
game.write=function()
  if broken then return false end
  writes=writes+1
  local ok,why=SaveCheck.check(cart,game.player,game.world)
  check(ok,"what is written can be read again: "..tostring(why))
  return true
end

-- 1. What may go, and that it arrives as it left.
do
  local cargo=Cargo.new(4,game)
  eq(cargo:pack(p.party[2]).metGame,own,"a deposit carries the original edition")
  eq(p.party[2].metGame,nil,"the local party is unchanged")
  eq(cargo:pack(onix).metGame,other,"a second trade keeps the first trainer's edition")
  local function no(index,why) eq(cargo:refusal({where="party",index=index}),why,"refused: "..tostring(why)) end
  no(3,"egg");no(9,"missing");no(2,nil)
  p.party[2].form,p.party[2].species=1,172;no(2,"pichu")
  p.party[2].species=487;no(2,"form")
  p.party[2].form,p.party[2].species=nil,64
  p.party[2].item=112;no(2,"item")
  p.party[2].item=nil
  for _,one in ipairs({p.party[1],p.party[2],p.party[4],p.box[1]}) do
    local again=cargo:open(cargo:pack(one))
    eq(again and again.species,one.species,"it opens again")
    eq(again and again.pid,one.pid,"as the same one")
    eq(again and again.ot,one.ot or p.name,"with its Trainer")
  end
  local Mail=require("src.core.game4.Mail")
  Mail.give(p.party[2],Mail.kenya(cart))
  no(2,nil)
  local again=cargo:open(cargo:pack(p.party[2]))
  check(again and Mail.same(again.mail,Mail.kenya(cart)),"a letter goes along")
  while #p.party<6 do p.party[#p.party+1]=mon(20) end
  local room,why=cargo:space(137)
  check(room==false and why=="mail" and cargo:space(1),"and needs a place in the party")
  while #p.party>4 do table.remove(p.party) end
  check(cargo:space(137),"when there is one it may come")
  Mail.strip(p.party[2])
  local bad=cargo:pack(p.party[1])
  bad.species=9999
  check(not cargo:open(bad),"no such species is taken in")
end

-- 2. The screens, by their keys.
local app
local asked
local function open()
  app=App.open(game,function(value) app.result=value end)
  local poll=app.poll
  asked=-9
  app.poll=function(self) asked=self.tick;return poll(self) end
end
local function settle()
  for i=1,40000 do
    if app.closed then return end
    app:update(1/60)
    if i<5 then asked=-9 end
    if not app.detail and app.tick-asked<=1 then return end
  end
  error("the GTS never gets on: "..tostring(app.words and app.words.text))
end
local function press(...) for _,key in ipairs({...}) do app:keypressed(key);settle() end end
local function says(id,values) return app.words and app.words.text==app:text(id,values) end
game.audio=game.audio or {}
game.audio.fanfarePlaying=function() return false end

-- From the menu: one of the party for an Abra of any level.
local function deposit(species)
  for i,one in ipairs(p.party) do if one.species==species then app.picked={box=0,at=i} end end
  press("z","z","down","z","z","z","z","z","z","z")
end
do
  local saved=GameVersion.get()
  GameVersion.set(other==7 and "heartgold" or "soulsilver")
  open();settle()
  check(says(4),"it asks what to do")
  press("z")
  press("right","right","z")
  check(says(27),"an Egg can't be offered")
  press("z","x")
  deposit(64)
  GameVersion.set(saved)
  eq(server.joined,game.version,"the GTS joins with the game in play even if another edition is selected")
  eq(#p.party,3,"Kadabra left the party")
  eq(require("src.core.game4.Records").get(p,45),1,"which is counted")
  eq(require("src.core.game4.Records").get(p,25),0,"but is no trade yet")
  eq(p.globalTerminal.gts.mon.species,64,"and is at the GTS")
  local wanted=p.globalTerminal.gts.wanted
  check(wanted.species==63 and wanted.min==1 and wanted.max==100,"for an Abra of any level")
  press("z")
  check(says(5,{"KADABRA"}),"its summary asks what to do with it")
  press("down","z")
  eq(#p.party,3,"it stays")
  press("z","z","z")
  eq(#p.party,4,"it comes back")
  check(not p.globalTerminal.gts,"and is no longer there")
  press("z")
  -- One from Box 2, by the page before the party's.
  app.picked=nil
  press("z","r","r")
  eq(app.scene.box,2,"the second Box")
  app.scene.at=10
  press("z","down","z","z","z","z","z","z","z")
  eq(#p.box,1,"one left the Box")
  press("x","z")
  check(app.closed and app.result==1 and not game.pc,"it is left through the last row")
end

-- 3. Traded while the player was away. Onix evolves with its Metal Coat.
do
  local op=p.globalTerminal.gts.op
  server.held[op]={op=op,status="traded",with={name="KAZ"},record=onix}
  open();settle()
  eq(p.party[5].species,208,"Steelix came")
  eq(p.party[5].metGame,other,"Steelix keeps its original edition after evolving")
  eq(p.party[5].item,nil,"without its Metal Coat")
  check(not p.globalTerminal.gts,"nothing is there anymore")
  press("z","x","z")
  check(app.closed,"left again")
end

-- 4. A trade that isn't answered keeps the Pokémon safe until it is.
do
  open();settle()
  deposit(64)
  eq(#p.party,4,"it went")
  server.away=true
  press("z","z","z")
  check(p.globalTerminal.gts,"it is still known to be there")
  eq(#p.party,4,"and not in the party too")
  server.away=false
  press("z","x","z")
  check(app.closed,"the player leaves")
  open();settle()
  eq(#p.party,4,"the next visit finds it still there")
  press("z","z","z","z")
  eq(#p.party,5,"and brings it back")
  press("x","z")
  broken=true
  open();settle()
  deposit(64)
  eq(#p.party,5,"nobody goes without a save")
  broken=false
  if app.words and app.words.waits then press("z") end
  press("x","z")
  check(app.closed,"left")
end

-- 5. The counter in Goldenrod.
do
  local keys,plan,seen={},{},{}
  r.choose=function() return table.remove(plan,1) end
  function r.menu(self,menu)
    seen[getmetatable(menu)]=true
    if not menu.shading and (menu.question and not menu.question.chosen or menu.window and not menu.question and not menu.pause) then
      menu:keypressed(table.remove(keys,1) or "x")
    end
    if self.game.menu==menu then menu:update(1/30) end
  end
  function r.pc(_,screen)
    seen[getmetatable(screen)]=true
    return screen.question and "z" or "x"
  end
  game.save=game.write
  local function visit(pressed)
    keys,plan,seen,r.messages=pressed,{1},{},{}
    r:go(207,7,5,"up")
    p=r.p
  end
  visit({"z"})
  check(seen[WifiClub] and seen[App],"yes opens the GTS")
  check(not r.messages["600/6"],"which needs no goodbye")
  visit({"x"})
  check(seen[WifiClub] and not seen[App],"no doesn't")
  server.away=true
  visit({"z","z","x"})
  check(seen[WifiClub] and not seen[App],"nor does a server that is away")
  check(r.messages["600/6"],"and the lady says goodbye")
end

Link.transport=nil
T.finish()
