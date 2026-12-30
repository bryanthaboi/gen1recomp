-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/backdrops_test.lua
-- Every battle backdrop finds its scene, platforms and sky colour.
local T=require("tests.harness").suite("HeartGold battle backdrops")
local Art=require("src.core.game4.UiArt")
local View=require("src.core.game4.battle.View")

local row=View.scenery(1,7,nil,12)
T.same({row.screen,row.palette,row.near,row.far,row.platform,row.fill},{4,179,133,134,4,0x7b51},"sea by day")
T.eq(View.scenery(1,7,nil,18).palette,180,"sea in the evening")
T.eq(View.scenery(4,4,nil,3).platform,15,"mountain at night")
T.eq(View.scenery(5,6,nil,18).fill,0x5b5f,"snow sky in the evening")
T.same({View.scenery(11,5,nil,2).platform,View.scenery(11,5,nil,2).fill},{28,0x1ca5},"caves have one time of day")
for i=12,16 do
  row=View.scenery(i,nil,nil,22)
  T.same({row.screen,row.palette,row.near,row.far,row.platform},
    {3+i,176+3*i,153+2*(i-12),154+2*(i-12),34+3*(i-12)},"League room "..i)
  T.eq(View.scenery(i,0,nil,22).near,row.near,"League room with an unknown ground")
end
T.eq(View.scenery(9,2,nil,1).near,127,"grass in a cave keeps its platform")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  for backdrop=0,22 do
    for _,hour in ipairs({12,18,23}) do
      row=View.scenery(backdrop,nil,nil,hour)
      T.check(#Art.member(cart,"a/0/0/7",row.screen)>1000,"scene "..backdrop)
      T.check(#Art.member(cart,"a/0/0/7",row.palette)>=40+32,"scene palette "..backdrop)
      T.eq(Art.member(cart,"a/0/0/8",row.platform):sub(1,4),"RLCN","platform palette "..backdrop)
      -- Three 64x32 parts for the near platform, two 64x64 for the far one.
      T.check(#Art.member(cart,"a/0/0/8",row.near)>=3*32*32,"near platform "..backdrop)
      T.check(#Art.member(cart,"a/0/0/8",row.far)>=2*64*32,"far platform "..backdrop)
    end
    T.check(#Art.member(cart,"a/0/0/7",247+backdrop)>40,"lower screen palette "..backdrop)
  end
end
T.finish()
