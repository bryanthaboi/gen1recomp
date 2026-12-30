-- Offline Appeal cues for the four IRBO shows, a/1/1/1..4 member 2.
-- Ticks count VBlanks from the first stream update (tick 0). In ov132
-- +430/+436 input and performer logic run before +448 dispatches cues.
-- This models single-tick updates, not rendering or the stage teardown.
local Binary = require("src.import.gen5.Binary")
local Timeline = {}

-- ov132 +5894 dispatch table. Each u16 opcode has this many 32-bit
-- operands. Only commands present in the four built-in shows are known.
local widths = {
  [0]=0, [1]=1, [3]=1, [4]=1, [5]=1, [8]=1, [9]=2, [10]=2, [11]=6,
  [12]=6, [14]=1, [16]=5, [17]=4, [28]=2, [29]=1, [31]=6, [35]=3,
  [38]=5, [39]=2, [42]=1, [43]=0, [44]=0, [45]=0, [46]=2, [47]=1,
  [48]=1, [49]=0, [50]=2, [51]=2,
}
-- The solo scenes in a/0/4/7 add four more. +2ab8 waits until the scene
-- reaches a tick. The rest are performer effects without a pose.
local sceneWidths = setmetatable({[2]=1, [13]=1, [40]=2, [41]=1}, {__index=widths})
-- Commands that move the stage. The others only pace the streams.
local names = {
  [4]="curtain", [5]="curtain", [9]="visible", [10]="flip", [11]="place", [12]="move",
  [13]="resume", [14]="freeze", [41]="sparkle",
  [16]="jump", [28]="light", [29]="dark", [31]="aim", [38]="rotate", [39]="face",
  [42]="focus", [43]="unfocus", [46]="gather", [50]="solo", [51]="finale",
}
-- Position of a command's performer operand. -1 selects the performers
-- the stream last named with opcode 17 (+2d74 and +38f8).
local performers = {[9]=1, [10]=1, [11]=1, [12]=1, [13]=1, [14]=1, [16]=1, [31]=2, [38]=1, [39]=1, [41]=1, [51]=1}

