local Base64 = require("src.core.Base64")
local BlackRecords = {}

local floor, min, max = math.floor, math.min, math.max

-- Received numbers, then 12 cards.
local CARD, FIRST = 0xCC, 0x100
BlackRecords.GIFTS = {
  read = function(_, p, ctx)
    local v = ctx.image:unseal("GIFTS")
    local gifts = { received = {}, cards = {} }
    for id = 1, 2047 do if v:flag(0, id) then gifts.received[id] = true end end
    for i = 0, 11 do
      local at = FIRST + i * CARD
      local card = Base64.encode(v:sub(at, CARD))
      if v:u16(at + 0xB0) ~= 0 and require("src.core.game5.MysteryGift").card(card) then
        gifts.cards[#gifts.cards + 1] = { card = card, taken = v:flag(at + 0xB4, 1) or nil,
          on = { v:u16(at + 0xAE) % 100, max(1, min(12, v:u8(at + 0xAD))), max(1, min(31, v:u8(at + 0xAC))) } }
      end
    end
    if next(gifts.received) or gifts.cards[1] then p.mysteryGift = gifts end
  end,
  write = function(_, p, ctx)
    local now = { }
    BlackRecords.GIFTS.read(nil, now, ctx)
    if ctx.alike(now.mysteryGift, p.mysteryGift) then return end
    local v, gifts = ctx.image:unseal("GIFTS"), p.mysteryGift or { received = {}, cards = {} }
    for id = 1, 2047 do v:putFlag(0, id, gifts.received[id] == true) end
    v:fill(FIRST, 12 * CARD)
    for i, row in ipairs(gifts.cards) do
      local at = FIRST + (i - 1) * CARD
      v:set(at, Base64.decode(row.card))
      v:put8(at + 0xAC, row.on[3])
      v:put8(at + 0xAD, row.on[2])
      v:put16(at + 0xAE, 2000 + row.on[1])
      v:putFlag(at + 0xB4, 1, row.taken == true)
    end
    ctx.image:seal("GIFTS", v)
  end,
}

local WIDE, COUNT, MOST, SAVES, RANK, SCORE = 71, 167, 999999999, 1, 123, 124
local function record(v, id)
  if id < WIDE then return v:u32(id * 4) end
  return v:u16(0x11C + (id - WIDE) * 2)
end
local function putRecord(v, id, value)
  if id < WIDE then v:put32(id * 4, value) else v:put16(0x11C + (id - WIDE) * 2, min(65535, value)) end
end

BlackRecords.RECORDS = {
  read = function(_, _, ctx)
    local v, records = ctx.image:unseal("RECORDS"), {}
    for id = 0, COUNT - 1 do
      local value = min(MOST, record(v, id))
      if value > 0 and id ~= RANK and id ~= SCORE then records[id] = value end
    end
    if next(records) then ctx.services.postgame = { records = records } end
    ctx.rank, ctx.score = min(6, record(v, RANK)), min(9999, record(v, SCORE))
  end,
  write = function(_, _, ctx)
    local v = ctx.image:unseal("RECORDS")
    local records = ctx.services.postgame and ctx.services.postgame.records or {}
    local test = ctx.services.activities and ctx.services.activities.institute or { rank = 0, score = 0 }
    for id = 0, COUNT - 1 do
      local value = id == RANK and test.rank or id == SCORE and test.score or records[id] or 0
      if id == SAVES and ctx.image.fresh then value = max(1, value) end
      if min(MOST, record(v, id)) ~= value then putRecord(v, id, value) end
    end
    ctx.image:seal("RECORDS", v)
  end,
}

local function activities(ctx)
  return require("src.core.game5.activities.MusicalRecords").state(ctx.p)
end

-- Overlay 21 0x021d0db0
BlackRecords.INSTITUTE = {
  read = function(v, _, ctx)
    local state = { rank = ctx.rank, score = ctx.score }
    if v:u8(0) == 1 then
      local last = { double = v:u8(1) == 1, score = v:u16(2), party = {} }
      for i = 1, last.double and 4 or 3 do last.party[i] = v:u16(i * 4) end
      local whole = last.score <= 9999
      for _, id in ipairs(last.party) do whole = whole and id >= 1 and id <= 649 end
      if whole then state.last = last end
    end
    if state.rank > 0 or state.score > 0 or state.last then activities(ctx).institute = state end
  end,
  write = function(v, _, ctx)
    local state = ctx.services.activities and ctx.services.activities.institute
    local last = state and state.last
    if not last then
      if v:u8(0) == 1 then v:fill(0, 20) end
      return
    end
    v:put8(0, 1)
    v:put8(1, last.double and 1 or 0)
    v:put16(2, last.score)
    for i = 1, 4 do
      local id = last.party[i] or 0
      if v:u16(i * 4) ~= id then
        v:put16(i * 4, id)
        v:put16(i * 4 + 2, 0)
      end
    end
  end,
}

local PROPS, NEW_PROPS, FANS, WORN = 0x258, 0x278, 0x1E0, 0x298
local OUTFIT, EMPTY, LESSON, TURN = 0x1B0, 10, 0x29F, 2730

