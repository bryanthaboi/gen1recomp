-- Stub only the cartridge art and devices. Route taps through the real
-- viewport, donor screens and catching game without a worker or save.
if not pcall(require,"ffi") then print("Black donor controls need LuaJIT") return end
require("src.core.game5.native.Client").bind()
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black single-screen transfer")
local Game=require("src.core.game5.native.Game")
local Transfer=require("src.core.game5.native.Transfer")
local single=require("src.core.game5.native.Slingshot").single
local view=require("src.core.game4.Preferences")
local function noop() end
love.math={random=function(low,high) return high and low or 1 end}
require("src.core.Input"):init(true)
local game=Game.new()
game.loading,game.dualScreen=false,false
game.native={frame={donor_space=6}}
game.canvas,game.bottom={},{}
game.touchControls={keepClear=noop,draw=noop,reset=noop}
local displays={}
local art={
  audio=function() return {play=noop,pause=noop,effect=noop} end,
  single=function() displays[#displays+1]="single" end,
  render=function(_,_,i) displays[#displays+1]=i end,
}
local present=view.present
local dual
view.present=function(_,bottom) dual=bottom~=nil end
local donor=setmetatable({game=game,art=art,lab=false,phase="choose",index=1,
  rows={{},{},{},{},{},{}},picked={},selected={}},Transfer)
game.donor=donor
local function position(x,y)
  local l,t,s=view.viewport(game.dualScreen)
  return l+2*s*(x+.25),t+2*s*(y+.25)
end
local function tap(x,y,drag,id)
  local px,py=position(x,y)
  game:point(id or 1,px,py,drag)
end
tap(100,36)
tap(40,180)
T.check(donor.phase=="confirm" and not donor.yes,"Relocator defaults to No")
tap(192,156)
T.check(donor.phase=="choose" and #donor.selected==1,"No keeps the selection")

donor.lab=true
for i=2,5 do tap(100,24*i+12) end
tap(152,180)
tap(100,36)
tap(40,180)
T.check(donor.phase=="confirm" and not donor.yes and #donor.selected==6,"Lab page two")
tap(64,156)
game:draw()
T.check(not dual and #displays==1 and displays[1]=="single","Lab respects single LCD")
local p=donor.play
tap(128,152)
T.check(not p.grip,"countdown blocks early shots")
for _=1,144 do p:step() end
tap(32,180)
T.check(donor.phase=="quit" and not donor.yes,"Quit defaults to No")
tap(192,156)
T.eq(donor.phase,"play","No resumes the game")

-- A sleeping target at the first bush is at (39,66) in the meadow.
local m=p.creatures[1]
m.sleep,m.y=120,m.base-16
tap(128,152,false,"mouse")
tap(32,180,false,2)
game:lift(2)
T.check(p.grip and donor.phase=="play","a second contact cannot interrupt the shot")
local px,py=position(145,175)
game:mousereleased(px,py,1)
T.eq(p.shots,1,"fast pull with only a release coordinate fires once")
local x,y=single.ball(p.balls[1])
T.check(x==145 and y==175,"flight begins at the released ball")
for _=1,26 do p:step() end
T.check(p.caught[1]==m.row and p.score==100,"the visible target is catchable")
tap(128,164)
tap(94,191,true)
T.check(p.aim.x==246 and p.aim.y==15,"low grip still reaches the far corner")
donor:focus(false)
game:lift(1)
T.eq(p.shots,1,"losing focus cancels the gesture")

game.dualScreen=true
displays={}
game:draw()
T.check(dual and displays[1]==1 and displays[2]==2,"dual renders both LCDs")
tap(128,70)
T.check(not p.grip,"upper LCD does not pull the bow")
tap(128,192+70)
tap(145,192+110,true)
T.check(p.grip.x==145 and p.grip.y==110,"dual uses original lower coordinates")
view.present=present
T.finish()
