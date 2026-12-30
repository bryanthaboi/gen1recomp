-- A server for one player of the GTS. offers is what a search finds, and the
-- first of them has a record that a trade hands out.
local Json=require("src.link.Json")
local Server={}

function Server.new(offers)
  local self={offers=offers or {},held={},asked={},away=false,wait=0}
  local answers={
    status=function() return {v=1,features={gts=1}} end,
    join=function(body)
      self.joined=body.version
      return {player=("a"):rep(16),token=("b"):rep(32)}
    end,
    ["gts/deposit"]=function(body)
      self.held[body.op]={op=body.op,status="listed"}
      return self.held[body.op]
    end,
    ["gts/withdraw"]=function(body)
      local op=self.held[body.op]
      if op.status=="listed" then op.status="withdrawn" end
      return op
    end,
    ["gts/mine"]=function(body) return {op=self.held[body.op]} end,
    ["gts/search"]=function() return {results=self.offers} end,
    ["gts/exchange"]=function(body)
      self.held[body.op]={op=body.op,status="traded",with={name="KAZ"},record=self.offers[1].record}
      return self.held[body.op]
    end,
  }
  self.transport={
    begin=function(_,request)
      if self.away then return {status="error",err="offline"} end
      local route=request.url:match("/global/(.*)$")
      self.asked[#self.asked+1]=route
      local answer=answers[route] and answers[route](request.body and Json.decode(request.body)) or {}
      return {status="ok",code=200,body=Json.encode(answer),left=self.wait}
    end,
    poll=function(_,handle)
      handle.left=(handle.left or 0)-1
      return handle.left>0 and {status="pending"} or handle
    end,
    release=function() end}
  return self
end

return Server
