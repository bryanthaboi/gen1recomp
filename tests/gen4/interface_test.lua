local T = require("tests.harness").suite("HeartGold single-screen UI")
local Cells = require("src.import.gen5.Cells")
local Font = require("src.core.game4.Font")
local Profile = require("src.core.game4.Profile")
local Game = require("src.core.Game4")
local FieldMenu = require("src.core.game4.FieldMenu")

local function word(n) return string.char(n%256,math.floor(n/256)) end
local function long(n) return word(n)..word(0) end
local function padding(n) return string.rep("\0",n) end
local function bank(extra)
  local function cell(o) return word(1)..word(0)..long(o)..padding(extra) end
  local body = word(2)..word(extra==8 and 1 or 0)..long(24)..padding(16)..cell(0)..cell(6)
    ..word(1)..word(2)..word(3)..word(4)..word(5)..word(6)
  return "RECN"..padding(12).."KBEC"..long(#body+8)..body
end
for _,extra in ipairs({0,8}) do
  local data = bank(extra)
  local cells = Cells.parse(data).cells
  T.eq(cells[1].oams[1].tile_index,3,"cell 0 tile index")
  T.eq(cells[2].oams[1].x,5,"cell 1 origin")
  T.eq(cells[2].oams[1].tile_index,6,"cell 1 tile index")
  T.check(not pcall(Cells.parse,data:sub(1,-2)),"reject truncated cell data")
end

local game = Game.new()
local world = {canStand=function(_,map,x,z) return map==64 and x==6 and z==6 end}
local p = Profile.new(0,"Ethan")
T.check(Profile.valid(world,p),"starting profile")
p.settings = {999,0,1,1,1,20}
Profile.prepare(p)
T.same(p.settings,{1,0,1,1,1,0},"invalid settings reset separately")
for _,bad in ipairs({{"dir","sideways"},{"sprite",600},{"map",99},{"starter",155},{"x",0}}) do
  local old = p[bad[1]]
  p[bad[1]]=bad[2]
  T.check(not Profile.valid(world,p),"bad save "..bad[1])
  p[bad[1]]=old
end

game.player,game.effect,game.audio = p,function() end,{}
love=require("tests.love_stub")
game.options=require("src.core.SaveData").defaultOptions()
game.writeOptions=function() return true end
game.dialogue={message=function(_,_,i) return "T"..i end}
local menu = setmetatable({time=0,cursor=7,icons={[5]=true,[6]=true,[7]=true}}, FieldMenu)
game.menu = menu
game:action("z")
local page = menu.recomp
local function enter(id)
  for i,row in ipairs(page:top().view) do if row.id==id then page:top().index=i end end
  game:action("z")
end
enter("group.graphics")
game:action("down")
game:action("down")
T.eq(page:top().view[3].id,"frameType","the frame type is with the graphics")
game:action("left")
T.eq(p.settings[6],19,"twenty frame types wrap")
game:action("right")
T.eq(p.settings[6],0,"both ways")
game:action("left")
game:action("x")
enter("group.audio")
game:action("right")
T.check(p.settings[4]==0 and game.audio.mono==false,"sound applies at once")
game:action("x")
game:action("x")
game:action("right")
T.check(menu.recomp==page and p.settings[6]==19,"no key works while it goes dark")
for _=1,11 do menu:update(1/60) end
T.check(menu.recomp,"it goes dark in six steps, 30 a second")
for _=1,2 do menu:update(1/60) end
T.check(not menu.recomp,"and then the menu is back")
menu.cursor=5
game:action("down")
T.eq(menu.cursor,6,"navigate to save")

local depth, scale, scales = 0,1,{}
love = {graphics={
  push=function() depth=depth+1; scales[depth]=scale end,
  pop=function() scale=scales[depth]; depth=depth-1 end,
  scale=function(k) scale=scale*k end,
}}
game.hud = {draw=function() T.eq(scale,2,"field menu at DS pixel scale") end}
game:field()
T.eq(scale,1,"menu transform does not leak to viewport")
T.eq(depth,0,"balanced draw stack")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local font = Font.new(cart,0)
  T.eq(font:width("HeartGold"),52,"menu advance")
  T.eq(font:width("POKéMON"),42,"accent width")
  T.same(font:wrap("HeartGold POKéMON",52),{"HeartGold","POKéMON"},"wrap by cartridge metrics")
  game.hud.font = font
  local done = false
  game:say("One\nTwo\nThree",function(answer) done=answer end,true)
  T.eq(game.dialog,"One\nTwo","two visible lines")
  game:action("z")
  T.check(not game:isPrinting(),"speed up text")
  game:action("z")
  T.eq(game.dialog,"Three","advance a page")
  game:action("z")
  game:action("z")
  T.check(done and not game.dialog,"accept prompt after final page")
end
T.finish()
