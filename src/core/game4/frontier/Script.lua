-- Runs the Frontier's own scripts (a/1/8/2), which have nothing to do with the
-- field's (frontier_script_context.c and frontier_system.c). A room has up to
-- eight tasks at a time. Each runs until a command ends its frame.
--
-- Numbers from 0x8000 are variables: 0x8000 to 0x8007 a task's own, 0x8008 to
-- 0x800F shared by the tasks and kept from room to room, 0x8010 to 0x8013 a
-- task's scratch numbers.
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Opcodes = require("src.core.game4.frontier.Opcodes")
local Script = {finish=0xFD13,path="a/1/8/2"}


-- ------- a task

local Task={}
Task.__index=Task

local function place(t,id)
  if id>=0x8000 and id<0x8008 then return t.vars,id-0x8000
  elseif id>=0x8008 and id<0x8010 then return t.system.vars,id-0x8008
  elseif id>=0x8010 and id<0x8014 then return t.data,id-0x8010 end
  error(("no Frontier variable 0x%X"):format(id))
end
function Task:var(id) local list,i=place(self,id) return list[i] or 0 end
function Task:set(id,value)
  local list,i=place(self,id)
  if value==true then value=1 elseif not value then value=0 end
  list[i]=value%65536
end
-- A number as it stands or the value of a variable.
function Task:get(value) return value>=0x8000 and value<0x8014 and self:var(value) or value end

function Task:byte() local v=self.code.u8(self.at) self.at=self.at+1 return v end
function Task:half() local v=self.code.u16(self.at) self.at=self.at+2 return v end
function Task:word() local v=self.code.u32(self.at) self.at=self.at+4 return v end
function Task:value() return self:get(self:half()) end

function Task:stop() self.over=true end
function Task:jump(at) self.at=at end
function Task:call(at) self.stack[#self.stack+1]=self.at self.at=at end
function Task:back()
  self.at=table.remove(self.stack)
  if not self.at then self.over=true end
end

-- What a command reads elsewhere: read is called with the task placed there.
function Task:aside(at,read)
  local back=self.at
  self.at=at
  local out=read(self)
  self.at=back
  return out
end

-- Text of the room's bank or of another one, with the names filled in.
function Task:text(id,bank)
  local system=self.system
  return system.dialogue:message(bank or system.bank,id,system.buffers,true) or ""
end
function Task:buffer(slot,text) self.system.buffers[slot+1]=tostring(text or "") end

local readers={
  b=function(t) return t:byte() end, h=function(t) return t:half() end, r=function(t) return t:half() end,
  v=function(t) return t:value() end,
  w=function(t) local by=t:word() return (t.at+by)%4294967296 end,
}

-- One frame. commands is a table of functions by name (see Commands.lua).
function Task:run(commands)
  if self.over then return end
  if self.wait then
    if self.wait(self)==true then self.wait=nil end
    return
  end
  for _=1,20000 do
    local op=self:half()
    local entry=Opcodes.list[op]
    if not entry then error(("Frontier script %d: no command %d"):format(self.system.script,op)) end
    local args={}
    for i=1,#entry.kinds do args[i]=readers[entry.kinds:sub(i,i)](self) end
    local run=commands[entry.name] or error("Frontier command "..entry.name.." isn't built yet")
    local answer=run(self,unpack(args,1,#entry.kinds))
    if self.over then return end
    if type(answer)=="function" then self.wait=answer return end
    if answer then return end
  end
  error("a Frontier script never waits")
end

-- ------- the tasks of a room

local System={}
System.__index=System

function Script.new(app,script,bank)
  local member=app.cart:member(Script.path,script)
  return setmetatable({app=app,script=script,bank=bank,code=Binary.reader(member),vars={},tasks={},
    buffers={},dialogue=Dialogue.new(app.cart)},System)
end

-- GoToScript: the entry holds a distance from its own end.
function System:start(entry)
  local at=entry*4
  local task=setmetatable({system=self,app=self.app,code=self.code,at=at+4+self.code.u32(at),
    vars={},data={},stack={},compared=0},Task)
  for i=1,8 do
    if not self.tasks[i] then self.tasks[i]=task return task end
  end
  error("too many Frontier scripts at once")
end

function System:run(commands)
  for i=1,8 do
    local task=self.tasks[i]
    if task then
      task:run(commands)
      if task.over then self.tasks[i]=nil end
    end
  end
end

-- ------- all commands of a script, for the tests

function Script.commands(cart,script)
  local data=cart:member(Script.path,script)
  local r,found,seen,queue=Binary.reader(data),{},{},{}
  local at=0
  while r.u16(at)~=Script.finish do
    queue[#queue+1]=at+4+r.u32(at)
    at=at+4
  end
  local entries=#queue
  local ends={End=true,Exit=true,Return=true,GoTo=true,ChangeModeWithTask=true}
  local jumps={GoTo=true,GoToIf=true,Call=true,CallIf=true}
  while #queue>0 do
    local p=table.remove(queue)
    while p and not seen[p] do
      seen[p]=true
      local entry=assert(Opcodes.list[r.u16(p)],"unknown Frontier command")
      found[entry.name]=(found[entry.name] or 0)+1
      p=p+2
      for kind in entry.kinds:gmatch(".") do
        if kind=="b" then p=p+1
        elseif kind=="w" then
          p=p+4
          if jumps[entry.name] then queue[#queue+1]=(p+r.u32(p-4))%4294967296 end
        else p=p+2 end
      end
      if ends[entry.name] then p=nil end
    end
  end
  return found,entries
end

-- Pairs of a step and its count, as ApplyMovement names them.
function Script.steps(t,at)
  return t:aside(at,function()
    local list={}
    while true do
      local code=t:half()
      if code==Script.finish then return list end
      list[#list+1],list[#list+2]=code,t:half()
    end
  end)
end


return Script
