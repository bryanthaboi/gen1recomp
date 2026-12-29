-- Who takes part in a course: the player's three Pokémon and three teams the
-- computer plays (PokeathlonCourse_SetupNpcParticipants).
--
-- A team is {name, npc=its number or nil, player=bool, picture=member of
-- a/0/8/1, mons={3}}. A mon has species, form, gender (0 to 2), shiny, pid,
-- nickname, stats (stars 0 to 4 in a course's order) and file, see Stats.base.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Stats=require("src.core.game4.pokeathlon.Stats")
local Shiny=require("src.core.game4.battle.Shiny")
local Identity=require("src.core.game4.Identity")
local Teams={}

-- The file of a computer team: three species, its name in bank 310 and what it
-- says before a course in bank 311.
function Teams.file(cart,number)
  local r=Binary.reader(cart:member("a/2/5/8",number-1))
  return {species={r.u16(0),r.u16(2),r.u16(4)},name=r.u8(6),line=r.u8(7)}
end

-- Five teams for each course, and as many for the Supreme Cup. None twice.
function Teams.choose(course,supreme,random)
  local pool,out={},{}
  for i=0,4 do pool[i]=i end
  for i=1,Data.teams-1 do
    local left=5-i
    local at=random(0,left)
    out[i]=pool[at]+course*5+(supreme and 50 or 0)+1
    pool[at]=pool[left]
  end
  return out
end

function Teams.npc(game,number)
  local cart,file=game.cart,Teams.file(game.cart,number)
  local team={npc=number,line=file.line,name=Data.text(game,310,file.name),picture=Data.trainer(cart,number),mons={}}
  for i,species in ipairs(file.species) do
    local ratio,base=cart:member("a/0/0/2",species):byte(17),Stats.base(cart,species,0)
    team.mons[i]={species=species,form=0,shiny=false,pid=0,gender=ratio==254 and 1 or ratio==255 and 2 or 0,
      nickname=Data.text(game,237,species),stats=base.course,file=base}
  end
  return team
end

-- One of the player's own, from the party or a Box. Only one in the party can
-- have had an Aprijuice.
function Teams.mon(game,record,juice)
  local cart=game.cart
  Identity.prepare(cart,record)
  local today=Stats.today(cart,record,juice)
  return {species=record.species,form=record.form or 0,shiny=Shiny.of(game.player,record),pid=record.pid,gender=record.gender,
    nickname=record.nickname or Data.text(game,237,record.species),stats=Stats.course(today),file=today.file,record=record}
end

function Teams.player(game,mons)
  local p=game.player
  return {player=true,name=p.name,mons=mons,female=p.sprite==97,
    picture=Data.playerPicture[p.sprite==97 and 1 or 0]}
end

return Teams
