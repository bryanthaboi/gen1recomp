-- No cache, desk state or save needed. Only member 2 is read for each show.
local T = require("tests.harness")
local Timeline = require("src.core.game5.activities.MusicalTimeline")
local Binary = require("src.import.gen5.Binary")

local function reject(bytes, label)
  local result, reason = Timeline.decode(bytes)
  T.check(result == nil and reason == "Invalid Musical timeline.", label)
end
reject(nil, "missing stream")
reject("", "empty directory")
reject(string.rep("\0",7540), "invalid directory with plausible length")

local rom = os.getenv("BLACK_ROM")
if rom then
  local file = assert(io.open(rom,"rb"))
  local data = file:read("*a")
  file:close()
  assert(data:sub(13,16) == "IRBO")
  local cart = require("src.import.gen5.Cart").open(data)
  -- Independent ov132 barrier trace. Each row gives the four staggered
  -- callbacks, simultaneous callback, input close and inclusive stream end.
  local expected = {
    {3417,3650,3883,4116,5159,5380,5554},
    {3050,3267,3484,3701,4934,5115,5289},
    {3008,3297,3586,3875,4694,4995,5169},
    {3523,3756,3989,4251,4714,4895,5069},
  }
  for show, ticks in ipairs(expected) do
    local bytes = cart:member("a/1/1/"..show,2)
    local timeline = assert(Timeline.decode(bytes))
    local events = timeline.events
    T.check(#events == 9 and timeline.openTick == 1236 and events[1].tick == timeline.openTick
      and events[1].mode == 0 and events[1].performerIndex == nil, "open "..show)
    for i=0,3 do
      local first, second = events[i+2], events[i+6]
      T.check(first.tick == ticks[i+1] and first.mode == 1 and first.performerIndex == i,
        "first callback "..show.."/"..i)
      T.check(second.tick == ticks[5] and second.mode == 1 and second.performerIndex == i,
        "simultaneous callbacks in stream order "..show.."/"..i)
    end
    T.eq(timeline.closeTick,ticks[6],"close "..show)
    T.eq(timeline.endTick,ticks[7],"end "..show)
    local music = timeline.music
    local count = 0
    for _ in pairs(music) do count = count+1 end
    T.check(count == 4 and music[234] == 1109 and music[934] == false, "intro cues "..show)
    T.check(music[935] == nil and music[1235] == nil, "no cue between tracks "..show)
    T.eq(music[timeline.openTick],1109+show,"track before opening "..show)
    T.eq(music[timeline.closeTick],false,"stop at closing "..show)
    T.eq(timeline.closeBeforeStop,show == 3,"close and stop order "..show)
    local track = 1109+show
    local play = assert(bytes:find("\48\0"..string.char(track%256,math.floor(track/256),0,0).."\44\0",1,true))
    reject(bytes:sub(1,play+5).."\49\0"..bytes:sub(play+8),"two music cues in a tick "..show)
    reject(bytes:sub(1,play+1).."\0"..bytes:sub(play+3),"unexpected track "..show)
    reject(bytes:sub(1,-2),"truncated "..show)
    reject(bytes:sub(1,8)..bytes:sub(1,4)..bytes:sub(13),"overlapping streams "..show)
    reject(bytes:sub(1,56).."\255\255"..bytes:sub(59),"unknown command "..show)
    local firstStream = Binary.reader(bytes).u32(8)
    reject(bytes:sub(1,firstStream-2).."\1\0"..bytes:sub(firstStream+1),"operand crosses boundary "..show)
    reject(bytes:sub(1,firstStream-6).."\255"..bytes:sub(firstStream-4),"out-of-order barrier "..show)
    local cue = assert(bytes:find("\50\0\0\0\0\0"..string.char(15+show).."\0\0\0",firstStream+1,true))
    reject(bytes:sub(1,cue+1).."\4"..bytes:sub(cue+3),"invalid performer "..show)
    reject(bytes:sub(1,cue+5).."\0"..bytes:sub(cue+7),"invalid callback "..show)
    if show == 2 then reject(bytes:sub(1,-2).."\1","invalid alignment padding") end
  end
end
T.finish("Black Musical timeline")
