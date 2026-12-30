-- Whether an adventure can be written: Continue has to accept it and bring
-- back exactly what was saved. This asks Continue's own code, so the two can't
-- drift apart. Then it looks for values that Continue keeps although they stop
-- the game later. Nothing here changes the player or touches a file.
local MoveList = require("src.core.game4.MoveList")
local SaveSerializer = require("src.core.SaveSerializer")
local Cart = require("src.import.gen4.Cart")
local Profile = require("src.core.game4.Profile")
local Inventory = require("src.core.game4.Inventory")
local Forms = require("src.core.game4.Forms")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Egg = require("src.core.game4.field.Egg")
local DayCare = require("src.core.game4.field.DayCare")
local Loan = require("src.core.game4.field.Loan")
local Roamer = require("src.core.game4.field.Roamer")
local Species = require("src.core.game4.Species")
local SaveCheck = {}

local function bounds(cart,record)
  local total=Rules.mon(cart,record.species,record.level,{},{}).growth.u32
  return total(record.level*4),record.level<100 and total((record.level+1)*4)-1 or total(400)
end

local function refit(cart,record)
  if type(record)~="table" or record.egg or not record.species or not record.level then return end
  local spare={}
  for key,value in pairs(record) do spare[key]=value end
  spare.pp={}
  for key,left in pairs(record.pp or {}) do spare.pp[key]=left end
  local mon=Roster.mon(cart,spare)
  if record.maxHp and record.maxHp~=mon.maxHp then
    if record.hp and record.hp>0 and record.maxHp>0 then
      record.hp=math.max(1,math.min(mon.maxHp,math.ceil(record.hp*mon.maxHp/record.maxHp)))
    end
    record.maxHp=mon.maxHp
  end
  for _,move in ipairs(mon.moves) do
    local left=record.pp and record.pp[move.key]
    if left then record.pp[move.key]=math.min(left,move.maxPP) end
  end
  if record.experience then
    local low,high=bounds(cart,record)
    record.experience=math.max(low,math.min(high,record.experience))
  end
end

-- What every New Game, Continue and door does to the player.
function SaveCheck.prepare(cart,p)
  Profile.prepare(p)
  Egg.prepare(cart,p)
  for _,records in ipairs({p.party,p.box}) do
    for _,record in ipairs(records) do Identity.prepare(cart,record) end
  end
  if cart and cart.edits or p.contentEdited then
    for _,records in ipairs({p.party or {},p.box or {},p.daycare and p.daycare.mons or {}}) do
      for _,record in ipairs(records) do refit(cart,record) end
    end
  end
  p.contentEdited=cart and cart.edits and true or nil
  DayCare.prepare(cart,p)
  Loan.recognize(cart,p)
  Roster.prepare(cart,p)
  Roamer.prepare(cart,p)
end

local function integer(x,min,max)
  return type(x)=="number" and x%1==0 and x>=min and x<=max
end

