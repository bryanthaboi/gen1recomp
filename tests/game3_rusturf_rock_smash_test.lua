local T = require("tests.harness")
local GameVersion = require("src.core.GameVersion")
local Flags = require("src.core.game3.scripting.flags")
local Objects = require("src.core.game3.objects")
local Field = require("src.core.game3.field")

local session = { version = "emerald" }
GameVersion.set(session.version)
package.loaded["src.core.game3.runtime"] = { getSession = function() return session end }
local Vm = require("src.core.game3.scripting.vm")
local em = Flags.forVersion(session.version)
local tunnel = "EM_RUSTURF_TUNNEL"
local state = em.VAR_IDS.VAR_RUSTURF_TUNNEL_STATE
local opened = em.IDS.FLAG_RUSTURF_TUNNEL_OPENED
local rocks = { [2] = em.IDS.FLAG_HIDE_RUSTURF_TUNNEL_ROCK_1, [8] = em.IDS.FLAG_HIDE_RUSTURF_TUNNEL_ROCK_2 }

local showDone, breakDone, encounters
package.loaded["src.core.game3.field_move_show_mon"] = {
  start = function(_, _, done) showDone = done end,
}
Objects.startTrack = function(_, _, done) breakDone = done end
Field.tryRockSmashEncounter = function()
  T.check(not Field.isLocked(), "the ordinary encounter runs after the move unlocks")
  encounters = encounters + 1
end

local function smash(name, map, localId, initialState, isOpen, finalState, expectedEncounters)
  session.map = map
  local store = Flags.newStore()
  package.loaded["src.core.game3.scripting.space"] = { store = store, vm = Vm.new({ store = store }) }
  Flags.setVar(store, nil, state, initialState)
  Flags.setFlag(store, nil, opened, isOpen)
  local flag = map == tunnel and rocks[localId] or 0
  local target = { localId = localId, def = { flag = flag }, visible = true }
  Objects._byId = { [localId] = target }
  Objects._tracks = {}
  Field._session, Field._locks = session, {}
  showDone, breakDone, encounters = nil, nil, 0

  Field.executeFieldMove({ action = "rock_smash", target = target })
  T.check(Field.isLocked(), name .. " locks for the mon animation")
  showDone()
  T.check(Field.isLocked() and target.visible, name .. " stays locked until the break finishes")
  T.eq(Flags.getVar(store, nil, state), initialState, name .. " leaves state alone before removal")
  T.check(not Flags.getFlag(store, nil, flag), name .. " leaves the hide flag clear before removal")
  breakDone()
  T.check(target.hidden and not target.visible, name .. " removes the target")
  if flag ~= 0 then T.check(Flags.getFlag(store, nil, flag), name .. " sets the rock hide flag") end
  T.eq(Flags.getVar(store, nil, state), finalState, name .. " sets the expected tunnel state after removal")
  T.eq(encounters, expectedEncounters, name .. " takes the expected encounter branch")
  T.check(not Field.isLocked(), name .. " releases the move lock")
end

smash("rock 1", tunnel, 2, 3, false, 4, 0)
smash("rock 2", tunnel, 8, 3, false, 5, 0)
smash("opened tunnel", tunnel, 8, 6, true, 6, 1)
smash("ordinary rock", "EM_ROUTE111", 2, 3, false, 3, 1)

local Rules = require("src.core.game3.profiles.emerald_rules")
for _, row in ipairs({
  { 3, false, false, false }, { 4, false, false, true },
  { 6, true, true, true }, { 3, false, true, true },
}) do
  local stage, tunnelOpen, received, remainsHidden = unpack(row)
  local save = Flags.newStore()
  Flags.setVar(save, nil, state, stage)
  Flags.setFlag(save, nil, opened, tunnelOpen)
  Flags.setFlag(save, nil, em.IDS.FLAG_RECEIVED_HM_STRENGTH, received)
  Flags.setFlag(save, nil, rocks[2], true)
  Flags.setFlag(save, nil, rocks[8], true)
  Rules.resetStateOnContinue(save)
  T.eq(Flags.getFlag(save, nil, rocks[2]), remainsHidden, "continue shows rock 1 only for a stranded save")
  T.eq(Flags.getFlag(save, nil, rocks[8]), remainsHidden, "continue shows rock 2 only for a stranded save")
  T.eq(Flags.getVar(save, nil, state), stage, "continue preserves tunnel progress")
end

T.finish("game3_rusturf_rock_smash_test")
