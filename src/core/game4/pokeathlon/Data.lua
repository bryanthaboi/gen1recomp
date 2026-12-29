-- What the Pokéathlon's screens and events share: the numbers of courses and
-- events, and the tables kept beside overlay 96's code.
--
-- A course number is the one the scripts pass: 0 Speed, 1 Power, 2 Skill,
-- 3 Stamina, 4 Jump. An event number is 0 to 9, see Data.events.
-- Performance comes in two orders. The Summary goes power, skill, speed, jump,
-- stamina; a Pokémon in a course has power, stamina, jump, skill, speed, as in
-- its file (a/1/6/9). Both count from 1 here.
local Binary=require("src.import.gen5.Binary")
local bit=require("bit")
local Data={}

Data.events={[0]="HurdleDash","PennantCapture","CirclePush","BlockSmash","DiscCatch","LampJump",
  "RelayRun","RingDrop","SnowThrow","GoalRoll"}
Data.rounds,Data.teams,Data.members=3,4,3
Data.power,Data.stamina,Data.jump,Data.skill,Data.speed=1,2,3,4,5
Data.noRecord=0xFFFF
Data.maxPoints,Data.maxTotal,Data.maxCount=99999,999,9999999

-- Two people of each kind: the player's own billboard, then the commentator.
Data.playerPicture,Data.commentator={[0]=99,100},189
-- Textures of a person's billboard: standing and cheering.
Data.standing,Data.cheering,Data.speaking=0,27,11

local function reader(cart,name,at,size)
  local key="pokeathlon:"..name
  cart.pokeathlonTables=cart.pokeathlonTables or {}
  local r=cart.pokeathlonTables[key]
  if not r then
    r=Binary.reader(at and cart:tableAt(96,at,size) or cart:table(name))
    cart.pokeathlonTables[key]=r
  end
  return r
end
Data.reader=reader

function Data.s8(v) return v>127 and v-256 or v end

-- The three events of a course, in order.
function Data.course(cart,course)
  local r,list=reader(cart,"pokeathlon.events"),{}
  for i=0,Data.rounds-1 do list[i+1]=r.u8(course*4+i) end
  return list
end

-- What an event's best result has to beat for the last prize, and whether a
-- lower result is the better one, as only in the Hurdle Dash.
function Data.target(cart,event) return reader(cart,"pokeathlon.targets").u16(event*2) end
function Data.lowest(event) return event==0 end

-- The billboard of a computer team's trainer: a member of a/0/8/1.
function Data.trainer(cart,team)
  local sprite=reader(cart,"teams",0x35120,200).u16((team-1)*2)
  local r=reader(cart,"pokeathlon.rivals")
  for i=0,252 do
    if r.u32(i*8)==sprite then return r.u32(i*8+4) end
  end
  return 0
end

function Data.text(game,bank,number,args) return game.dialogue:message(bank,number,args,true) end

-- How a message wants to be written, which the port's reader leaves out: for
-- every line whether it is centred in its window and whether it is written
-- twice as high.
local breaks={[0xe000]=true,[0x25bc]=true,[0x25bd]=true}
function Data.layout(cart,bank,number)
  cart.pokeathlonTables=cart.pokeathlonTables or {}
  local key="layout:"..bank..":"..number
  local lines=cart.pokeathlonTables[key]
  if lines then return lines end
  local r=Binary.reader(cart:member("a/0/2/7",bank))
  local mask=r.u16(2)*765*(number+1)%65536*65537
  local at,count=bit.bxor(r.u32(4+number*8),mask),bit.bxor(r.u32(8+number*8),mask)
  local function code(i) return bit.bxor(r.u16(at+2*i),((number+1)*596947+i*18749)%65536) end
  local line,tall,i={},false,0
  lines={line}
  while i<count do
    local c=code(i)
    if c==0xffff then break end
    if c==0xfffe then
      local op,size=code(i+1),code(i+2)
      if op==0x205 then line.center=true
      elseif op==0xff01 then tall=code(i+3)==200 end
      i=i+size+3
    else
      if breaks[c] then line={};lines[#lines+1]=line else line.tall=tall end
      i=i+1
    end
  end
  cart.pokeathlonTables[key]=lines
  return lines
end

return Data
