-- A server that keeps Battle Videos. put(video,name) adds one, bend changes what
-- it answers to "list" and "get" before that is sent.
local Json=require("src.link.Json")
local Server={}

local function head(cast,video,name,card)
  local all,four=cast(video)
  local half,out=four and 3 or 6,{}
  for side=1,four and 4 or 2 do
    out[side]={}
    for i=1,half do out[side][i]=all[(side-1)*half+i] or nil end
  end
  return {type=video.type or video.platform,streak=video.streak or video.car,four=four,cast=out,rules=video.version,name=name,
    sprite=video.sprite,gender=video.gender,profile=card}
end

function Server.new(cast,prefix)
  local self={posts={},asked={},bodies={},away=false,wait=0}
  local function row(post,whole)
    local out={number=post.number,head=post.head,trainer={name=post.head.name,gender=0},at=1,views=post.views}
    if whole then out.data={video=post.video} end
    if self.bend then self.bend(out) end
    return out
  end
  function self.put(video,name,card)
    local number=("%s%010d"):format(prefix or "04",#self.posts+1234567)
    table.insert(self.posts,1,{number=number,head=head(cast,video,name,card),video=video,views=0})
    return number
  end
  local answers={
    status=function() return {v=1,features={gts=1,videos=1}} end,
    join=function() return {player=("a"):rep(16),token=("b"):rep(32)} end,
    ["videos/send"]=function(body)
      local text=Json.encode(body.data.video)
      for _,post in ipairs(self.posts) do
        if Json.encode(post.video)==text then return {error="same",number=post.number},409 end
      end
      return {number=self.put(body.data.video,body.data.video.name or "ME",body.data.profile)}
    end,
    ["videos/list"]=function(body)
      local out={}
      for _,post in ipairs(self.posts) do
        local fits=not body.types
        for _,type in ipairs(body.types or {}) do fits=fits or type==post.head.type end
        if body.species then
          local has=false
          for _,side in ipairs(post.head.cast) do for _,mon in ipairs(side) do has=has or mon.species==body.species end end
          fits=fits and has
        end
        if fits then out[#out+1]=row(post) end
      end
      return {results=out}
    end,
    ["videos/get"]=function(body)
      for _,post in ipairs(self.posts) do if post.number==body.number then return row(post,true) end end
      return {error="gone"},404
    end,
  }
  self.transport={
    begin=function(_,request)
      if self.away then return {status="error",err="offline"} end
      local route=request.url:match("/global/(.*)$")
      local body=request.body and Json.decode(request.body)
      self.asked[#self.asked+1],self.bodies[#self.bodies+1]=route,body or false
      local answer,code=answers[route](body)
      return {status="ok",code=code or 200,body=Json.encode(answer),left=self.wait}
    end,
    poll=function(_,handle)
      handle.left=(handle.left or 0)-1
      return handle.left>0 and {status="pending"} or handle
    end,
    release=function() end}
  return self
end

return Server
