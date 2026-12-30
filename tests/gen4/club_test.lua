-- luajit tests/gen4/club_test.lua
-- Who may battle in the Wi-Fi Club. It needs no ROM.
local T=require("tests.harness").suite("Wi-Fi Club battles")
local ArenaData=require("src.online.ArenaData")
local Caps=require("src.online.union.Caps")
local Match=require("src.core.game4.club.Match")
local Strings=require("src.core.Strings")

local on={}
ArenaData.onlineBlockers3=function() return on end
T.check(Match.closed({mods={}})==nil,"mods that change no battle are fine")
on={"tougher_moves"}
T.eq(Match.closed({mods={}}),Strings.get(Caps.MODS_TEXT),"one that does keeps the player out")
T.check(Match.closed({})==nil,"a game without mods may battle")
ArenaData.onlineBlockers3=function() error("unknown") end
T.check(Match.closed({mods={}})~=nil,"when it can't be told nobody battles")

local none={cart={},player={party={{egg=true},{egg=true}}}}
T.check(Match.gather(none,0)==nil,"eggs don't battle")
for rule=0,5 do T.eq(Match.double(rule),rule>2,"rule "..rule) end
T.finish()
