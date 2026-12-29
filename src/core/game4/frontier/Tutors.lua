-- The three who teach moves for Battle Points (scrcmd_move_tutor.c). A row of field.tutors is a move, its price and who
-- teaches it. Its number is the bit in each species' list.
local Binary = require("src.import.gen5.Binary")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Tutors = {}
local floor = math.floor

-- Forms with a list of their own come after the species.
local forms={[386]={496,497,498},[413]={499,500},[487]={501},[492]={502},[479]={503,504,505,506,507}}

local function rows(cart)
  local r,list=Binary.reader(cart:table("field.tutors")),{}
  for i=0,r.size/4-1 do list[i]={move=r.u16(i*4),cost=r.u8(i*4+2),tutor=r.u8(i*4+3)} end
  return list
end

-- What a tutor can teach a Pokémon that it doesn't know.
function Tutors.moves(cart,mon,tutor)
  local form=forms[mon.species] and forms[mon.species][mon.form or 0]
  local species,list,all=form and form-2 or mon.species,{},rows(cart)
  local known={}
  for _,move in ipairs(mon.moves or {}) do known[type(move)=="table" and move.id or move]=true end
  for bit=0,#all do
    local row=all[bit]
    if row.tutor==tutor and not known[row.move] and cart:tutorBit(species,bit) then list[#list+1]=row end
  end
  return list
end

function Tutors.pages(cart,mon,tutor)
  local count=#Tutors.moves(cart,mon,tutor)
  return count==0 and 0 or count<=7 and 1 or floor(count/6)+1
end

-- The rows of a page's list, with the message of the script's bank.
function Tutors.page(cart,mon,tutor,page)
  local moves,list=Tutors.moves(cart,mon,tutor),{}
  local more=#moves>7
  local first=more and page*6 or 0
  local count=more and math.min(6,#moves-first) or #moves
  local text=count+(more and 1 or 0)>=4 and 1 or 0
  for i=1,count do
    local row=moves[first+i]
    list[i]={move=row.move,cost=row.cost,message=text}
  end
  if more then list[#list+1]={message=2,value=0xfffd} end
  list[#list+1]={message=3,value=0xfffe}
  return list
end

function Tutors.price(cart,move)
  local all=rows(cart)
  for i=0,#all do if all[i].move==move then return all[i].cost end end
  return 0
end

-- PartyMonSetMoveInSlot: slot counts from 1.
function Tutors.teach(cart,mon,slot,move)
  if slot<=#mon.moves then return Roster.replace(cart,mon,slot,move) end
  mon.moves[#mon.moves+1]=move
  Rules.move(cart,move,mon.pp)
end

return Tutors
