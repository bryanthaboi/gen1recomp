-- A server that keeps Dress-Up photos, PC Boxes and Musical Photos. put adds
-- one, bend changes what it answers to "list" before that is sent.
local Json=require("src.link.Json")
local Server={}

function Server.new()
  local self={posts={dressup={},boxes={},musicals={}},asked={},bodies={},away=false,wait=0,
    features={gts=1,videos=1,dressup=1,boxes=1,musicals=1}}
  function self.put(board,data,name,gender)
    table.insert(self.posts[board],1,{head=data,trainer={name=name,gender=gender or 0},at=1,views=0,number="1"})
  end
  local fits={
    dressup=function(head,body) return head.photo.species==body.species end,
    boxes=function(head,body) return head.box.category==body.category end,
    musicals=function(head,body)
      if not body.species then return true end
      for _,actor in ipairs(head.photo.cast) do if actor.id==body.species then return true end end
    end,
  }
  local function answer(route,body)
    if route=="status" then return {v=1,features=self.features} end
    if route=="join" then return {player=("a"):rep(16),token=("b"):rep(32)} end
    local board,verb=route:match("^(%w+)/(%w+)$")
    if verb=="send" then
      local text=Json.encode(body.data)
      for _,post in ipairs(self.posts[board]) do
        if Json.encode(post.head)==text then return {error="same"},409 end
      end
      self.put(board,body.data,"ME")
      return {number="1"}
    end
    local out={}
    for _,post in ipairs(self.posts[board]) do
      if fits[board](post.head,body) then
        local copy=Json.decode(Json.encode(post))
        if self.bend then self.bend(copy) end
        out[#out+1]=copy
      end
    end
    return {results=out}
  end
  self.transport={
    begin=function(_,request)
      if self.away then return {status="error",err="offline"} end
      local route=request.url:match("/global/(.*)$")
      local body=request.body and Json.decode(request.body)
      self.asked[#self.asked+1],self.bodies[#self.bodies+1]=route,body or false
      local data,code=answer(route,body)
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
