-- Reading a letter and writing one, overlay 136. The paper is on the lower
-- screen, and the upper one stays dark.
local Mail=require("src.core.game5.Mail")
local Phrases=require("src.core.game5.script.Phrases")
local Letter={bank=60}
local floor=math.floor
local blank=Phrases.blank
local frames=36
-- Where each sentence, the last word and the writer's name go.
local gap=84
local boxes={{24,24,208,32},{24,64,208,32},{24,104,208,32},{56,152,104,16},{168,144,80,24},{168,168,80,24}}
local WORD,CONFIRM,CANCEL=4,5,6

local function art(g,s)
  local Art=require("src.core.game4.UiArt")
  local kind=s.letter.kind
  local colors=require("src.import.gen5.Graphics").nclr(Art.member(g.cart,Mail.art,kind)).colors
  local function color(i) local c=colors[i+1] return {c.r/255,c.g/255,c.b/255} end
  s.art={paper=Art.screen(g.cart,Mail.art,12+kind,24+kind,kind,{opaque=true}),
    ink={color=color(17),shadow=color(18)},masks={}}
  if s.write then
    s.art.frames=Art.screen(g.cart,Mail.art,12+kind,frames,kind)
    for i=1,WORD do s.art.masks[i]=Art.screen(g.cart,Mail.art,12+kind,frames,kind,{mask=32+i}) end
  end
  return s.art
end

-- The sentence with its words. An open word leaves a gap.
function Letter.line(g,line,x,y,ink)
  if line[2]==blank then return end
  for text in (Phrases.sentence(g.text,line[1],line[2]).."\n"):gmatch("(.-)\n") do
    local at,left=1,x
    for from,slot,to in text:gmatch("(){011c:(%d)}()") do
      local plain,word=text:sub(at,from-1),line[3+tonumber(slot)]
      g.font:draw(plain,left,y,ink)
      left=left+g.font:width(plain)
      if word==blank then left=left+gap
      else
        word=Phrases.word(g.text,word)
        g.font:draw(word,left,y,ink)
        left=left+g.font:width(word)
      end
      at=to
    end
    g.font:draw(text:sub(at),left,y,ink)
    y=y+16
  end
end

function Letter.release(s)
  for _,name in ipairs({"paper","frames"}) do
    if s.art and s.art[name] then s.art[name]:release() end
  end
  for _,mask in pairs(s.art and s.art.masks or {}) do mask:release() end
  s.art=nil
end

function Letter.paper(g,s)
  local a=s.art or art(g,s)
  local lg=love.graphics
  lg.setColor(1,1,1)
  lg.draw(a.paper)
  if s.write then
    -- The frames are added to a quarter of the paper. The chosen one goes to
    -- white and back.
    lg.setBlendMode("alpha","premultiplied")
    lg.setColor(1,1,1,0.75)
    lg.draw(a.frames)
    lg.setBlendMode("add")
    local t=floor((g.time-s.since)*60)%26
    local level=(t<=13 and t or 26-t)/16*0.5
    if a.masks[s.index] then
      lg.setColor(level,level,level)
      lg.draw(a.masks[s.index])
    end
    lg.setBlendMode("alpha")
    lg.setColor(1,1,1)
  end
  for i,line in ipairs(s.letter.lines) do Letter.line(g,line,boxes[i][1],boxes[i][2],a.ink) end
  if s.letter.word~=blank then g.font:draw(Phrases.word(g.text,s.letter.word),64,152,a.ink) end
  if not s.write and not s.blank then g.font:draw(s.letter.author,168,154,a.ink) end
end