-- Stops the check. path leads to the value, such as {"party",1,"level"}. What
-- a mod stored is named the way that mod does it, without "modData" and its ID.
local function stop(path,why)
  local names,mod={},path[1]=="modData" and path[2] or nil
  for i=mod and 3 or 1,math.min(#path,8) do names[#names+1]=tostring(path[i]) end
  error({why=(#names>0 and table.concat(names,".") or mod and "its data" or "the save").." "..why,mod=mod},0)
end
local function need(ok,path,key,why)
  if ok then return end
  path[#path+1]=key
  stop(path,why)
end

-- The save format holds text, finite numbers, true, false and tables of them.
local function plain(value,path,open)
  local kind=type(value)
  if kind=="number" then
    if value~=value or value==math.huge or value==-math.huge then stop(path,"is not a finite number") end
    if value%1==0 and tonumber(tostring(value))~=value then stop(path,"is too large to be stored exactly") end
  elseif kind=="table" then
    if open[value] then stop(path,"contains itself") end
    if #path>=120 then stop(path,"is nested too deeply") end
    open[value]=true
    for key,inner in pairs(value) do
      if type(key)~="string" and type(key)~="number" then stop(path,"has a "..type(key).." as a key") end
      path[#path+1]=key
      plain(key,path,open)
      plain(inner,path,open)
      path[#path]=nil
    end
    open[value]=nil
  elseif kind~="string" and kind~="boolean" then
    stop(path,"is a "..kind..", which can't be saved")
  end
end

-- p.level, p.hp and so on repeat the starter's record. Continue takes them
-- from there.
local mirror={"hp","maxHp","level","experience","pp"}
local mirrored={}
for _,key in ipairs(mirror) do mirrored[key]=true end

local function same(saved,opened,path)
  if type(saved)~="table" or type(opened)~="table" then
    if saved~=opened then
      stop(path,("would become %s on Continue (it is %s)"):format(tostring(opened),tostring(saved)))
    end
    return
  end
  for key,value in pairs(saved) do
    if #path>0 or not mirrored[key] then
      path[#path+1]=key
      same(value,opened[key],path)
      path[#path]=nil
    end
  end
  for key in pairs(opened) do
    if saved[key]==nil and (#path>0 or not mirrored[key]) then need(false,path,key,"is missing") end
  end
end

-- toxic is badly poisoned. Nothing gives it yet.
local statuses={sleep=true,poison=true,toxic=true,burn=true,freeze=true,paralyze=true}
local ranges={friendship=255,otId=65535,otSecret=65535,otGender=2,ball=536,ability=123,metLevel=100,
  eggLocation=65535,metLocation=65535,sleep=7,nature=24,
  cool=255,beauty=255,cute=255,smart=255,tough=255,sheen=255,language=8,capsule=12,metTerrain=24,shinyLeaves=63,pokerus=255,markings=63}

-- One Pokémon in the party, a Box or the Day Care. Continue only looks at how
-- the party would fight. A bad record elsewhere stops the game when it is
-- taken out, so all three get the same questions.
local function pokemon(cart,record,path)
  if type(record)~="table" then stop(path,"is not a Pokémon record") end
  local function field(ok,key,why) need(ok,path,key,why) end
  field(Species.known(record.species),"species","must be 1 to 493, not "..tostring(record.species))
  field(integer(record.level,1,100),"level","must be 1 to 100, not "..tostring(record.level))
  field(type(record.moves)=="table","moves","is not a list")
  local known,count={},0
  for _ in pairs(record.moves) do count=count+1 end
  field(count==#record.moves and count<=4 and (count>0 or record.egg),"moves","must be a list of 1 to 4 moves")
  for _,id in ipairs(record.moves) do
    field(MoveList.known(id),"moves","has a bad move number: "..tostring(id))
    field(not known[id],"moves","has move "..id.." twice")
    known[id]=true
    field(record.ppUps==nil or type(record.ppUps)=="table" and integer(record.ppUps[tostring(id)] or 0,0,3),
      "ppUps","must be 0 to 3")
  end
  field(record.pp==nil or type(record.pp)=="table","pp","is not a table")
  field(record.experience==nil or integer(record.experience,0,2000000),"experience",
    "must be a whole number, not "..tostring(record.experience))
  field(record.item==nil or record.item==0 or Inventory.holdable(cart,record.item),"item",
    "can't be held: "..tostring(record.item))
  field(record.status==nil or statuses[record.status],"status","is unknown: "..tostring(record.status))
  field(record.form==nil or Forms.valid(record.species,record.form)==record.form,"form",
    "isn't one of this Pokémon: "..tostring(record.form))
  field(record.isStarter==nil or record.isStarter==true,"isStarter","must be true or absent")
  for _,key in ipairs({"nickname","ot","metDate","eggDate"}) do
    field(record[key]==nil or type(record[key])=="string",key,"is not text")
  end
  for key,max in pairs(ranges) do
    field(record[key]==nil or integer(record[key],0,max),key,
      ("must be 0 to %d, not %s"):format(max,tostring(record[key])))
  end
  field(record.ribbons==nil or type(record.ribbons)=="table","ribbons","is not a table")
  field(record.evs==nil or Identity.validEvs(record.evs),"evs","must be six numbers up to 255, 510 in all")
  -- Building one brings its PP into range, so it gets a list of its own.
  local spare={}
  for key,value in pairs(record) do spare[key]=value end
  spare.pp={}
  for key,left in pairs(record.pp or {}) do spare.pp[key]=left end
  local built,mon=pcall(Roster.mon,cart,spare)
  if not built then stop(path,"can't be built: "..tostring(mon):gsub("^.-:%d+: ","")) end
  field(record.maxHp==nil or record.maxHp==mon.maxHp,"maxHp","must be "..mon.maxHp..", not "..tostring(record.maxHp))
  field(record.hp==nil or integer(record.hp,0,mon.maxHp),"hp",
    ("must be 0 to %d, not %s"):format(mon.maxHp,tostring(record.hp)))
  for _,move in ipairs(mon.moves) do
    local left=record.pp and record.pp[move.key]
    field(left==nil or integer(left,0,move.maxPP),"pp",
      ("of move %s must be 0 to %d, not %s"):format(move.key,move.maxPP,tostring(left)))
  end
  -- Boxed and boarded Pokémon may have no experience. It is then the least
  -- their level needs.
  if record.experience and not record.egg then
    local low,high=bounds(cart,record)
    field(integer(record.experience,low,high),"experience",
      ("must be %d to %d at level %d, not %d"):format(low,high,record.level,record.experience))
  end
end

local function pokemonLists(cart,p)
  local seen,cells,starter={},{},nil
  local daycare=p.daycare
  if daycare~=nil and type(daycare)~="table" then stop({"daycare"},"is not a table") end
  -- Each list with its size and what Continue needs there or puts there.
  for _,list in ipairs({{"party",p.party,6,{"hp","maxHp","pp","experience"}},{"box",p.box,540,{"hp","pp"}},
      {"daycare",daycare and daycare.mons,2,{}},
      {"globalTerminal",p.globalTerminal and p.globalTerminal.gts and {p.globalTerminal.gts.mon},1,{}}}) do
    local name,records,max,needed=unpack(list,1,4)
    if records~=nil then
      if type(records)~="table" then stop({name},"is not a list") end
      local count=0
      for _ in pairs(records) do count=count+1 end
      if count~=#records or count>max then stop({name},"must be a list of up to "..max) end
      for i,record in ipairs(records) do
        local path={name,i}
        if seen[record] then stop(path,"is the same record as "..seen[record]) end
        seen[record]=name.."."..i
        pokemon(cart,record,path)
        for _,key in ipairs(needed) do need(record[key]~=nil,path,key,"is missing") end
        if record.isStarter then
          need(not starter,path,"isStarter","is already set on "..tostring(starter))
          starter=seen[record]
        end
        local cell=name=="box" and record.pcSlot
        if cell then
          need(integer(cell,1,540),path,"pcSlot","must be 1 to 540, not "..tostring(cell))
          need(not cells[cell],path,"pcSlot",("is cell %d, which holds %s"):format(cell,tostring(cells[cell])))
          cells[cell]=seen[record]
        end
      end
    end
  end
end

local function counters(p)
  for key,count in pairs(p.inventory) do
    -- A key such as "mod:orb" is another mod's item. The Bag skips it, and it
    -- stays for when that mod is back.
    if type(key)~="string" or not key:find(":",1,true) then
      local id=tonumber(key)
      if key~=tostring(id) or not Inventory.pocket(id) then stop({"inventory",key},"is not an item number") end
      local most=Inventory.space({},id)
      if not integer(count,1,most) then
        stop({"inventory",key},("must be 1 to %d, not %s"):format(most,tostring(count)))
      end
    end
  end
  for _,name in ipairs({"flags","trainers","seen","caught","taken"}) do
    for key,value in pairs(p[name]) do
      if type(key)~="string" or type(value)~="boolean" then
        stop({name,key},"must be true or false under a text key")
      end
    end
  end
  for key,value in pairs(p.vars) do
    if type(key)~="string" or not integer(value,0,65535) then
      stop({"vars",key},"must be 0 to 65535 under a text key")
    end
  end
end

local directions={up=true,down=true,left=true,right=true}

local anywhere={canStand=function() return true end}

local function inspect(cart,p,world)
  if type(p)~="table" then stop({},"is not a table") end
  if p.modData~=nil and type(p.modData)~="table" then stop({"modData"},"is not a table") end
  plain(p,{},{})
  -- The version decides which game's file is written.
  local expectedVersion = Cart.normalizeVersion(cart and cart.version)
  for key,value in pairs({engine="game4",version=expectedVersion,schema=1}) do
    if p[key]~=value then stop({key},"must stay "..value) end
  end
  for key,field in pairs(Profile.fields) do
    local value=p[key]
    if value~=nil and field.kind and type(value)~=field.kind then stop({key},"is not a "..field.kind) end
    if value~=nil and field.must and not field.valid(value,p) then stop({key},field.must) end
  end
  if not directions[p.dir] then stop({"dir"},"must be up, down, left or right") end
  pokemonLists(cart,p)
  local bytes=SaveSerializer.encode(p)
  local saved,opened=SaveSerializer.decode(bytes),SaveSerializer.decode(bytes)
  if not saved then stop({},"can't be read back") end
  local why=Profile.refusal(world or anywhere,saved,expectedVersion)
  if why=="place" then
    stop({},("can't be continued at %s, %s on map %s"):format(tostring(p.x),tostring(p.z),tostring(p.map)))
  elseif why then stop({},"has a value that Continue refuses") end
  SaveCheck.prepare(cart,opened)
  same(saved,opened,{})
  for _,key in ipairs(mirror) do
    if not pcall(same,saved[key],opened[key],{key}) then stop({key},"doesn't match the starter's own record") end
  end
  counters(saved)
end

function SaveCheck.record(cart,record)
  local ok,problem=pcall(pokemon,cart,record,{})
  if ok then return true end
  return nil,type(problem)=="table" and problem.why or tostring(problem)
end

-- true, or nil, the reason and the mod whose own data is at fault. Without a
-- world the place isn't checked.
function SaveCheck.check(cart,p,world)
  local ok,problem=pcall(inspect,cart,p,world)
  if ok then return true end
  -- What can't be checked isn't written either.
  if type(problem)~="table" then return nil,"the check failed: "..tostring(problem) end
  return nil,(problem.mod and "mod "..tostring(problem.mod)..": " or "")..problem.why,problem.mod
end

return SaveCheck
