-- Read field event data directly from the US cartridge. These opcodes
-- describe map events, never native DS instructions. There is deliberately
-- no support for addresses, arbitrary file access or dynamically loaded code.
local Binary = require("src.import.gen5.Binary")
local DSHooks = require("src.mods.DSHooks")
local DSWorld = require("src.mods.DSWorld")
local Runtime = require("src.mods.Runtime")
local Banks = require("src.core.game4.field.Banks")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Ops = require("src.core.game4.field.Opcodes")
local Movement = require("src.core.game4.field.Movement")
local Commands = require("src.core.game4.field.Commands")
local Index = require("src.core.game4.field.ops.Index")
local HiddenItems = require("src.core.game4.field.HiddenItems")
local Wander = require("src.core.game4.field.Wander")
local Script = {}
Script.__index = Script

-- sScriptBankMapping, in descending order: first script, script bank and
-- message bank. Map-local IDs start at one.
local groups = {
  {10490,263,433},{10450,264,19},{10440,2,748},{10400,151,246},{10350,952,726},{10300,734,444},
  {10200,144,209},{10150,955,732},{10100,954,733},{10000,146,211},
  {9950,148,666},{9900,136,40},{9850,167,312},{9800,166,43},{9700,163,266},{9600,149,40},
  {9500,265,439},{9300,143,204},{9200,164,267},{9100,0,14},{9000,4,46},{8900,165,268},{8800,262,427},
  {8000,145,210},{7000,141,199},{5000,953,40},{3000,953,40},{2800,150,23},{2500,1,20},{2000,3,40},
}
local names = {[0x6B]="dex",[0x9C]="gear",[0x11B]="bag",[0x11C]="trainerCard",
  [0x11D]="canSave",[0x11E]="optionsButton",[0x76]="towerCleared",[0x986]="saveMoney"}
local menuSlots = {[0x11B]=3,[0x11C]=5,[0x11D]=6,[0x11E]=7}
local icons = {[0x6A]=true,[0x6B]=true,[0x9C]=true,[0x11B]=true,[0x11C]=true,[0x11D]=true,[0x11E]=true}
local function load(cart,map,id)
  local bank,_,text = unpack(Banks[map])
  local index = id-1
  for _,row in ipairs(groups) do
    if id>=row[1] then index,bank,text=id-row[1],row[2],row[3];break end
  end
  local r=Binary.reader(cart:member("a/0/1/2",bank))
  local at=index*4
  local pc=at+4+r.u32(at)
  assert(index>=0 and pc>=at+4 and pc<r.size,"Bad field event "..id)
  local f={r=r,pc=pc,bank=bank,text=text,returns={}}
  -- One argument at a time, moving on past it.
  f.reader={
    b=function() f.pc=f.pc+1;return r.u8(f.pc-1) end,
    h=function() f.pc=f.pc+2;return r.u16(f.pc-2) end,
    w=function() f.pc=f.pc+4;return r.s32(f.pc-4) end,
  }
  return f
end

