-- Fresh entralink-check18c and entralink-check18c-b copies. The western
-- hexagon lets the visitor challenge the host to a two-Pokémon Flat Battle.
local mission=require("tests.black.entralink_mission")
local link=require("tests.black.cgear")
local Single=require("src.core.game5.native.Single")
mission.open()
mission.begin(64,56)
mission.nimbasa()
mission.expect("Flat Battle at Lv. 30")
for _=1,60 do
  if has(c.BLACK_BATTLE) and bit.band(peer.frame.flags,c.BLACK_BATTLE)~=0 then break end
  link.press(1)
end
assert(has(c.BLACK_BATTLE),"challenge was not accepted")

local function hit(x,y)
  T(0,c.BLACK_VIDEO)
  local lcd,u,v,action=Single.map(Single.get(host).layout,x,y)
  assert(lcd==2 and not action,"unreachable battle command")
  tap(u,v)
end
local played,sent=0,0
for _=1,28 do
  for _=1,300 do
    if not has(c.BLACK_BATTLE) or f.battle_screen==198 or peer.frame.battle_screen==198
        or (f.battle_screen==1 and peer.frame.battle_screen==1) then break end
    F(15)
  end
  F(30)
  if not has(c.BLACK_BATTLE) then break end
  if f.battle_screen==198 or peer.frame.battle_screen==198 then
    link.both(function()
      if f.battle_screen==198 then
        F(90)
        hit(185,27)
        F(55)
        hit(124,92)
        F(142)
        sent=sent+1
      end
    end)
  else
    local leads={}
    link.both(function(i)
      assert(f.battle_screen==1 and f.battle_busy==0,"waiting for partner")
      T(0,c.BLACK_DETAILS)
      leads[i]=tonumber(core:inspect():match("side 2 (%d+) 30 "))
      assert(leads[i]==499 or leads[i]==506,"expected Pignite or Lillipup at Lv. 30")
      hit(128,144)
    end)
    F(50)
    link.both(function(i)
      assert(f.battle_screen==2)
      -- Visitor uses Arm Thrust or Tackle. Host uses Flame Charge,
      -- then Heat Crash, and Leer with Lillipup.
      if i==1 then hit(194,144)
      else hit(60,played>0 and leads[i]==499 and 176 or 144) end
    end)
    played=played+1
    F(82)
  end
end
assert(played>=2 and sent>0 and not has(c.BLACK_BATTLE))
F(135)
mission.expect("good battle")
for _=1,36 do
  if f.bgm==1324 then break end
  link.press(1)
end
F(168)
mission.finish(7)
link.both(function()
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():match("party 0 499 33 110 110 "))
end)
print("Entralink Flat Battle, mapped commands, seven orbs and party restoration passed",played)