local function record(moves, stream, tick, op, count, arg)
  if op == 17 then
    stream.mask = 0
    for i=1,4 do if arg(i) == 1 then stream.mask = stream.mask+2^(i-1) end end
  end
  local name = names[op]
  if not name then return end
  local move = {tick=tick, name=name, op=op, stream=stream.index}
  for i=1,count do move[i] = arg(i) end
  local who = performers[op]
  if who then
    local actor = move[who]
    assert(actor >= -1 and actor <= 3)
    move.mask = actor == -1 and stream.mask or 2^actor
  end
  moves[#moves+1] = move
end
-- Verified member sizes, synchronization counts and the second operands
-- of each performer's two mode-1 callbacks.
local shows = {
  [7540]={barriers=18, cues={16,14}, track=1110},
  [6272]={barriers=18, cues={17,12}, track=1111, padding=2},
  [6392]={barriers=18, cues={18,11}, track=1112},
  [6256]={barriers=17, cues={19,13}, track=1113},
}

-- The interpreter runs consecutive nonblocking commands in one tick.
-- A yielding wait, even a zero-length one, resumes on a later update.
local function wait(n)
  assert(n >= 0 and n <= 65535)
  return math.max(1, n)
end

local function advance(r, stream, tick, barrier, result, show)
  while true do
    local op = r.u16(stream.pos)
    local count = assert(widths[op])
    local at = stream.pos + 2
    stream.pos = at + count * 4
    assert(stream.pos <= stream.limit)
    local function arg(i) return r.s32(at + 4*(i-1)) end
    record(result.moves, stream, tick, op, count, arg)
    if op == 0 then
      assert(stream.pos == stream.limit)
      return tick, true
    elseif op == 3 then
      assert(arg(1) == barrier)
      return tick, false
    elseif op == 1 then
      tick = tick + wait(arg(1))
    elseif op == 4 or op == 5 then
      -- +2af0/+2b5c wait for the curtain to move between 0 and 224.
      assert(stream.index == -1 and arg(1) == 1 and op == stream.curtain)
      stream.curtain = op + 1
      tick = tick + 112
    elseif op == 11 or op == 12 or op == 16 or op == 38 or op == 46 then
      local blocking = arg(count)
      assert(blocking == 0 or blocking == 1)
      if blocking == 1 then
        local duration = op == 46 and arg(1) or arg(2)
        if op == 16 then
          assert(duration > 0 and arg(3) > 0)
          duration = duration * arg(3)
        end
        tick = tick + wait(duration)
      end
    elseif op == 44 then
      assert(stream.index == -1 and not result.openTick and result.music[tick] == show.track)
      result.openTick = tick
      result.events[#result.events+1] = {tick=tick, mode=0}
    elseif op == 45 then
      assert(stream.index == -1 and result.openTick and not result.closeTick)
      result.closeTick = tick
      -- Show 3 closes Appeals before the stop on the same tick.
      result.closeBeforeStop = result.music[tick] == nil
    elseif op == 48 or op == 49 then
      -- ov132 +419c/+41b4 call +1230/+1244. A stop is false, while
      -- nil means leave music alone. Never overwrite an earlier cue.
      assert(stream.index == -1 and result.music[tick] == nil)
      stream.musicCount = stream.musicCount + 1
      if op == 48 then
        assert(stream.musicCount == 1 or stream.musicCount == 3)
        assert(arg(1) == (stream.musicCount == 1 and 1109 or show.track))
        result.music[tick] = arg(1)
      else
        assert(stream.musicCount == 2 or stream.musicCount == 4)
        result.music[tick] = false
      end
    elseif op == 50 then
      assert(stream.index >= 0 and arg(1) == stream.index and stream.cues < 2)
      stream.cues = stream.cues + 1
      assert(arg(2) == show.cues[stream.cues])
      result.events[#result.events+1] = {
        tick=tick, mode=1, performerIndex=stream.index, scene=arg(2),
      }
    end
  end
end

local function decode(bytes)
  local r = Binary.reader(bytes)
  local show = assert(shows[r.size])
  -- +c60 registers the conductor and directory entries 2..5 in order.
  local streams = {}
  for i=0,13 do
    local pos = r.u32(i*4)
    if i == 0 or (i >= 2 and i <= 5) then
      if i == 0 then
        assert(pos == 56)
      else
        local previous = streams[#streams]
        assert(pos > previous.pos and pos < r.size and pos % 2 == 0)
        previous.limit = pos
      end
      streams[#streams+1] = {pos=pos, index=#streams-1, cues=0, curtain=4, musicCount=0, mask=0}
    else
      assert(pos == 56)
    end
  end
  -- The second show's final stream has two bytes of alignment padding.
  streams[5].limit = r.size
  if show.padding then
    assert(r.u16(r.size-2) == 0)
    streams[5].limit = r.size-show.padding
  end

  local result = {events={}, music={}, moves={}}
  local start = 0
  for barrier=0,show.barriers do
    local latest = start
    for _,stream in ipairs(streams) do
      local tick, ended = advance(r, stream, start, barrier, result, show)
      assert(ended == (barrier == show.barriers))
      latest = math.max(latest, tick)
    end
    -- +2758 releases all waiting streams after the last arrival.
    start = latest + 1
  end
  result.endTick = start - 1 -- inclusive opcode 0, before stage cleanup
  assert(streams[1].curtain == 6 and result.closeTick and result.closeTick < result.endTick)
  assert(result.music[result.closeTick] == false)
  assert(#result.events == 9)
  table.sort(result.events, function(a,b)
    if a.tick ~= b.tick then return a.tick < b.tick end
    return (a.performerIndex or -1) < (b.performerIndex or -1)
  end)
  assert(result.events[1].mode == 0 and result.events[9].tick < result.closeTick)
  return result
end

function Timeline.decode(bytes)
  local ok, result = pcall(decode, bytes)
  if ok then return result end
  return nil, "Invalid Musical timeline."
end

-- A solo scene has one stream per result, best first. ov132 +cc0 picks
-- it from the performer's points. All ticks count from the first update.
local function scene(bytes, variant, mask)
  local r = Binary.reader(bytes)
  local stream = {pos=r.u32(4*variant), index=4, mask=mask}
  assert(stream.pos >= 56 and stream.pos < r.size)
  local moves, tick = {}, 0
  while true do
    local op = r.u16(stream.pos)
    local count = assert(sceneWidths[op])
    local at = stream.pos+2
    stream.pos = at+count*4
    assert(stream.pos <= r.size)
    local function arg(i) return r.s32(at+4*(i-1)) end
    record(moves, stream, tick, op, count, arg)
    if op == 0 then return moves
    elseif op == 1 then tick = tick+wait(arg(1))
    elseif op == 2 then tick = math.max(tick, arg(1))
    elseif (op == 11 or op == 12 or op == 16 or op == 38) and arg(count) == 1 then
      tick = tick+wait(op == 16 and arg(2)*arg(3) or arg(2))
    end
  end
end

function Timeline.scene(bytes, variant, mask)
  local ok, result = pcall(scene, bytes, variant, mask)
  if ok then return result end
  return nil, "Invalid Musical scene."
end

return Timeline
