-- The Pokémon with more than one form: where the cartridge keeps what belongs
-- to each, and what turns one into another (pokemon.c). A record without form
-- is in the first one, 0. Records of the party, a Box or the Day Care go
-- through the functions below, which also see to stats, ability and moves.
local ItemList = require("src.core.game4.ItemList")
local Species = require("src.core.game4.Species")
local Forms = {}
local floor = math.floor

local BURMY, GIRATINA, SHAYMIN, ARCEUS, ROTOM = 412, 487, 492, 493, 479
Forms.GRISEOUS_ORB, Forms.GRACIDEA = 112, 466

-- SanitizeMonForm: how many there are. A number beyond that is the first one.
-- 494 is an Egg, and its second form Manaphy's.
local counts={[172]=2,[201]=28,[351]=4,[386]=4,[412]=3,[413]=3,[421]=2,[422]=2,[423]=2,[479]=6,[487]=2,
  [492]=2,[493]=18,[494]=2}
function Forms.valid(species,form)
  return form and form>0 and form<(counts[species] or 1) and form or 0
end
Forms.counts=counts

-- The form somebody is in. A battle changes some only for as long as it lasts.
function Forms.of(mon)
  local shape=mon.volatile and mon.volatile.shape
  return Forms.valid(mon.species,shape or mon.form)
end

-- What a record looks like in the menus: a species, or 494 for an Egg.
function Forms.shown(record)
  if record.egg then return 494,record.species==490 and 1 or 0 end
  return record.species,record.form or 0
end

-- ResolveMonForm: some have stats, types, abilities, moves and machines of
-- their own, under numbers after those of all species.
local own={[386]=496,[413]=499,[487]=501,[492]=502,[479]=503}
function Forms.index(species,form)
  form=Forms.valid(species,form)
  return form>0 and own[species] and own[species]+form-1 or species
end
-- Their record in the personal data. mon needs species and form.
function Forms.personal(cart,mon) return cart:member("a/0/0/2",Forms.index(mon.species,mon.form)) end
-- The first ability, or the second one with an odd personality number.
function Forms.ability(cart,mon)
  local data=Forms.personal(cart,mon)
  local first,second=data:byte(23),data:byte(24)
  return second and second>0 and (mon.pid or 0)%2==1 and second or first
end

-- ------- pictures

-- What to show is one number, species + Species.FORM times the form, so that a species
-- alone is its first form. Every Spinda looks different: for it the rest
-- is its personality and one more. Kept apart from the pictures of all species are, in
-- a/1/1/4, back, front, usual and shiny colors of each form.
function Forms.look(species,form,pid)
  if species==327 then return 327+Species.FORM*((pid or 0)+1) end
  return species+Species.FORM*Forms.valid(species,form)
end
local pictures={
  [172]=function(f) return 0x9a+f*2,0x9b+f*2,0xfc+f*2,0xfd+f*2 end,
  [201]=function(f) return 8+f*2,9+f*2,0xa0,0xa1 end,
  [351]=function(f) return 0x40+f,0x44+f,0xa2+f,0xa6+f end,
  [386]=function(f) return f*2,1+f*2,0x9e,0x9f end,
  [412]=function(f) return 0x48+f*2,0x49+f*2,0xaa+f*2,0xab+f*2 end,
  [413]=function(f) return 0x4e+f*2,0x4f+f*2,0xb0+f*2,0xb1+f*2 end,
  [421]=function(f) return 0x5c+f,0x5e+f,0xbe+f,0xc0+f end,
  [422]=function(f) return 0x54+f,0x56+f,0xb6+f*2,0xb7+f*2 end,
  [423]=function(f) return 0x58+f,0x5a+f,0xba+f*2,0xbb+f*2 end,
  [479]=function(f) return 0x8a+f*2,0x8b+f*2,0xec+f*2,0xed+f*2 end,
  [487]=function(f) return 0x96+f*2,0x97+f*2,0xf8+f*2,0xf9+f*2 end,
  [492]=function(f) return 0x86+f*2,0x87+f*2,0xe8+f*2,0xe9+f*2 end,
  [493]=function(f) return 0x60+f*2,0x61+f*2,0xc2+f*2,0xc3+f*2 end,
  [494]=function(f) return 0x84+f,0x84+f,0xe6+f,0xe6+f end,
}
-- The members of a picture and of its colors, or nil when it is an ordinary one.
function Forms.picture(look,back,shiny)
  local species=look%Species.FORM
  if not pictures[species] then return end
  local behind,front,usual,rare=pictures[species](floor(look/Species.FORM))
  return back and behind or front,shiny and rare or usual
end
-- Its height in a/1/1/7. There four of them are two further on.
local later={[172]=2,[479]=2,[487]=2,[492]=2}
function Forms.height(look,back)
  local member=Forms.picture(look,back)
  return member and member+(later[look%Species.FORM] or 0)
end

-- The icons after those of all species: the first one, and the palette of each.
-- Castform's and Cherrim's are only for the Pokédex.
local icons={[201]={507,("0"):rep(27)},[386]={503,"000"},[412]={534,"10"},[413]={536,"10"},[422]={538,"0"},
  [423]={539,"0"},[487]={540,"0"},[492]={541,"1"},[479]={542,"00000"}}
