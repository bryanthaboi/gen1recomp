-- A game of Black without its pictures: its lists, questions and battles go by one frame at a time.
local Services=require("src.core.game5.menu.Services")
local Cast={}
local open,choose=Services.open,Services.choose

function Cast.game(cart,name,ids,answer)
  local Battle=require("src.core.game5.Battle")
  local p=require("src.core.game5.Profile").new()
  p.name,p.stage,p.starter,p.trainerId=name,65,495,#name
  local g={player=p,cart=cart,text=require("src.core.game5.Text").new(cart),battle=Battle.new(cart),lines={},lists={},
    font={wrap=function(_,s) return {s} end},audio={effect=function() end},time=0}
  p.party={}
  for i,id in ipairs(ids) do p.party[i]=g.battle:mon(id,40+5*i) end
  p.party[1].nickname="ROCKY"
  function g:say(s) assert(not s:find("[{}]"),s) self.lines[#self.lines+1]=s end
  function g:ask(s) self:say(s) return answer(self,"ask",s) end
  function g:resume(value) self.answer={value} end
  function g:fight(_,options)
    local b=self.battle
    b:begin(p,"trainer",options)
    self.fought=options.facilityTrainer
    self.seat,self.own=options.duel.seat,p.party
    while not b.result do
      if b.mode=="message" and b.duration>0 then b:advance()
      elseif b.mode=="message" or b.mode=="wait" then b:update(.5)
      else
        local got=answer(self,b.mode,b)
        if got~="slow" then b:advance(got) else b:update(1) end
      end
      coroutine.yield()
    end
    return b.result
  end
  return g
end

Services.open=function(g,screen,s)
  if not g.pick then return open(g,screen,s) end
  if s.order then
    for i=1,s.count do s.order[i]=i end
    return "enter"
  end
  s.screen,g.service,g.answer=screen,s,nil
  g.lists[#g.lists+1]=s
  while not g.answer do
    if s.job then screen.update(g,1/60)
    else
      screen.update(g,1/60)
      if not g.answer then
        local got=g.pick(g,s)
        if got~="slow" then g.answer={got} end
      end
    end
    if not g.answer and s.job and g.quit then g.quit=nil screen.press(g,"b") end
    if not g.answer then coroutine.yield() end
  end
  return g.answer[1]
end
Services.choose=function(g,title,rows,...)
  if not g.pick then return choose(g,title,rows,...) end
  g.lists[#g.lists+1]={title=title,rows=rows}
  return g.pick(g,{title=title,rows=rows,plain=true})
end

function Cast.run(games,work,each)
  local threads={}
  for i,g in ipairs(games) do threads[i]=coroutine.create(function() return work(g,i) end) end
  for step=1,Cast.most or 60000 do
    local busy=false
    for i,thread in ipairs(threads) do
      if coroutine.status(thread)~="dead" then
        busy=true
        local ok,err=coroutine.resume(thread)
        if not ok then error(debug.traceback(thread,err),0) end
      end
    end
    if each then each(step) end
    if not busy then return step end
  end
  error("it never ends")
end

return Cast
