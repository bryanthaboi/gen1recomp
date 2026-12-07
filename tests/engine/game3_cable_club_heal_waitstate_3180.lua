package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")

local session = {
  version = "firered",
  party = { { species = 25, hp = 3, maxHp = 30, status = "psn" } },
  bag = {},
  store = { flags = {}, vars = {} },
}
package.loaded["src.core.game3.runtime"] = {
  getSession = function() return session end,
  isActive = function() return false end,
}

local Space = require("src.core.game3.scripting.space")
local poll = function() return false end
local ctx = { mode = "native", status = "waiting", nativePoll = poll, vars = {} }
local healed = 0
local adapters = {
  nurseHeal = function(done)
    healed = healed + 1
    for _, mon in ipairs(session.party) do mon.hp = mon.maxHp; mon.status = nil end
    done()
  end,
}
Space.vm = { ctx = ctx, adapters = adapters }
Space.store = session.store

local Link = require("src.core.game3.link.init")
Link.warpToDest = function() return true end
local Union = require("src.core.game3.link.union_room")

local done = false
Union.warpForCableClubActivity(Union.COLOSSEUM_2P, Link.USING.SINGLE_BATTLE, { onDone = function() done = true end })

T.check(done, "warp ran")
T.eq(session.party[1].hp, 30, "the party is healed before a colosseum battle")
T.check(ctx.nativePoll == poll, "the attendant script's waitstate poll is left alone")
T.eq(ctx.status, "waiting", "the attendant script stays parked in waitstate")
T.eq(healed, 0, "the heal does not go through the nurse adapter that re-ticks the VM")
T.finish("game3_cable_club_heal_waitstate_3180")
