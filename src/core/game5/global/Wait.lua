-- One line while a job runs. The script goes on with what the job answered.
local Wait={}
local function none() end
Wait.press,Wait.tap,Wait.release=none,none,none

function Wait.update(g)
  local s=g.service
  local over,answer=s.job()
  if over then return g:resume(answer or {}) end
end

function Wait.draw(g)
  local ui=g.options
  ui:drawHeader(g.service.title)
  for i,line in ipairs(g.font:wrap(g.service.line,240)) do g.font:draw(line,8,28+16*(i-1),ui.ink[0]) end
end

-- Answers what work returned.
function Wait.run(g,title,line,work)
  local job=require("src.core.game5.global.Link").job(function() return {work()} end)
  return unpack(require("src.core.game5.menu.Services").open(g,Wait,{title=title,line=line,job=job}),1,3)
end

return Wait
