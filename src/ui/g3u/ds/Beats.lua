local Beats = {}
Beats.__index = Beats

local function set(names)
  local out = {}
  for name in names:gmatch("%S+") do out["STRINGID_" .. name] = true end
  return out
end

local CONTROL = { ready = true, prompt = true, waiting = true, over = true, ["end"] = true }
local QUIET = { status = true, hp = true, anim = true, stage = true }

Beats.SILENT = set("SWITCHINMON INTROMSG INTROSENDOUT RETURNMON BATTLEEND EMPTYSTRING4")

local OWN_HP = set([[ITHURTCONFUSION PKMNABSORBEDNUTRIENTS PKMNBUFFETEDBYSANDSTORM PKMNPELTEDBYHAIL PKMNCRASHED
  PKMNHURTBY PKMNHURTBYBURN PKMNHURTBYPOISON PKMNLOCKEDINNIGHTMARE PKMNAFFLICTEDBYCURSE PKMNTOOKFOE
  PKMNPERISHCOUNTFELL]])
local LATE = set("CRITICALHIT SUPEREFFECTIVE NOTVERYEFFECTIVE")
local DOLL = set("SUBSTITUTEDAMAGED PKMNSUBSTITUTEFADED")

function Beats.new() return setmetatable({ queue = {}, at = 1 }, Beats) end

function Beats:push(events)
  for _, ev in ipairs(events or {}) do self.queue[#self.queue + 1] = ev end
end

function Beats:pending() return self.at <= #self.queue end

local function pop(self)
  local ev = self.queue[self.at]
  self.at = self.at + 1
  return ev
end

local function past(self, kinds)
  local i = self.at
  while self.queue[i] and kinds[self.queue[i].kind] do i = i + 1 end
  return self.queue[i], i
end

local ANIM = { anim = true }

local function blow(self, target)
  local ev, at = past(self, ANIM)
  if ev and ev.kind == "hp" and ev.hit and ev.side == target then
    self.at = at + 1
    return { hp = ev.to, from = ev.from, dealt = ev.from - ev.to }
  end
  for i = self.at, #self.queue do
    local after = self.queue[i]
    if after.kind == "msg" and DOLL[after.id] then
      return { shielded = true, dealt = 1 }
    elseif not ANIM[after.kind] and not (after.kind == "msg" and LATE[after.id]) then
      return nil
    end
  end
end

local function strike(self, user, target, move, turn)
  local out = { kind = "strike", user = user, target = target, move = move, turn = turn or 0, blows = {} }
  out.blows[1] = target ~= user and blow(self, target) or nil
  while out.blows[1] do
    local ev = self.queue[self.at]
    if not (ev and ev.kind == "move" and ev.moveId == move and ev.user == user and (ev.turn or 0) > 0) then break end
    local kept = self.at
    self.at = kept + 1
    local more = blow(self, target)
    if not more then
      self.at = kept
      break
    end
    out.blows[#out.blows + 1] = more
  end
  self.mover = user
  return out
end

local function struck(self, user, move)
  local ev, at = past(self, ANIM)
  if not ev then return nil end
  if ev.kind == "move" then
    self.at = at + 1
    return strike(self, ev.user, ev.target or 1 - ev.user, ev.moveId, ev.turn)
  end
  if ev.kind == "hp" and ev.hit then return strike(self, user, ev.side, move) end
end

local function claim(self)
  local out = {}
  while true do
    local ev, at = past(self, ANIM)
    if not (ev and ev.kind == "hp") then return out end
    out[#out + 1], self.at = ev, at + 1
  end
end

local function say(self, ev, before)
  local fill = ev.fill or {}
  local out = { kind = "say", id = ev.id, fill = fill, before = before or {}, hp = {}, mover = self.mover }
  if OWN_HP[ev.id] then
    out.hp = claim(self)
  elseif ev.id == "STRINGID_PKMNTOOKATTACK" then
    out.strike = struck(self, 1 - fill.def.side, fill.buff1.move)
  elseif ev.id == "STRINGID_PKMNWISHCAMETRUE" then
    local after = past(self, ANIM)
    out.about = after and (after.side or after.fill and after.fill.def and after.fill.def.side)
  end
  return out
end

function Beats:next()
  local before = {}
  while true do
    local ev = self.queue[self.at]
    if not ev then break end
    local kind = ev.kind
    if QUIET[kind] and not (kind == "hp" and ev.hit) then
      before[#before + 1] = pop(self)
    elseif kind == "msg" and Beats.SILENT[ev.id] then
      pop(self)
    elseif kind == "msg" and ev.id ~= "STRINGID_USEDMOVE" then
      return say(self, pop(self), before)
    elseif #before > 0 then
      break
    elseif kind == "msg" then
      pop(self)
      local user, move = ev.fill.atk.side, ev.fill.currentMove.move
      self.mover, self.move = user, move
      local after = self.queue[self.at]
      local out = { kind = "used", user = user, move = move }
      if after and (after.kind == "move" or after.kind == "hp" and after.hit) then
        out.strike = struck(self, user, move)
      end
      return out
    elseif kind == "move" or kind == "hp" then
      return struck(self, self.mover or 1 - (ev.side or 0), self.move)
    else
      pop(self)
      if CONTROL[kind] then return { kind = kind, ev = ev } end
      if kind == "sendout" then
        local after = self.queue[self.at]
        local dragged = after and after.kind == "msg" and after.id == "STRINGID_PKMNWASDRAGGEDOUT"
        if dragged then pop(self) end
        return { kind = kind, side = ev.side, index = ev.index, reason = ev.reason, dragged = dragged or nil }
      end
      return ev
    end
  end
  if #before > 0 then return { kind = "quiet", before = before } end
end

return Beats