local function dressed(v, state, Records)
  local rows, slots, used = {}, {}, {}
  for at = OUTFIT, OUTFIT + 42, 6 do
    local slot, id, angle = v:u8(at), v:u16(at + 2), v:u16(at + 4)
    if slot <= 8 and id <= 99 and not slots[slot] and not used[id] and Records.owns(state, id) then
      slots[slot], used[id] = true, true
      if angle > 32767 then angle = angle - 65536 end
      rows[#rows + 1] = { id = id, slot = slot, angle = max(-TURN, min(TURN, angle)) }
    end
  end
  return rows
end
BlackRecords.MUSICAL = {
  read = function(v, _, ctx)
    local state, Records = activities(ctx), require("src.core.game5.activities.MusicalRecords")
    state.stagings = v:u16(0x252)
    state.wins = min(state.stagings, v:u16(0x254))
    state.musicalPoints = v:u16(0x256)
    state.score = v:u8(0x29C)
    state.worn, state.fans = {}, {}
    for i = 1, 4 do state.worn[i] = min(9, v:u8(WORN - 1 + i)) end
    for i = 0, 9 do
      local at = FANS + i * 4
      state.fans[i + 1] = { type = min(4, v:u8(at)), gift = v:u8(at + 1) ~= 0, prop = min(99, v:u16(at + 2)) }
    end
    for id = 0, 99 do if v:flag(PROPS, id) then Records.add(state, id) end end
    local new = {}
    for _, id in ipairs(state.props or {}) do if v:flag(NEW_PROPS, id) then new[#new + 1] = id end end
    state.newProps = new[1] and new or nil
    if v:u8(LESSON) ~= 0 then state.outfit = dressed(v, state, Records) end
    state.photo = require("src.save_convert.ds.BlackPhoto").read(v, ctx)
  end,
  write = function(v, _, ctx)
    local state, Records = activities(ctx), require("src.core.game5.activities.MusicalRecords")
    v:put16(0x252, state.stagings or 0)
    v:put16(0x254, state.wins or 0)
    v:put16(0x256, state.musicalPoints or 0)
    v:put8(0x29C, state.score or 0)
    for i = 1, 4 do v:put8(WORN - 1 + i, state.worn and state.worn[i] or 0) end
    for i = 0, 9 do
      local fan = Records.fan(state, i)
      v:put8(FANS + i * 4, fan.type)
      v:put8(FANS + i * 4 + 1, fan.gift and 1 or 0)
      v:put16(FANS + i * 4 + 2, fan.prop)
    end
    require("src.save_convert.ds.BlackPhoto").write(v, state.photo, ctx)
    local known = state.outfit or state.newProps
    for id = 0, 99 do
      local own = Records.owns(state, id)
      if own and known then v:putFlag(NEW_PROPS, id, Records.isNew(state, id))
      elseif own and not v:flag(PROPS, id) then v:putFlag(NEW_PROPS, id, true) end
      v:putFlag(PROPS, id, own)
    end
    if not state.outfit then return end
    if v:u8(LESSON) == 0 then v:put8(LESSON, 1) end
    for i = 1, 8 do
      local at, row = OUTFIT + (i - 1) * 6, state.outfit[i]
      if row then
        v:put8(at, row.slot)
        v:put16(at + 2, row.id)
        v:put16(at + 4, row.angle % 65536)
      elseif v:u8(at) <= 8 then
        v:put8(at, EMPTY)
      end
    end
  end,
}

-- ARM9 0x0200edec
local HELP = 0x84
BlackRecords.BLOCK68 = {
  read = function(v, p)
    local marks = {}
    for mark = 0, 255 do if v:flag(HELP, mark) then marks[#marks + 1] = mark end end
    p.help = marks[1] and marks or nil
  end,
  write = function(v, p)
    local read = {}
    for _, mark in ipairs(p.help or {}) do read[mark] = true end
    for mark = 0, 255 do v:putFlag(HELP, mark, read[mark]) end
  end,
}

-- Best runs by train, and the bit that opens each super train.
local TRAINS = { [67] = 0x1A, [69] = 0x1C, [71] = 0x1E, [73] = 0x22, [68] = 0x24, [70] = 0x26, [72] = 0x28 }
local SUPERS = { [68] = { 67, 4 }, [70] = { 69, 5 }, [72] = { 71, 6 } }
BlackRecords.SUBWAY = {
  read = function(v, _, ctx)
    local state = activities(ctx)
    state.points = min(9999, v:u16(0))
    for train, at in pairs(TRAINS) do
      local best = SUPERS[train] and v:u16(at) or min(train == 73 and 7 or 21, v:u16(at))
      if best > 0 then state.best[train] = best end
    end
    for train, row in pairs(SUPERS) do
      if v:flag(4, row[2]) or state.best[train] then state.best[row[1]] = 21 end
    end
    if v:flag(4, 10) then state.met = true end
    local rank = v:u8(3)
    if rank > 1 and rank <= 10 then state.wifi = { rank = rank } end
  end,
  write = function(v, _, ctx)
    local state = activities(ctx)
    v:put16(0, state.points)
    for train, at in pairs(TRAINS) do
      local best, most = state.best[train] or 0, SUPERS[train] and 65535 or train == 73 and 7 or 21
      if min(most, v:u16(at)) ~= best then v:put16(at, best) end
    end
    for train, row in pairs(SUPERS) do
      local open = state.best[row[1]] == 21
      if v:flag(4, row[2]) ~= open then v:putFlag(4, row[2], open) end
      if not open then v:put16(TRAINS[train], 0) end
    end
    v:putFlag(4, 10, state.met == true)
    v:put8(3, state.wifi and state.wifi.rank or 1)
  end,
}

local ROAMING, NOWHERE, KINDS = 1, 16, { 642, 641 }
BlackRecords.ROAMERS = {
  read = function(v, p, ctx)
    local steps = v:u8(0x31)
    p.repelSteps = steps >= 1 and steps <= 250 and steps or nil
    ctx.services.outbreak = v:u8(0x30) <= 16 and v:u8(0x30) or nil
    local list, any = {}, false
    for i = 0, 1 do
      local at, state = 4 + i * 0x14, min(3, v:u8(0x2E + i))
      local entry = { state = state }
      if state == ROAMING then
        local mon = ctx.data:mon(KINDS[i + 1], 40, nil, nil, v:u32(at + 8))
        local ivs = v:u32(at + 4)
        for k = 1, 6 do mon.ivs[k] = floor(ivs / 32 ^ (k - 1)) % 32 end
        mon.iv, mon.nature = mon.ivs[1], min(24, v:u8(at + 2))
        mon.maxHp = ctx.data:stat(mon, 1)
        mon.hp = max(1, min(mon.maxHp, v:u16(at + 0xE)))
        local ill = v:u8(at + 0x11)
        if ill >= 1 and ill <= 5 then mon.status, mon.sleepTurns = ill, ill == 2 and 1 or nil end
        entry.mon, entry.at = mon, min(NOWHERE, v:u8(0x2C + i))
      end
      any, list[i + 1] = any or state > 0, entry
    end
    if any then ctx.services.roamers = list end
  end,
  write = function(v, p, ctx)
    v:put8(0x31, p.repelSteps or 0)
    v:put8(0x30, ctx.services.outbreak or 0)
    for i = 0, 1 do
      local at, entry = 4 + i * 0x14, ctx.services.roamers and ctx.services.roamers[i + 1] or { state = 0 }
      v:put8(0x2E + i, entry.state)
      if entry.state == ROAMING then
        local mon, ivs = entry.mon, 0
        for k = 1, 6 do ivs = ivs + mon.ivs[k] * 32 ^ (k - 1) end
        v:put8(at + 2, mon.nature or 0)
        v:put32(at + 4, ivs)
        v:put32(at + 8, mon.pid)
        v:put16(at + 0xC, mon.id)
        v:put16(at + 0xE, mon.hp)
        v:put8(at + 0x10, mon.level)
        v:put8(at + 0x11, mon.status == 6 and 5 or mon.status or 0)
        v:put8(at + 0x12, 1)
        v:put8(0x2C + i, entry.at)
      else
        v:put8(at + 0x12, 0)
      end
    end
  end,
}

local PHRASE_LIMITS = { 6, 20 }
BlackRecords.PHRASES = {
  read = function(v, _, ctx)
    local all = {}
    for slot = 0, 4 do
      local words, whole = {}, true
      for i = 1, 4 do words[i] = v:u16(slot * 8 + i * 2 - 2) end
      for i = 1, 4 do
        whole = whole and (i <= 2 and words[i] <= PHRASE_LIMITS[i] or i > 2 and (words[i] == 0xFFFF or words[i] < 0x800))
      end
      if whole then all[tostring(slot)] = words end
    end
    ctx.services.phrases = all
  end,
  write = function(v, _, ctx)
    for slot, words in pairs(ctx.services.phrases or {}) do
      for i = 1, 4 do v:put16(tonumber(slot) * 8 + i * 2 - 2, words[i]) end
    end
  end,
}

-- Overlay 10 0x02171f5c: how many bits each of the 30 answers takes, one after the other.
local ANSWERS, WIDTHS = 0xD2, { 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 5 }
BlackRecords.SURVEY = {
  read = function(v, _, ctx)
    local answers, at = {}, 0
    for question, width in ipairs(WIDTHS) do
      local answer = 0
      for i = 0, width - 1 do if v:flag(ANSWERS, at + i) then answer = answer + 2 ^ i end end
      if answer > 0 then answers[tostring(question - 1)] = answer end
      at = at + width
    end
    if next(answers) then ctx.services.answers = answers end
  end,
  write = function(v, _, ctx)
    local at = 0
    for question, width in ipairs(WIDTHS) do
      local answer = ctx.services.answers and ctx.services.answers[tostring(question - 1)] or 0
      for i = 0, width - 1 do v:putFlag(ANSWERS, at + i, floor(answer / 2 ^ i) % 2 == 1) end
      at = at + width
    end
  end,
}

return BlackRecords
