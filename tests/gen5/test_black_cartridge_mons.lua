-- Black's Pokémon to the cartridge's 220 bytes and back.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] set BLACK_ROM") os.exit(0) end
love=setmetatable({},{__index=require("tests.love_stub")})
require("src.core.GameVersion").set("black")
local T=require("tests.modkit")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Profile=require("src.core.game5.Profile")
local Identity=require("src.core.game5.Identity")
local Mon=require("src.save_convert.ds.Mon")
local BlackMon=require("src.save_convert.ds.BlackMon")
local battle=require("src.core.game5.Battle").new(cart)
local data=battle.data
local game={cart=cart,battle=battle}
local p=Profile.new()
p.name="Hilbert"
local function trip(mon,label)
  local raw=BlackMon.toRaw(data,p,mon,true)
  local bytes=Mon.encode(raw,true)
  T.eq(#bytes,220,label.." size")
  local back,why,what=BlackMon.fromRaw(data,p,Mon.decode(bytes,5)) if not back then error(label..": "..tostring(why).." "..tostring(what)) end
  T.check(data:valid(back),label.." is valid again")
  local again=Mon.encode(BlackMon.toRaw(data,p,back,true),true)
  T.check(again==bytes,label.." gives the same bytes again")
  T.eq(back.pid,mon.pid,label.." personality")
  T.eq(back.id,mon.id,label.." species")
  T.eq(back.level,mon.level,label.." level")
  T.eq(back.item,mon.item,label.." item")
  T.eq(#back.moves,#mon.moves,label.." moves")
  return back
end
local own=Identity.gift(battle,p,495,5)
Identity.met(game,p,own)
own.nickname,own.item,own.evs="Leafy",1,{4,252,0,0,252,0}
own.moves[1].ppUps=2
own.pokerus=0x54
own.ribbons={["0"]=true,["31"]=true,["32"]=true,["78"]=true}
local back=trip(own,"own")
T.eq(back.nickname,"Leafy","nickname")
T.eq(back.moves[1].ppUps,2,"PP Ups")
for number=0,79 do
  T.eq(back.ribbons[tostring(number)],own.ribbons[tostring(number)],"ribbon "..number)
end
T.eq(back.otId,nil,"still the player's")
T.eq(back.pokerus,0x54,"Pokérus strain and days")
for i=1,6 do T.eq(back.evs[i],own.evs[i],"EV "..i) end
local other=Identity.gift(battle,p,550,20,1)
other.otId,other.otSecret,other.otName,other.otGender=27646,12,"Kyle",1
back=trip(other,"traded")
T.eq(back.otId,27646,"other Trainer") T.eq(back.otSecret,12,"other hidden number")
T.eq(back.otName,"Kyle","other name") T.eq(back.otGender,1,"other gender") T.eq(back.form,1,"form")
T.finish()
