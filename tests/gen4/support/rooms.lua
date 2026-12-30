-- A server with Battle Rooms. self.trainers is who waits in the room.
local Json=require("src.link.Json")
local Server={}

local function mon(species,moves,more)
  local out={species=species,moves=moves,otId=4,pid=species*7919,ivs={31,30,29,28,27,26},evs={0,252,4,252,0,0},friendship=200}
  for key,value in pairs(more or {}) do out[key]=value end
  return out
end
Server.mon=mon

function Server.trainer(name,more)
  local out={name=name,gender=0,version="heartgold",look=2,
    team={mon(95,{89,157},{item=234,nickname="ROCKY"}),mon(130,{57,37}),mon(94,{247},{shiny=true})}}
  for key,value in pairs(more or {}) do out[key]=value end
  return out
end

function Server.new()
  local self={asked={},bodies={},away=false,wait=0,features={rooms=1},rooms=5,trainers={},leaders={},fail={}}
  local answers={
    status=function() return {v=1,features=self.features} end,
    join=function() return {player=("a"):rep(16),token=("b"):rep(32)} end,
    ["rooms/count"]=function() return {rooms=self.rooms} end,
    ["rooms/enter"]=function(body)
      if body.room>self.rooms then return {error="no_room"},404 end
      return {day=20000,trainers=self.trainers}
    end,
    ["rooms/leaders"]=function(body)
      if body.room>self.rooms then return {error="no_room"},404 end
      return {leaders=self.leaders}
    end,
    ["rooms/send"]=function(body) self.sent=body return {sent=true} end,
  }
  self.transport={
    begin=function(_,request)
      if self.away then return {status="error",err="offline"} end
      local route=request.url:match("/global/(.*)$")
      local body=request.body and Json.decode(request.body) or {}
      self.asked[#self.asked+1],self.bodies[#self.bodies+1]=route,body
      local data,code
      if self.fail[route] then data,code={error=self.fail[route][1]},self.fail[route][2]
      else data,code=assert(answers[route],route)(body) end
      return {status="ok",code=code or 200,body=Json.encode(data),left=self.wait}
    end,
    poll=function(_,handle)
      handle.left=(handle.left or 0)-1
      return handle.left>0 and {status="pending"} or handle
    end,
    release=function() end}
  return self
end

return Server
