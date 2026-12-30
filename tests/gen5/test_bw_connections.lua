-- Real common events and script-selected menus. Saves use the in-memory
-- filesystem. A wireless-ready field can start a desk but has no peer.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black and White connection facilities")
local Version=require("src.core.GameVersion")
local Cart=require("src.import.gen5.Cart")
local Script=require("src.core.game5.script.Script")
local Game5=require("src.core.Game5")
local Story=require("src.core.game5.Story")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local Recorder=require("src.core.game5.Recorder")
local Geonet=require("src.core.game5.script.Geonet")
local Props=require("src.core.game5.field.LeagueProps")
local Menu=require("src.core.game5.menu.Services")
local Scenes=require("src.core.game5.Scenes")
local Adapter=require("src.online.union.DSTradeAdapter")

Menu.choose=function(g,_,rows)
  local pick=table.remove(g.picks,1)
  assert(pick and rows[pick],"unexpected menu "..table.concat(rows," / "))
  return pick
end

local function check(version,path)
  Version.set(version)
  local file=assert(io.open(path,"rb"))
  local cart=Cart.open(file:read("*a"),version)
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local text=require("src.core.game5.Text").new(cart)
  local battle=require("src.core.game5.Battle").new(cart)
  local function session(zone,x,y)
    local p=Profile.new(version)
    p.stage,p.name,p.starter=5,"Test",498
    p.map,p.x,p.y,p.dir="zone:"..zone,x,y,"up"
    p.flags[0x73]=true
    p.party={battle:mon(498,20),battle:mon(501,23),battle:mon(504,23)}
    local g={version=version,wirelessAvailable=false,player=p,time=0,cart=cart,field=field,battle=battle,text=text}
    g.audio=setmetatable({},{__index=function() return function() return false end end})
    function g:say(line) self.lines[#self.lines+1]=line end
    function g:ask(prompt) self:say(prompt) return self.answer~=false end
    function g:music() end
    function g:scene() end
    g.walks=require("tests.gen5._black_scenes")(g)
    Scenes.timed=function(self,_,duration) self.time=self.time+duration end
    return g,p
  end
  local function run(g,id,actor,picks)
    local zone=field:zone(g.player.map)
    g.lines,g.picks={},picks or {}
    local ok,err=Script.run(g,zone,id,actor and zone.actors[actor])
    assert(ok,err)
    assert(not g.scriptError,g.scriptError)
    T.eq(#g.picks,0,version.." choices consumed in event "..id)
    return table.concat(g.lines," "):gsub("%s+"," ")
  end

  local g,p=session(41,10,5)
  T.check(run(g,2101,nil,{2,3}):find("Please do visit again",1,true),"union reception from a common call")
  T.check(run(g,10100,4,{2,1}):find("turned OFF",1,true),"Wi-Fi Club information and offline path")
  T.check(run(g,10105,3,{3,2,1,1}):find("turned OFF",1,true),"terminal information and offline GTS")
  T.check(not p.meta,"no save before a connection is requested")
  g.answer=false
  run(g,2108,nil,{2})
  T.eq(p.geonet,nil,"declined Geonet registration")
  g.answer=true
  run(g,2108,nil,{2,220,4})
  local name,region=Geonet.names(text,p.geonet)
  T.eq(name,text:get(231,220),"registered country")
  T.eq(region,text:get(230,4),"registered region")
  T.check(run(g,2108):find(region,1,true),"return visit displays the location")
  p.geonet.region=900
  T.check(not Profile.valid(p,field,battle),"reject unavailable region")
  p.geonet.region=4

  g.wirelessAvailable=true
  T.check(run(g,10105,3,{1,1,3,1}):find("not met the conditions",1,true),"three cannot enter a Triple Battle")
  T.check(not p.meta,"rejected team never writes")
  local line=run(g,10105,3,{1,1,1,1})
  T.check(line:find("Single Battle Nintendo Wi-Fi Connection is unavailable.",1,true),
    "a successful save preserves the selected rule through common 2003")
  T.eq(p.vars[0x4041],0,"back outside the desk")
  T.eq(p.flags[0x966],nil,"cleared connection flag")
  T.same(assert(Persistence.read(g)).geonet,p.geonet,"location survives a real save")
  for _,pick in ipairs({1,2}) do
    T.check(run(g,10105,3,{2,pick,1}):find("unavailable",1,true),"no simulated global trade")
  end
  T.check(run(g,10100,4,{1}):find("unavailable",1,true),"no simulated Friend Code")
  p.inventory[465],p.inventory[578]=1,1
  for _,pick in ipairs({3,4}) do
    T.check(run(g,10105,3,{pick,1}):find("unavailable",1,true),"empty gallery cannot upload")
  end
  g.wirelessAvailable=false
  local saved={version=0}
  local old=Recorder.play
  local played
  Recorder.play=function(_,video) played=video end
  require("src.core.game5.activities.MusicalRecords").state(p).video=saved
  run(g,10105,3,{4,1})
  Recorder.play=old
  T.eq(played,saved,"offline gallery can open the saved video")

  g,p=session(41,1,6)
  local adapter=setmetatable({gen=5,game=g},{__index=Adapter})
  for _,peer in ipairs({"A","A","B","C","D","E"}) do
    adapter.peerName=peer
    assert(adapter:put({where="party",index=3},battle:mon(504,22)))
  end
  T.eq(#p.services.partners,5,"distinct trade partners only")
  run(g,10325,9)
  run(g,10325,9)
  T.eq(p.inventory[265],1,"Castelia rewards five partners only once")
  T.check(Persistence.write(g),"partner records can be saved")
  T.same(assert(Persistence.read(g)).services.partners,p.services.partners,"partner record round trip")
  p.geonet={country=220,region=4}
  require("src.core.game5.script.UnityTower").meet(p,{
    name="A",trainerId=123,gender="girl",geonet={country=36,region=1},
  })
  T.check(run(g,2108,nil,{1}):find(text:get(215,1),1,true),"Geonet shows a local trade partner's location")
  T.check(Persistence.write(g),"registered visitor can be saved")

  g,p=session(381,9,22)
  T.check(run(g,10291):find("Error reading the save file",1,true),"transfer lab without an adventure to transfer from")
  T.check(p.x==10 and p.y==8 and p.vars[0x40ae]==1,"walk to the machine")
  g.wirelessAvailable=true
  T.check(run(g,10290,0):find("Error reading the save file",1,true),"nor on a second visit")
  T.check(next(p.boxes)==nil and p.vars[0x40c5]==0,"no transfer or pending delivery")
  local prop=Props.lookup(field,381,9,10,3)
  T.check(prop and prop.id==134 and prop.clips[0] and prop.clips[1],"machine clips come from the cartridge")
  T.check(field.leagueProps[134].paused,"machine stops before returning control")

  g,p=session(279,31,21)
  g.event,g.resume=Game5.event,Game5.resume
  for _,x in ipairs({31,32}) do
    p.x,p.y=x,21
    T.check(Persistence.write(g),"save at the Entralink arch")
    p=assert(Persistence.read(g))
    g.player=p
    Game5.walk(g,"up")
    T.check(p.map=="zone:280" and p.x==x-16 and p.y==23,"enter in the same lane after Continue")
    T.check(Persistence.write(g),"save in the forest")
    field.entree=nil
    p=assert(Persistence.read(g))
    g.player=p
    assert(Script.enter(g,field:zone(p.map),false))
    p.y,p.dir=24,"down"
    T.check(Story.step(g) and not g.scriptError,"step through the exit trigger")
    T.check(p.map=="zone:279" and p.x==x and p.y==22,"same lane on the way out")
  end
  p.x,p.y=31,21
  Game5.walk(g,"up")
  for _,step in ipairs({{10484,15,9,285},{10484,15,9,281},{10485,15,24,285},
      {10486,5,16,282},{10485,15,24,287},{10487,26,16,280},{10485,15,24,279}}) do
    p.x,p.y,p.dir=step[2],step[3],({"up","down","left","right"})[step[1]-10483]
    T.eq(field:triggerAt(p,p.x,p.y).script,step[1],"cartridge clearing trigger")
    T.check(Story.step(g) and not g.scriptError,"walk through a forest arch")
    T.eq(p.map,"zone:"..step[4],"clearing reached from its neighbour")
    T.check(field:walkable(p,p.x,p.y),"clear landing")
  end
  T.check(p.x==31 and p.y==22,"south exit preserves the lane")
  T.check(p.flags[0x2d7],"no pending Dream World parcel")
end

local checked=false
for _,version in ipairs({"black","white"}) do
  local key=version:upper().."_ROM"
  local path=os.getenv(key)
  if path and path~="" then
    check(version,path)
    checked=true
    collectgarbage("collect")
  else print("Connection facilities skipped (set "..key..")") end
end
if checked then T.finish() end