local listed={[351]={547,"000"},[421]={550,"1"}}
function Forms.icon(species,form,dex,egg)
  if egg or species==494 then
    if species==490 or form==1 then return 502,2 end
    return 501,1
  end
  local row=icons[species] or dex and listed[species]
  form=Forms.valid(species,form)
  if form>0 and row then return row[1]+form-1,tonumber(row[2]:sub(form,form)) end
  return species+7
end

-- How far after the first one a follower's model is: women of twelve species,
-- and the forms of others (FollowMon_GetSpriteID).
local women={}
for _,id in ipairs({3,25,154,202,208,214,415,443,444,445,449,450}) do women[id]=true end
local walking={[172]=1,[201]=27,[386]=3,[412]=2,[413]=2,[422]=1,[423]=1,[479]=5,[487]=1,[492]=1,[493]=17}
function Forms.walkers(species) return women[species] and 1 or walking[species] or 0 end
function Forms.walker(species,form,gender)
  if women[species] then return gender==1 and 1 or 0 end
  form=form or 0
  return form<=(walking[species] or 0) and form or 0
end

-- Only Shaymin has a second cry, 494.
function Forms.voice(mon)
  if type(mon)~="table" then return mon end
  return mon.species==SHAYMIN and Forms.of(mon)==1 and 494 or mon.species
end

-- ------- changes

local function roster() return require("src.core.game4.battle.Roster") end

-- Another form, with the ability and the stats that go with it.
function Forms.set(cart,record,form)
  form=Forms.valid(record.species,form)
  record.form=form>0 and form or nil
  record.ability=nil
  if record.hp or record.maxHp then return roster().recount(cart,record) end
end

-- The types of the plates, from HOLD_EFFECT_ARCEUS_FIRE (126) on.
local plates={10,11,13,12,15,1,3,4,2,14,6,5,7,16,17,8}
function Forms.plate(cart,item)
  if not item or item==0 then return 0 end
  local data=ItemList.data(cart,item)
  return plates[data:byte(3)-125] or 0
end

-- What an item does to its new holder, or its loss to the old one. Returns the
-- new form of a Giratina, which calls for a scene (see FormChange.lua).
function Forms.held(cart,record)
  if record.egg then return end
  if record.species==ARCEUS then
    local form=Forms.ability(cart,record)==121 and Forms.plate(cart,record.item) or 0
    record.form=form>0 and form or nil
  elseif record.species==GIRATINA then
    local form=record.item==Forms.GRISEOUS_ORB and 1 or 0
    if form~=(record.form or 0) then
      Forms.set(cart,record,form)
      return form
    end
  end
end

-- Mon_CanUseGracidea. A Shaymin has to come from an event, and by day.
function Forms.blooms(record,now)
  local hour=(now or os.date("*t")).hour
  return record.species==SHAYMIN and not record.egg and (record.form or 0)==0 and (record.hp or 0)>0
    and record.fateful==true and record.status~="freeze" and hour>=4 and hour<20
end

-- Shaymin is a hedgehog at night, in a Box and where others can meet it.
function Forms.fold(cart,record)
  if record.species~=SHAYMIN or (record.form or 0)==0 then return false end
  Forms.set(cart,record,0)
  return true
end
-- Party_TryResetShaymin, with the minutes since the last look. All of them
-- change at eight in the evening, and once more at four in the morning.
function Forms.night(cart,p,minutes,now)
  now=now or os.date("*t")
  local night=now.hour>=20 or now.hour<4
  local since=now.min+60*(night and (now.hour+4)%24 or now.hour-4)
  if since>=minutes+(night and 1 or 0) then return false end
  local changed=false
  for _,record in ipairs(p.party) do changed=Forms.fold(cart,record) or changed end
  return changed
end

-- Rotom takes a move from the machine it slips into, and leaves it there.
-- slot counts from 0: the move that goes if there are four others.
Forms.machines={315,56,59,403,437}
local machine={}
for form,move in ipairs(Forms.machines) do machine[move]=form end
function Forms.rotom(cart,record,form,slot)
  if record.species~=ROTOM then return false end
  local moves,new=record.moves,Forms.machines[form]
  record.pp=record.pp or {}
  local function forget(i)
    local key=tostring(moves[i])
    record.pp[key]=nil
    if record.ppUps then record.ppUps[key]=nil end
  end
  local function learn(i,move)
    if moves[i] then forget(i) end
    moves[i]=move
    record.pp[tostring(move)]=cart:member("a/0/1/1",move):byte(7)
  end
  local i=1
  while moves[i] do
    if not machine[moves[i]] then i=i+1
    elseif new then learn(i,new);new,i=nil,i+1
    else forget(i);table.remove(moves,i) end
  end
  if new then learn(#moves<4 and #moves+1 or (slot or 0)+1,new) end
  if not moves[1] then learn(1,84) end -- Thunder Shock
  Forms.set(cart,record,form)
  return true
end

-- BattleSystem_TryChangeForm: a Burmy that fought takes a cloak from around
-- the place. The numbers are those of the battle's ground.
local cloaks={[0]=1,1,[4]=1,[5]=1,[9]=2,[11]=2,[12]=2,[13]=2,[14]=2,[15]=2,[16]=2,[17]=1,[18]=2,[19]=2,[20]=2,
  [21]=2,[22]=2,[23]=1}
function Forms.cloak(record,ground)
  if record.species~=BURMY or record.egg then return end
  record.form=cloaks[ground]
end

return Forms
