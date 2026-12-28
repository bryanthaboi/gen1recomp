-- For the tests of abilities and held items: Pokémon without anything that
-- would get in the way, one attack at a time or a whole battle with them.
-- A chance always comes up, nothing is critical and every hit is the hardest.
local Battle=require("src.core.game4.battle.Battle")
local Holding=require("src.core.game4.battle.Holding")
local Rules=require("src.core.game4.battle.Rules")

return function(cart)
  local Bout={}
  function Bout.sure(n) return n==100 and 1 or n end
  function Bout.plain(mon,fields)
    mon.ability,mon.primary,mon.secondary=0,9,9
    mon.maxHp,mon.hp,mon.level=400,400,30
    mon.attack,mon.defense,mon.specialAttack,mon.specialDefense,mon.speed=50,50,50,50,50
    mon.gender,mon.pid,mon.stages,mon.volatile,mon.status,mon.sleep=2,0,{},{},nil,nil
    fields=fields or {}
    if fields.species then mon.species=fields.species end
    Holding.give(cart,nil,mon,fields.item)
    for key,value in pairs(fields) do mon[key]=value end
    return mon
  end
  function Bout.pair(mine,theirs)
    return Bout.plain(Rules.mon(cart,19,30),mine),Bout.plain(Rules.mon(cart,19,30),theirs)
  end
  -- The numbers of the messages, and the one that decides.
  local function numbers(shown)
    if type(shown)~="table" then return {shown},shown end
    if not shown.lines then return {shown.id},shown.id end
    local ids={}
    for i,line in ipairs(shown.lines) do ids[i]=type(line[2])=="table" and (line[2].id or line[2].lines[1][2]) or line[2] end
    return ids,shown.id
  end
  function Bout.use(user,target,id,opts,random)
    local _,shown=Rules.attack(user,target,Rules.move(cart,id,user.pp),random or Bout.sure,opts or {cart=cart})
    return numbers(shown)
  end
  -- What a move takes off, and the messages.
  function Bout.damage(id,mine,theirs,opts,random)
    local user,target=Bout.pair(mine,theirs)
    opts=opts or {}
    opts.cart=cart
    local before=target.hp
    local ids=Bout.use(user,target,id,opts,random)
    return before-target.hp,ids,user,target
  end

  -- ------- whole battles. fields is one row for each: mine, theirs, and in a
  -- double battle the second of each side. moves in a row are their moves.
  local function teach(mon,ids)
    mon.moves,mon.pp={},{}
    for i,id in ipairs(ids or {150}) do mon.moves[i]=Rules.move(cart,id,mon.pp) end
  end
  local function squeeze(text) return (tostring(text):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")) end
  Bout.squeeze,Bout.teach=squeeze,teach
  -- Everything that is shown until the next command.
  function Bout.shown(b)
    local lines={}
    for _=1,300 do
      if b.phase=="choose" and not b.resume then break end
      if b.message and b.message~="" then lines[#lines+1]=squeeze(b.message) end
      if b.phase=="result" or b.phase=="done" then break end
      b.anim,b.printer=nil,nil
      b:_advance()
    end
    return lines
  end
  function Bout.battle(rows,twins)
    local p={name="Ethan",trainerId=1,sprite=0,map=33,money=0,box={},seen={},caught={},flags={},settings={1,1,1},
      inventory={},badges=8,badgeSet={},party={}}
    for i=1,3 do
      p.party[i]={species=19,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}
    end
    local b=twins and Battle.trainer(cart,p,twins) or Battle.new(cart,p,19,30)
    Bout.shown(b)
    local list=twins and {b.allies[1],b.foes[1],b.allies[2],b.foes[2]} or {b.ally,b.foe}
    local records={p.party[1],nil,p.party[2],nil}
    for i,mon in ipairs(list) do
      local row=rows[i] or {}
      Bout.plain(mon,{speed=210-10*i})
      for key,value in pairs(row) do if key~="moves" and key~="item" then mon[key]=value end end
      mon.name=({"ONE","TWO","THREE","FOUR"})[i]
      Holding.hold(cart,mon,row.item)
      if records[i] then records[i].item=row.item else mon.item=row.item end
      teach(mon,row.moves)
      -- They come out anew, to say what they have to say.
      mon.volatile={}
    end
    b.random=Bout.sure
    b.weather=rows.weather
    b.field.weatherTurns=nil
    b:_save()
    return b,list
  end
  -- What is said as they come out.
  function Bout.enter(b)
    local lines={}
    b.phase,b.resume,b.message="action",nil,""
    local function rest() if not b:_settle(rest) then b:_choose() end end
    rest()
    for _,line in ipairs(Bout.shown(b)) do lines[#lines+1]=line end
    return lines
  end
  -- One turn: everybody uses their first move, or target says at whom.
  function Bout.turn(b,target)
    if not b.double then b:_act(b.ally.moves[1]) return Bout.shown(b) end
    for slot=1,2 do
      if b.phase~="choose" or b.commandSlot~=slot then break end
      b:_act(b.ally.moves[1],b.ally==b.allies[1] and target or nil)
    end
    return Bout.shown(b)
  end
  -- The place of a message in what was said, or nil and how it goes.
  function Bout.says(b,lines,message)
    local want=squeeze(b:_line(message,"?"))
    -- A long one takes two pages.
    for i,line in ipairs(lines) do if line==want or line.." "..tostring(lines[i+1])==want then return i end end
    return nil,want
  end
  return Bout
end
