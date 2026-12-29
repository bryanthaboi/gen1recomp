-- Seals, the twelve Ball Capsules they go on and what they do when a Ball
-- opens (seal_case.c and the BallSealEffect half of battle_anim_ball.c). A
-- Pokémon in the party wears a capsule by its number, record.capsule. The
-- original also copies the design into the Pokémon, but keeps both the same.
local Ball=require("src.core.game4.battle.Ball")
local Binary=require("src.import.gen5.Binary")
local Profile=require("src.core.game4.Profile")
local Spl=require("src.core.game4.battle.anim.Spl")
local Capsules={count=12,slots=8,last=80,most=99}
local floor,min,max=math.floor,math.min,math.max

-- The middle of the capsule on the editor's screen, where places are measured.
Capsules.x,Capsules.y=190,70

-- ------- the seal case

function Capsules.case(p) return Profile.get(p,"seals") end

-- Owned seals and those on a capsule count together.
function Capsules.counts(p)
  local case=Capsules.case(p)
  local all={}
  for key,count in pairs(case.owned) do all[tonumber(key)]=count end
  for _,capsule in pairs(case.capsules) do
    for _,seal in ipairs(capsule) do all[seal.id]=(all[seal.id] or 0)+1 end
  end
  return all,case.owned
end

function Capsules.owned(p,id) return Capsules.case(p).owned[tostring(id)] or 0 end

-- How many more of one kind fit (SealCase_CheckSealQuantity).
function Capsules.room(p,id) return Capsules.most-(Capsules.counts(p)[id] or 0) end

-- GiveOrTakeSeal gives or takes all of them or none.
function Capsules.change(p,id,count)
  if id<1 or id>Capsules.last then return false end
  local owned=Capsules.case(p).owned
  local key=tostring(id)
  local left=(owned[key] or 0)+count
  if left<0 or count>0 and Capsules.room(p,id)<count then return false end
  owned[key]=left>0 and left or nil
  return true
end

