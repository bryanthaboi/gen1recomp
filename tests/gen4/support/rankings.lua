-- A server with weekly rankings. self.answer is what it says to rankings/view.
local Json=require("src.link.Json")
local Server={}

local function scored(ids,from,by)
  local out={}
  for i,id in ipairs(ids) do out[i]={id=id,score=from-by*(i-1)} end
  return out
end

function Server.new()
  local types,species={8,0,3,12,1,2,4,5,6,7,9,10,11,13,14,15},{25,150,493,1,4,7}
  local self={asked={},bodies={},away=false,wait=0,features={gts=1,rankings=1},answer={week=1,
    current={{record=29,types=types,species=species},{record=26,types={3,0},species={}},{record=43,types={0},species={25}}},
    last={{record=31,types=scored(types,1234567,1000),species=scored(species,900,100)},
      {record=52,types={{id=2,score=40},{id=5,score=40},{id=1,score=3},{id=0,score=0}},species={{id=25,score=83}}},
      {record=76,types={{id=0,score=12}},species={{id=25,score=12}}}}}}
  self.transport={
    begin=function(_,request)
      if self.away then return {status="error",err="offline"} end
      local route=request.url:match("/global/(.*)$")
      self.asked[#self.asked+1],self.bodies[#self.bodies+1]=route,request.body and Json.decode(request.body) or false
      local data=route=="status" and {v=1,features=self.features}
        or route=="join" and {player=("a"):rep(16),token=("b"):rep(32)} or self.answer
      return {status="ok",code=self.code and route=="rankings/view" and self.code or 200,body=Json.encode(data),left=self.wait}
    end,
    poll=function(_,handle)
      handle.left=(handle.left or 0)-1
      return handle.left>0 and {status="pending"} or handle
    end,
    release=function() end}
  return self
end

return Server
