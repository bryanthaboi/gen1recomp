-- A server that lets two players meet. self.now moves by hand.
local Json=require("src.link.Json")
local Server={}

function Server.new()
  local self={asked={},cards={},results={},now=1000,lose=0,players=0}
  local waiting,match
  local rule,entries=1,{}
  local function contest(id)
    local own=entries[id]
    return {contest={id=9,rule=self.rule or rule,opens=self.opens or 0,closes=self.closes or 7200},last=self.last,
      own=own and {out=own.out,team=not own.out and own.team or nil,card=self.cards[id] or {rating=1500,battles=0,wins=0,losses=0},rank=own.rank,of=own.rank}}
  end
  local function card(id) return self.cards[id] or {rating=1500,battles=0,wins=0,losses=0} end
  local function seat(body) return match and (match[0].id==body.player and 0 or match[1].id==body.player and 1) or nil end
  local function found(id)
    local own=match and (match[0].id==id and 0 or match[1].id==id and 1)
    if not own then return end
    local other=match[1-own]
    return {match=("c"):rep(24),seat=own,seed=match.seed,rival={name=other.name,gender=0,version="black",look=other.wish.look,
      line=other.wish.line,team=self.change and self.change(other.wish.team,own) or other.wish.team,card=card(other.id)}}
  end
  local names={}
  local answers={
    status=function() return {v=1,features={live=1,contests=self.contests~=false and 1 or nil}} end,
    join=function(body)
      self.players=self.players+1
      local id=("%016x"):format(self.players)
      names[id]=body.name
      return {player=id,token=("b"):rep(32)}
    end,
    ["live/card"]=function(body) return {card=card(body.player)} end,
    ["live/seek"]=function(body)
      if body.mode=="contest" then body.team=entries[body.player].team end
      if not found(body.player) or match.done then
        if waiting and waiting.id~=body.player then
          match={[0]=waiting,{id=body.player,name=names[body.player],wish=body},seed=self.seed or 77}
          waiting=nil
        else waiting={id=body.player,name=names[body.player],wish=body} match=match and match.done and nil or match end
      end
      return found(body.player) or {waiting=true}
    end,
    ["contests/now"]=function(body) return contest(body.player) end,
    ["contests/join"]=function(body)
      entries[body.player]={out=false,team=body.team}
      return contest(body.player)
    end,
    ["contests/leave"]=function(body)
      entries[body.player].out=true
      return contest(body.player)
    end,
    ["live/stop"]=function(body)
      if waiting and waiting.id==body.player then waiting=nil end
      self.stopped=(self.stopped or 0)+1
      return {stopped=true}
    end,
    ["live/here"]=function(body) return {left=match.left==1-seat(body)} end,
    ["live/swap"]=function(body)
      local own,other=match[seat(body)],match[1-seat(body)]
      if self.left==seat(body) then self.left=nil match.left=seat(body) return {error="offline"},500 end
      own.said=own.said or {}
      own.said[body.n]=own.said[body.n] or body.text
      if other.said and other.said[body.n] then return {text=other.said[body.n],over=self.over~=nil and body.n>=self.over} end
      return (match.left or match.done) and {left=true} or {waiting=true}
    end,
    ["live/finish"]=function(body)
      local own=seat(body)
      match[own].result=body.result
      self.results[own]=body.result
      if body.result=="void" then match.done=true return {counted=false,card=card(body.player)} end
      if match.done then return {counted=match.counted==true,card=card(body.player)} end
      if not match[1-own].result and match.left~=1-own then return {waiting=true} end
      match.done,match.counted=true,true
      return {counted=true,card={rating=1516,battles=1,wins=1,losses=0}}
    end,
  }
  self.transport={
    begin=function(_,request)
      local route=request.url:match("/global/(.*)$")
      self.asked[#self.asked+1]=route
      if self.lose>0 and route=="live/swap" then self.lose=self.lose-1 return {status="error",err="offline"} end
      local data,code=assert(answers[route],route)(request.body and Json.decode(request.body) or {})
      return {status="ok",code=code or 200,body=Json.encode(data)}
    end,
    poll=function(_,handle) return handle end,
    cancel=function() end,
    release=function() end}
  return self
end

return Server
