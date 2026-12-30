-- Prepared map checks. Execute only the layout commands in the supplied
-- scripts, leaving the scenes, roster and campaign state untouched.
local source=os.getenv("BLACK_ROM")
if not source then return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black castle layout")
local Binary=require("src.import.gen5.Binary")
local Field=require("src.core.game5.Field")
local Script=require("src.core.game5.script.Script")
local Commands=require("src.core.game5.script.Commands")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=Field.new(cart)
local p={map="zone:278",stage=5,flags={},vars={}}

local function apply(zoneId,pc,option)
  local zone=field:zone(field:mapName(zoneId))
  local r=Binary.reader(cart:member("a/0/5/7",zone.script))
  T.same({r.u16(pc),r.u16(pc+2),r.u16(pc+4),r.u16(pc+6)},
    {0xda,option,1,1},"layout operands in "..zone.script)
  local s=setmetatable({g={field=field,cart=cart,player=p},zone=zone,member=zone.script,
    temp={},r=r,pc=pc},Script)
  Commands[s:word()](s)
  T.eq(s.pc,pc+8,"one command consumed")
end

local function checkLayout(f,player,changed)
  local north,owner=f:cell(player,0,0)
  local south=f:cell(player,0,1)
  T.same({north,south,owner},{changed and 608 or 584,changed and 609 or 585,278},"paired blocks")
  T.eq(f:cell(player,1,0),nil,"outside matrix")
  T.eq(f:tile(player,15,11),changed and "floor" or "wall","opened tile")
  T.eq(f:tile(player,14,8),changed and "wall" or "floor","closed tile")
  T.eq(f:tile(player,16,12),"actor","occupied center remains blocked")
  local landing=assert(f:warp(player,278,0))
  T.same({landing.x,landing.y,landing.dir},{16,59,"up"},"south door")
  T.eq(f:tile(player,landing.x,landing.y),"floor","safe arrival")
end

checkLayout(field,p,false)
apply(278,0x4ae,3)
T.eq(p.vars[0x4034],0x1209,"castle selector")
checkLayout(field,p,true)
checkLayout(Field.new(cart),p,true)
-- A cached changed map must not leak into another profile. Only an
-- exact match selects the alternate layout.
for _,value in ipairs({0,0x1208,0x120a}) do
  local other={map=p.map,vars={[0x4034]=value}}
  T.eq(field:cell(other,0,0),584,"other selector value")
end
local hall={map="zone:144",vars=p.vars}
local approach={map="zone:206",vars=p.vars}
T.eq(field:cell(hall,0,0),557,"castle does not open the League")
T.eq(field:cell(approach,0,1),414,"castle does not open the tower")
apply(144,0x198,1)
T.eq(field:cell(hall,0,0),617,"League selector still applies")
T.eq(field:cell(p,0,0),608,"League does not reset castle")
T.eq(field:cell({map=approach.map,fieldSettings={[4]={value=1,scope=1}}},0,1),418,
  "legacy tower record still resolves")
T.finish()