-- The kinds there are, on capsules or not, in the order of the case.
function Capsules.kinds(p)
  local all,list=Capsules.counts(p),{}
  for id=1,Capsules.last do if (all[id] or 0)>0 then list[#list+1]=id end end
  return list
end

-- ------- the capsules, 1 to 12

-- The seals on one, the front one first, or nil if there are none.
function Capsules.design(p,number)
  local list=number and Capsules.case(p).capsules[tostring(number)]
  return list and list[1] and list or nil
end

function Capsules.store(p,number,seals)
  local list={}
  for i,seal in ipairs(seals or {}) do list[i]={id=seal.id,x=seal.x,y=seal.y} end
  Capsules.case(p).capsules[tostring(number)]=list[1] and list or nil
end

-- The place in the party of the one that wears it.
function Capsules.wearer(p,number)
  for i,record in ipairs(p.party or {}) do if record.capsule==number then return i end end
end

function Capsules.remove(p,number)
  local slot=Capsules.wearer(p,number)
  if slot then p.party[slot].capsule=nil end
end

-- Whoever wears one of the two keeps the design.
function Capsules.switch(p,a,b)
  local one,two=Capsules.wearer(p,a),Capsules.wearer(p,b)
  if one then p.party[one].capsule=b end
  if two then p.party[two].capsule=a end
  local capsules=Capsules.case(p).capsules
  a,b=tostring(a),tostring(b)
  capsules[a],capsules[b]=capsules[b],capsules[a]
end

-- A capsule without seals comes off by itself, and only one can wear it.
function Capsules.tidy(p)
  for i,record in ipairs(p.party or {}) do
    local number=record.capsule
    if number and (not Capsules.design(p,number) or Capsules.wearer(p,number)~=i) then record.capsule=nil end
  end
end

-- Choosing one that the player gives away: it can't take the capsule along
-- (PartyMenu_HandleChooseMonForInGameTrade, PartyMonContextMenuAction_Store).
-- The original asks on the party screen, this once it is closed.
function Capsules.part(s)
  while true do
    local slot=coroutine.yield("party")
    local record=s.p.party[slot+1]
    if not record or not record.capsule then return slot end
    if coroutine.yield("text",s.game.dialogue:message(300,179),true) then
      record.capsule=nil
      return slot
    end
  end
end

-- What a trainer's data names, 0 for none: 8 seals of three bytes.
function Capsules.trainer(cart,number)
  if number==0 then return end
  local r,list=Binary.reader(cart:member("a/1/8/5",0)),{}
  for at=(number-1)*24,number*24-3,3 do
    local id=r.u8(at)
    if id>=1 and id<=Capsules.last then list[#list+1]={id=id,x=r.u8(at+1),y=r.u8(at+2)} end
  end
  return list
end

-- ------- a seal: its picture, its name and its particles (sSealData)

function Capsules.seal(cart,id)
  local at=id*4+1
  local picture,name,particles=cart:table("seal.data"):byte(at,at+2)
  return picture,name,particles
end

-- ------- in battle

-- gBallSealEmitDelays: those further out come later. All letters come together.
local function delay(cart,seal)
  local delays=cart:tableAt(7,0x1B95C,8)
  if seal.id>=0x32 and seal.id<=0x4D then return delays:byte(2) end
  local away=floor(math.sqrt((seal.x-Capsules.x)^2+(seal.y-Capsules.y)^2))
  return delays:byte(away>=56 and 4 or min(3,floor((away+1)/20))+1)
end

-- Every tick of a design, coming out of a Ball at x and y. at is the tick on
-- the timeline when it begins. It has the form of the pictures of a move, so
-- that Draw.lua can show it. Each seal has a particle system of its own.
function Capsules.show(cart,design,x,y,at)
  local show={cart=cart,at=at,record={}}
  local waiting,systems={},{}
  for i,seal in ipairs(design) do
    local _,_,member=Capsules.seal(cart,seal.id)
    waiting[i]={seal=seal,at=delay(cart,seal),
      system=Spl.new(cart,"a/0/9/5",member,Spl.random(seal.id*65536+seal.x*256+seal.y+i))}
    systems[i]=waiting[i].system
  end
  -- An emitter that never ended would hold up the battle.
  for tick=0,599 do
    local busy=false
    for _,one in ipairs(waiting) do
      if one.at==tick then
        local emitter=one.system:emit(0)
        if emitter then
          emitter.x=emitter.x+(x-128+one.seal.x-Capsules.x)*172
          emitter.y=emitter.y+(96-y+100-one.seal.y)*172
        end
      end
      busy=busy or one.at>tick
    end
    local parts={}
    for _,system in ipairs(systems) do
      system:update()
      busy=busy or #system.emitters>0
      parts[#parts+1]=system:list()
    end
    if not busy then break end
    show.record[tick+1]={parts=parts,bright=0,brightAll=false}
  end
  show.length=#show.record
  return show
end

-- BallSealEffect: with a capsule its seals take the place of the light that
-- comes out of a Ball. Returns whether they do. record is the player's own
-- Pokémon, mon the one in battle, at the tick on the timeline a. The battle
-- goes on after the last of them, and so does the sparkle of a shiny one.
function Capsules.open(battle,a,record,mon,at,back,slot)
  local design=record and Capsules.design(battle.player,record.capsule) or not record and mon.seals
  if not design then return false end
  local settings,cart=battle.player.settings,battle.cart
  if settings and settings[2]==1 or not (cart and cart.archive and cart.tableAt) then return true end
  local x,y=Ball.light(back,slot)
  local ok,show=pcall(Capsules.show,cart,design,x,y,at)
  if not ok then
    print((cart.label or "Johto").." seals unavailable: "..tostring(show))
    return false
  end
  a.seals=a.seals or {}
  a.seals[#a.seals+1]=show
  a.sealed=max(a.sealed or 0,at+show.length)
  a.length=max(a.length,a.sealed)
  return true
end

function Capsules.draw(g,a)
  for _,show in ipairs(a.seals or {}) do
    local frame=show.record[floor(a.frame-show.at+1e-6)+1]
    if frame then require("src.core.game4.battle.anim.Draw").sparkle(g,show,frame) end
  end
end

-- The mark on a party screen of a Pokémon that wears one, with its middle at x,y.
local marks=setmetatable({},{__mode="k"})
local function mark(cart,cell,x,y)
  marks[cart]=marks[cart] or {}
  local set=marks[cart]
  set[cell]=set[cell] or require("src.core.game4.UiArt").cell(cart,"a/0/2/1",20,19,cell,21,0)
  set[cell](x,y)
end
function Capsules.mark(cart,record,x,y)
  if record and record.capsule then mark(cart,2,x,y) end
end
-- The same for what it holds: one sign for a letter, one for all else.
function Capsules.held(cart,record,x,y)
  local id=record and record.item
  if id and id>0 then mark(cart,id>=137 and id<=148 and 1 or 0,x,y) end
end

return Capsules
