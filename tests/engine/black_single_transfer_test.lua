-- Use the actual LCD mapping and read-only donor page. Sources stay in memory.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black donor controls")
local Game=require("src.core.Game5")
local Donor=require("src.core.game5.offline.Donor")
local Serializer=require("src.core.SaveSerializer")
local view=require("src.core.game4.Preferences")
local game=Game.new()
game.text={get=function(_,_,i) return "T"..i end}
game.input:init(true)
game.mode,game.menu,game.audio="menu",{},{effect=function() end}
game.player=require("src.core.game5.Profile").new()
local original=Serializer.encode(game.player)
local hg={schema=1,engine="game4",version="heartgold",name="LYRA",sprite=97,trainerId=1234,
  party={{species=155}},box={}}
for i=1,6 do hg.box[i]={species=19,pid=i,level=22,moves={33}} end
hg.box[7]={species=19,pid=1,level=22,moves={33}}
hg.box[8]={species=172,egg=true}
local data=Serializer.encode(hg)
local function file(size)
  return {
    getSize=function() return size end,
    open=function(self,mode) self.mode=mode return mode=="r" end,
    read=function(_,n) return data:sub(1,n) end,
    close=function(self) self.closed=true end,
  }
end
local function tap(x,y,upper)
  local l,t,s=view.viewport(game.dualScreen)
  if game.dualScreen and not upper then y=y+192 end
  game:mousepressed(l+2*s*(x+.25),t+2*s*(y+.25),1,false)
end
for _,dual in ipairs({false,true}) do
  game.dualScreen=dual
  game.menu.recomp=require("src.core.game5.Recomp").new(game)
  local menu=game.menu.recomp
  local root=menu:top()
  for i,row in ipairs(root.view) do if row.id=="unova" then root.index=i end end
  if dual then
    tap(200,156,true)
    T.eq(menu:top(),root,"upper LCD does not select a row")
  end
  tap(200,156)
  local unova=menu:top()
  T.eq(unova.title,"UNOVA","accessories shortcut")
  tap(100,84)
  local donor=menu:top()
  T.eq(donor.kind,"donor","third row opens donor check")
  local source=file(#data)
  T.check(game:dropDonor(source,"boxes.LUA") and source.mode=="r" and source.closed,"read-only profile")
  T.eq(donor.view[1].right,"6","six distinct members")
  T.eq(donor.view[2].right,"0","profile supplies no event")
  T.eq(donor.view[3].right,"2","duplicate and egg excluded")
  tap(60,36)
  tap(192,60)
  T.eq(menu:top(),donor,"results cannot start a transfer")
  local truncated=file(#data+1)
  game:dropDonor(truncated,"short.lua")
  T.check(truncated.closed and donor.view[1].right=="--","short read clears previous counts")
  local large=file(Donor.limit+1)
  game:dropDonor(large,"large.lua")
  T.check(not large.mode,"oversize file stays closed")
  tap(208,180)
  T.eq(menu:top(),unova,"Back leaves donor page")
  local stale=file(#data)
  T.check(not game:dropDonor(stale,"stale.lua") and not stale.mode,"closed page ignores later drops")
  tap(100,84)
  T.eq(menu:top().view[1].right,"--","reopened page starts empty")
  tap(208,180)
  tap(208,180)
  T.check(unova.session.closed and menu:top()==root,"leaving Unova ends donor session")
  T.eq(Serializer.encode(game.player),original,"no change to party, boxes or progress")
  T.eq(Serializer.encode(hg),data,"source profile unchanged")
end
T.finish()
