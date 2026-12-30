-- Reads field scripts without running them, for tests of what a map can ask
-- for. It has its own table of shared scripts, so a mistake in Script.lua's
-- shows up as well.
local Binary=require("src.import.gen5.Binary")
local Banks=require("src.core.game4.field.Banks")
local Events=require("src.core.game4.field.Events")
local Opcodes=require("src.core.game4.field.Opcodes")
local found,Index=pcall(require,"src.core.game4.field.ops.Index")
local Scripts={}

-- sScriptBankMapping: the first script and the bank.
local groups={
  {10490,263},{10450,264},{10440,2},{10400,151},{10350,952},{10300,734},{10200,144},{10150,955},{10100,954},
  {10000,146},{9950,148},{9900,136},{9850,167},{9800,166},{9700,163},{9600,149},{9500,265},{9300,143},{9200,164},
  {9100,0},{9000,4},{8900,165},{8800,262},{8000,145},{7000,141},{5000,953},{3000,953},{2800,150},{2500,1},{2000,3},
}
-- Script.lua does these itself: signs and marts.
Scripts.builtin={[2000]=true,[2011]=true,[2048]=true,[2052]=true}

local function load(cart,map,id)
  local bank,index=Banks[map][1],id-1
  for _,row in ipairs(groups) do
    if id>=row[1] then bank,index=row[2],id-row[1];break end
  end
  local r=Binary.reader(cart:member("a/0/1/2",bank))
  local pc=index*4+4+r.u32(index*4)
  -- The first script stands behind the table, which ends with 0xFD13.
  assert(index*4+4<=r.u32(0)+4 and pc<r.size,"No script "..id)
  return r,pc,bank
end

-- Every command a script can come to, in all its branches and the scripts it
-- calls: ops[op]=true, and unknown[op]=place where one stopped the reading,
-- because its length isn't known. A place is the bank and the address in it.
-- Reading also stops at the places of the table stop, and sets those it came
-- to to "seen". nil if there is no such script.
function Scripts.read(cart,map,id,stop)
  local ops,unknown,visited={},{},{}
  local function visit(number)
    if visited[number] or Scripts.builtin[number] then return end
    visited[number]=true
    local r,start,bank=load(cart,map,number)
    local open,seen={start},{}
    while open[1] do
      local pc=table.remove(open)
      while pc and not seen[pc] do
        seen[pc]=true
        local place=("%d/%04X"):format(bank,pc)
        if stop and stop[place] then stop[place]="seen";break end
        local op=r.u16(pc)
        local spec=found and Index.ops[op] or Opcodes[op]
        if not spec then unknown[op]=place;break end
        ops[op]=true
        pc=pc+2
        local reader={b=function() pc=pc+1;return r.u8(pc-1) end,
          h=function() pc=pc+2;return r.u16(pc-2) end,w=function() pc=pc+4;return r.s32(pc-4) end}
        local args={}
        if spec.read then args={spec.read(reader)}
        else
          for kind in spec[2]:gmatch(".") do args[#args+1]=reader[kind]() end
          if op==400 and args[1]==2 then reader.h() end
        end
        if op==2 or op==21 or op==27 then break
        elseif op==20 then visit(args[1])
        elseif op==22 then pc=pc+args[1]
        elseif op==26 then open[#open+1]=pc+args[1]
        elseif op==28 or op==29 then open[#open+1]=pc+args[2] end
      end
    end
  end
  if not pcall(visit,id) then return end
  return ops,unknown
end

-- Every script of a map: {id=,what=}, by person, sign, tile and arrival.
function Scripts.of(world,cart,map)
  local list,data={},Events.mapData({game={cart=cart},maps={}},map)
  local function add(id,what) list[#list+1]={id=id,what=what} end
  for _,o in ipairs(world:allObjects(map)) do add(o.script,"person "..o.id) end
  for i,b in ipairs(data.background) do add(b.id,"sign "..i) end
  for i,t in ipairs(data.tiles) do add(t.id,"tile "..i) end
  for kind,id in pairs(data.init) do add(id,"arrival "..kind) end
  for i,c in ipairs(data.conditions) do add(c[3],"condition "..i) end
  return list
end

return Scripts