-- The next command and its arguments, or only its number if it is unknown.
local function decode(f)
  local op=f.r.u16(f.pc)
  local spec=Index.ops[op] or Ops[op]
  if not spec then return op end
  f.pc=f.pc+2
  if spec.read then return op,{spec.read(f.reader)} end
  local args={}
  for kind in spec[2]:gmatch(".") do args[#args+1]=f.reader[kind]() end
  return op,args
end

-- The commands a script can come to that the port doesn't know, in any of its
-- branches and the scripts it calls: an empty list if it can run. nil if there
-- is no such script. What comes after an unknown command can't be read.
local builtin={[2000]=true,[2011]=true,[2048]=true,[2052]=true}
function Script.missing(cart,map,id)
  local found,listed,visited={},{},{}
  local function visit(number)
    if builtin[number] or visited[number] then return end
    visited[number]=true
    local f=load(cart,map,number)
    local open,seen={f.pc},{}
    while open[1] do
      f.pc=table.remove(open)
      while f.pc and not seen[f.pc] do
        seen[f.pc]=true
        local op,args=decode(f)
        if not args then
          if not listed[op] then found[#found+1],listed[op]=op,true end
          f.pc=nil
        elseif op==2 or op==21 or op==27 then f.pc=nil
        elseif op==20 then visit(args[1])
        elseif op==22 then f.pc=f.pc+args[1]
        elseif op==26 then open[#open+1]=f.pc+args[1]
        elseif op==28 or op==29 then open[#open+1]=f.pc+args[2] end
      end
    end
  end
  if not pcall(visit,id) then return end
  table.sort(found)
  return found
end

function Script.new(game,object)
  local self=setmetatable({game=game,p=game.player,cart=game.cart,object=object,
    special={},buffers={},tracks={},steps=0,cmp=0},Script)
  self:set(0x800D,object and object.id or 0)
  return self
end

function Script:get(id)
  if not id or id<0x4000 then return id end
  if id>=0x8000 then return self.special[id] or 0 end
  return self.p.vars[tostring(id)] or 0
end

function Script:set(id,value)
  if type(value)=="boolean" then value=value and 1 or 0 end
  if id>=0x8000 then self.special[id]=value
  else
    self.p.vars[tostring(id)]=value
    if id==0x4108 and value==4 then self.p.eggReturned=true end
  end
end

function Script:flag(id,on)
  local p = self.p
  local before = p.flags[tostring(id)]
  p.flags[tostring(id)] = on
  DSHooks.flagChanged(p,id,before,on)
  if names[id] then p[names[id]]=on end
  if on and not before and icons[id] then -- src/field/touchscreen_menu.c:739
    self.game.lastSelection=nil
    local events=self.game.events
    if events and events.thread then events.menuGranted=true end
  end
  if id==0x9C and on then p.contacts["0"]=true end
end

function Script:actor(id)
  if id==255 then return self.p end
  if id==253 then return self.game.follower end
  if id==241 then return self.game.world.focus end
  local object = self.game.world:object(self.p.map,id)
  if object then Wander.settle(object) end
  return object
end

function Script:flush(prompt)
  if not self.pending and not prompt then return end
  local text = self.pending or self.last
  self.pending=nil
  if not text then return false end
  self.last=text
  local gear=self.pendingGear
  self.pendingGear=nil
  local answer=coroutine.yield("text",text,prompt,gear,self.marks)
  -- Whoever reads can go round in a script for as long as they like.
  self.steps=0
  return answer
end

-- Eusine on Vermilion's eastern pier: this branch never looks up the player's
-- name, so the cartridge leaves it out ("Sorry, !").
local nameless={["483/15"]=true}
function Script:message(bank,index,slots)
  self:flush()
  slots=slots or self.buffers
  if not slots[1] and nameless[bank.."/"..index] then slots={""} end
  local layout={plain=true,inks="raw"}
  local s=self.game.dialogue:message(bank,index,slots,layout)
  if not s then
    if self.game.strict then error(("Unknown message %s/%s"):format(bank,index)) end
    print(("%s missing message %s/%s"):format(self.game.label or "Johto",bank,index))
  end
  s=s and Dialogue.settle(s)
  self.pending,self.marks=s,layout.focus
  if self.game.onMessage then self.game:onMessage(bank,index,s and Font.plain(s)) end
end

local function branch(f,relative,call)
  if call then
    assert(#f.returns<32,"Too many nested calls")
    f.returns[#f.returns+1]=f.pc
  end
  f.pc=f.pc+relative
end
local conditions={
  [0]=function(v) return v<0 end,function(v) return v==0 end,
  function(v) return v>0 end,function(v) return v<=0 end,
  function(v) return v>=0 end,function(v) return v~=0 end,
}
local function perform(self,f,op,args,depth)
  local r=f.r
  local a,b=unpack(args)
  if op==2 or op==21 then return "end"
  elseif op==17 then self.cmp=self:get(a)-b
  elseif op==18 then self.cmp=self:get(a)-self:get(b)
  elseif op==20 then
    if a==2048 or a==2052 then
      self:flush()
      coroutine.yield("mart",a==2052 and self:get(0x8004) or not self.p.eggReturned and "early" or "normal")
      self:message(435,1+require("src.core.game4.Mart").manner(self.p))
    elseif a~=2000 and a~=2011 then
      self:execute(a,depth+1)
    end
  elseif op==22 or op==26 then branch(f,a,op==26)
  elseif op==27 then f.pc=assert(table.remove(f.returns),"Invalid field return")
  elseif op==28 or op==29 then
    if conditions[a](self.cmp) then branch(f,b,op==29) end
  elseif op==30 or op==31 then
    -- Mom grants each button after its message. Map initialization and
    -- restored saves can also set these flags, without a presentation.
    if op==30 and self.pending and menuSlots[a] and not self.p[names[a]] then
      self:flush()
      self.newIcon=menuSlots[a]
    elseif op==30 and self.pending and a==0x9C and not self.p.gear then
      -- The gear flag precedes the item jingle. The new button appears
      -- after the receipt page, while Mom explains how to use it.
      self.pendingGear=true
    end
    self:flag(a,op==30)
  elseif op==32 then self.cmp=self.p.flags[tostring(a)] and 0 or -1
  elseif op==33 then self:flag(self:get(a),true)
  elseif op==36 then self.p.trainers[tostring(self:get(a))]=true
  elseif op==38 then self.cmp=self.p.trainers[tostring(self:get(a))] and 0 or -1
  elseif op==39 then self:set(a,(self:get(a)+self:get(b))%65536)
  elseif op==40 then self:set(a,(self:get(a)-self:get(b))%65536)
  elseif op==41 then self:set(a,b)
  elseif op==42 or op==43 then self:set(a,self:get(b))
  elseif op==94 then
    self:flush()
    local actor=self:actor(self:get(a))
    local t=Movement.start(actor,Movement.read(r,f.pc+b),function(x,z)
      return self.game.world:height(self.p.map,x,z,actor.floor or actor.y)
    end)
    -- A partner told to turn looks that way until it follows again.
    if t and actor==self.game.follower then actor.turned=true end
    if t then self.tracks[#self.tracks+1]=t end
  elseif op==95 then
    if #self.tracks>0 then coroutine.yield("move",self.tracks); self.tracks={} end
  else
    Commands.run(self,op,f.text,unpack(args))
  end
end

local numbers={}
for _,ops in ipairs({Ops,Index.ops}) do
  for op,spec in pairs(ops) do numbers[spec[1]]=op end
end

local function hooked(self,f,op,args,depth)
  local spec=Index.ops[op] or Ops[op]
  local offered={op=op,n=select("#",unpack(args))}
  for i,value in ipairs(args) do offered[i]=value end
  return Runtime.call("script.command",function(_,name,given)
    local wanted=name==spec[1] and op or numbers[name]
    if not wanted then error("unknown field command "..tostring(name),0) end
    return perform(self,f,wanted,given or {},depth)
  end,self.context,spec[1],offered)
end

function Script:execute(id,depth)
  depth = depth or 0
  assert(depth<10,"Too many nested scripts")
  local f = load(self.cart,self.p.map,id)
  local item = HiddenItems[id]
  if item then
    self:set(0x8000,item);self:set(0x8001,1);self:set(0x8002,id-7200)
  end
  while not self.stop do
    self.steps=self.steps+1
    assert(self.steps<=8192,"Field instruction limit")
    local op,args=decode(f)
    if not args then error(("Unknown field opcode %d at %d/%04X"):format(op,f.bank,f.pc)) end
    local step=self.context and Runtime.wantsHook("script.command") and DSWorld.live(self.game) and hooked or perform
    if step(self,f,op,args,depth)=="end" or op==2 or op==21 then break end
  end
  if depth==0 then self:flush() end
end

return Script
