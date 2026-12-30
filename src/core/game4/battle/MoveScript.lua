-- Singles subset of battle_anim_system.c. Decode the cartridge script
-- once per move and side. All offsets are relative to the operand word.
local MoveList = require("src.core.game4.MoveList")
local Binary = require("src.import.gen5.Binary")
local MoveScript = {}
local cache=setmetatable({},{__mode="k"})
local widths = {
  1,0,1,0,0,1,0,0,2,0, 1,0,2,2,2,1,2,2,2,0,
  0,1,2,1,5,4,3,0,0,0, 3,2,1,1,3,5,5,0,0,0,
  0,0,0,0,1,2,3,4,8,6, 0,2,3,1,0,1,0,1,4,0,
  1,1,2,2,3,3,1,0,1,1, 5,1,1,8,2,3,2,2,9,8,
  1,2,3,1,0,1,3,1,
}
function MoveScript.width(op,operand)
  local size=widths[op+1]
  if size and (op==45 or op==55 or op==78) then return size+operand(size),size end
  return size,size
end
function MoveScript.decode(data,enemy)
  local r=Binary.reader(data)
  local pc,clock,task,cry=0,0,0,0
  local stack,loops,banks={},{},{}
  local script={sounds={},emitters={},motions={}}
  local function arg(n) return r.s32(pc+4*n) end
  local function sound(id,delay,kind,pan)
    local cues=script.sounds
    cues[#cues+1]={at=clock+(delay or 0),id=id,kind=kind,pan=pan}
  end
  for _=1,1024 do
    local op=arg(0)
    local size=assert(widths[op+1],"invalid battle animation instruction "..op)
    if op==45 or op==55 or op==78 then size=size+arg(size) end
    local nextPC=pc+4*(size+1)
    assert(size>=0 and size<=48 and nextPC<=r.size,"invalid animation operands")
    local function jump(n) nextPC=pc+4*(n+arg(n)) end
    if op==0 then clock=clock+arg(1)
    elseif op==1 then clock=math.max(clock,task)
    elseif op==2 then loops[#loops+1]={pc=nextPC,left=arg(1)}
    elseif op==3 then
      local loop=assert(loops[#loops])
      loop.left=loop.left-1
      if loop.left>0 then nextPC=loop.pc else table.remove(loops) end
    elseif op==4 then
      script.duration=math.max(clock,task)
      return script
    elseif op==22 then sound(arg(1),0,nil,(arg(2)+128)%256-128)
    elseif op==5 or op==24 or op==35 or op==36 then sound(arg(1))
    elseif op==10 then stack[#stack+1]=nextPC; jump(1)
    elseif op==11 then nextPC=assert(table.remove(stack))
    elseif op==13 or op==15 or op==70 then jump(1)
    elseif op==14 and arg(1)==0 then jump(2)
    elseif op==25 then
      for i=0,math.min(31,arg(4)-1) do sound(arg(1),i*arg(3)) end
    elseif op==26 then sound(arg(1),arg(3))
    elseif op==44 then sound(arg(1),0,"stop")
    elseif op==45 then
      local f={id=arg(1),at=clock}
      for j=1,arg(2) do f[j]=arg(j+2) end
      script.motions[#script.motions+1]=f
      local duration=({[36]=8,[42]=10,[52]=f[1],[57]=f[1],[60]=f[3],[78]=4})[f.id]
      if duration then task=math.max(task,clock+math.min(60,duration)) end
      if f.id==36 and not script.hit then script.hit=clock end
    elseif op>=46 and op<=49 then
      local index=op==47 and 3 or op==48 and (enemy and 5 or 2) or 2
      local e={at=clock,bank=banks[arg(1)],id=arg(index),callback=arg(size)}
      if arg(size)==17 and nextPC+32<=r.size and arg(size+1)==55 then
        e.anchor=arg(size+4)
      end
      script.emitters[#script.emitters+1]=e
    elseif op==51 or op==52 then
      banks[arg(1)]=op==51 and arg(2) or 1000+arg(3)
      clock=clock+2
    elseif op==64 then jump((arg(1)==0)==enemy and 3 or 2)
    elseif op==65 then
      sound(arg(1),0,"cry")
      cry=clock+(arg(1)==9 and 13 or 30)
    elseif op==66 then clock=math.max(clock,cry)
    end
    pc=nextPC
  end
  error("battle animation instruction budget exceeded")
end

function MoveScript.read(cart,id,enemy,effect)
  -- an added move without an animation of its own has its base's
  if not effect and not (cart.edits and cart.edits["a/0/1/0"] and cart.edits["a/0/1/0"][id]) then id=MoveList.base(id) end
  local key=(effect and 20000 or 0)+(enemy and 10000 or 0)+id
  cache[cart]=cache[cart] or {}
  local bank=cache[cart]
  if bank[key]==nil then
    local data=cart:member(effect and "a/0/6/1" or "a/0/1/0",id)
    local ok,script=pcall(MoveScript.decode,data,enemy)
    bank[key]=ok and script or false
  end
  return bank[key]
end

return MoveScript