function Letter.draw(g)
  local s=g.service
  Letter.paper(g,s)
  if not s.write then return end
  local buttons=g.options.buttons
  local function label(id) return g.text:get(Letter.bank,id) end
  buttons:draw(label(0),168,144,80,s.index==CONFIRM)
  buttons:draw(label(1),168,168,80,s.index==CANCEL,true)
  if not s.message then return end
  if s.answer then
    love.graphics.setColor(0,0,0,0.6)
    love.graphics.rectangle("fill",0,0,256,192)
  end
  require("src.core.game5.View").frame(g,0,0,256,48)
  g.font:draw(label(s.message),12,8,{color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}})
  if s.answer then
    buttons:draw(label(4),184,48,72,s.answer==1)
    buttons:draw(label(5),184,72,72,s.answer==2)
  end
end

function Letter.upper()
  love.graphics.setColor(0,0,0)
  love.graphics.rectangle("fill",0,0,256,192)
  love.graphics.setColor(1,1,1)
end

local function pick(g,s)
  if s.index==CANCEL then
    s.message,s.answer=3,1
    return g.audio:effect(0x551)
  elseif s.index==CONFIRM and not Mail.written(s.letter) then
    s.message=2
    return g.audio:effect(0x54d)
  end
  g.audio:effect(0x54d)
  return g:resume(s.index)
end

local function answer(g,s)
  g.audio:effect(s.answer==1 and 0x54d or 0x551)
  if s.answer==1 then return g:resume(CANCEL) end
  s.message,s.answer=nil,nil
end

local ways={
  up={3,1,2,3,3,5},down={2,3,4,5,6,1},
  left={1,2,3,4,4,4},right={1,2,3,5,5,6}}

function Letter.press(g,key)
  local s=g.service
  if not s.write then
    if key=="a" or key=="b" or key=="start" then
      g.audio:effect(0x551)
      return g:resume()
    end
    return
  end
  if s.answer then
    if key=="up" or key=="down" then s.answer=3-s.answer return g.audio:effect(0x548)
    elseif key=="a" then return answer(g,s)
    elseif key=="b" then s.answer=2 return answer(g,s) end
    return
  elseif s.message then
    if key=="a" or key=="b" then s.message=nil end
    return
  end
  if ways[key] then
    s.index,s.since=ways[key][s.index],g.time
    return g.audio:effect(0x548)
  elseif key=="start" then s.index=CONFIRM return g.audio:effect(0x548)
  elseif key=="b" then s.index=CANCEL return pick(g,s)
  elseif key=="a" then return pick(g,s) end
end

function Letter.tap(g,x,y)
  local s=g.service
  if not s.write then return Letter.press(g,"b") end
  if s.answer then
    if x>=184 and y>=48 and y<96 then
      s.answer=y<72 and 1 or 2
      return answer(g,s)
    end
    return
  elseif s.message then s.message=nil return end
  for i,box in ipairs(boxes) do
    if x>=box[1] and x<box[1]+box[3] and y>=box[2] and y<box[2]+box[4] then
      s.index,s.since=i,g.time
      return pick(g,s)
    end
  end
end

local function open(g,state)
  state.since,state.index=g.time,state.index or 1
  return require("src.core.game5.menu.Services").open(g,Letter,state)
end

function Letter.read(g,letter,unsigned)
  if Mail.missing(g) then return end
  return open(g,{letter=letter,blank=unsigned})
end

-- Returns the finished letter, or nothing when the player gives it up.
function Letter.compose(g,item)
  local Words=require("src.core.game5.menu.Words")
  if Mail.missing(g) then return end
  local letter,index=Mail.new(g.player,item),1
  while true do
    index=open(g,{letter=letter,write=true,index=index})
    if index==CANCEL then return end
    if index==CONFIRM then return letter end
    if index==WORD then
      local result=Words.run(g,1,{letter.word})
      if result then letter.word=result[1] end
    else
      local line=letter.lines[index]
      local result=Words.run(g,"sentence",{kind=line[1],id=line[2]==blank and 0 or line[2],line[3],line[4],
        fixed=Mail.fixed(letter),kinds=5})
      if result then letter.lines[index]={result.kind,result.id,result[1],result[2]} end
    end
  end
end

return Letter
