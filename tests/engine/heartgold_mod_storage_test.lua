-- #2595: Real mod.storage persistence across a HeartGold save and cold restart.
-- Loads a sandboxed mod through the real Loader (using mod.storage with
-- mod.game on a real Game4 instance whose Game4:save stays callable), verifies
-- cold Continue, independent slots, failed/abandoned same-slot replacement,
-- non-minting title browsing, vanilla-Continue save.writing compatibility, and
-- a legacy Gen 1 Red control. Public HeartGold mod targeting remains closed.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness").suite("HeartGold mod storage")
local Session = require("tests.support.heartgold_session")

local MOD_ID = "hg_storage_probe"
local MOD_MANIFEST = ('{"id":"%s","name":"HG Storage Probe","version":"1.0.0",'
  .. '"api":2,"games":["all"],"entry":"main.lua"}'):format(MOD_ID)
local MOD_MAIN = [[
local mod = ...
local out = mod.exports

function out.game() return mod.game end
function out.context() return mod.storage:context(mod.game) end
function out.selected() return mod.storage:selected(mod.game) end
function out.read(key) return mod.storage:read(mod.game, key or "counter") end
function out.write(value, key) return mod.storage:write(mod.game, key or "counter", value) end
function out.readBytes(key) return mod.storage:readBytes(mod.game, key or "blob") end
function out.writeBytes(bytes, key) return mod.storage:writeBytes(mod.game, key or "blob", bytes) end

out.writeOnSave = nil
out.saveWrites = 0
mod.events:on("save.writing", function()
  if out.writeOnSave ~= nil then
    local ok, code = mod.storage:write(mod.game, "counter", { n = out.writeOnSave })
    out.lastSaveWriteOk = ok
    out.lastSaveWriteCode = code
    out.saveWrites = out.saveWrites + 1
  end
end)
]]

local API3_ID = "hg_storage_api3"
local API3_MANIFEST = ('{"id":"%s","name":"HG Storage API3","version":"1.0.0",'
  .. '"api":3,"games":["all"],"entry":"main.lua"}'):format(API3_ID)
local API3_MAIN = [[
local mod = ...
local out = mod.exports
function out.read(key) return mod.storage:read(mod.game, key or "counter") end
function out.write(value, key) return mod.storage:write(mod.game, key or "counter", value) end
function out.selected() return mod.storage:selected(mod.game) end
]]

local function copyTable(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, val in pairs(v) do out[copyTable(k, seen)] = copyTable(val, seen) end
  return out
end

local function pcallMod(label, fn, ...)
  local res = { pcall(fn, ...) }
  if not res[1] then
    T.check(false, label .. " threw: " .. tostring(res[2]))
    return false, nil
  end
  return true, res
end

local function bootCold(diskFiles, withApi3)
  local files = copyTable(diskFiles or {})
  files["mods/" .. MOD_ID .. "/manifest.json"] = MOD_MANIFEST
  files["mods/" .. MOD_ID .. "/main.lua"] = MOD_MAIN
  if withApi3 then
    files["mods/" .. API3_ID .. "/manifest.json"] = API3_MANIFEST
    files["mods/" .. API3_ID .. "/main.lua"] = API3_MAIN
  end

  local c = Session.start({ initialFiles = files })
  local ModTargets = require("src.mods.ModTargets")
  T.check(ModTargets.eligible("heartgold") == false,
    "public HeartGold mod targeting remains closed")

  local g = c.play("heartgold")
  T.eq(type(g.save), "function", "Game4:save remains callable (not a table surrogate)")
  T.eq(g.mods, nil, "ordinary HeartGold boot does not mount a public mod loader")

  local Loader = require("src.mods.Loader")
  local Title = require("src.core.game4.Title")
  local Actors = require("src.core.game4.Actors")
  local Encoder = require("src.core.SaveSerializer")

  -- Run the real Loader first with public ModTargets untouched: HeartGold stays gated off.
  local loader = Loader.new({ fs = c.fs, generation = 4, version = "heartgold" })
  loader.game = g
  T.eq(loader:load({}), true, "gated HeartGold loader finishes without errors")
  T.eq(#loader.loaded, 0, "public HeartGold gate loads zero mods")
  local modEntry = assert(loader.mods[MOD_ID], "Loader discovered sandboxed probe mod")
  T.eq(modEntry.state, "wrong_generation", "public HeartGold gate skips probe as wrong_generation")

  -- Mount the discovered mod through the real sandboxed Loader:_loadMod seam
  -- strictly inside this isolated test instance (no public activation).
  loader:_loadMod(modEntry)
  local probe = assert(loader.exports[MOD_ID], "sandboxed mod published exports")
  local api3
  if withApi3 then
    local mod3 = assert(loader.mods[API3_ID], "Loader discovered API 3 probe mod")
    T.eq(mod3.state, "wrong_generation", "public HeartGold gate skips API 3 probe")
    loader:_loadMod(mod3)
    api3 = assert(loader.exports[API3_ID], "sandboxed API 3 mod published exports")
  end

  g.mods = loader
  g.modStatus = { loaded = { { id = MOD_ID, version = "1.0.0", api = 2 } } }
  T.eq(probe.game(), g, "mod.game resolves to the live Game4 instance")

  -- Re-open the active slot with loader attached so State.close records defaults,
  -- increments titleRevision, and matches a live title screen.
  local preview = g:openSlot()
  g.title = Title.new(g, preview)
  if preview then g.title.mode = "menu" end

  local function readOptions()
    local raw = c.files["options.lua"]
    return raw and Encoder.decode(raw) or nil
  end

  local function mappedId(slot)
    local opts = readOptions()
    local byVer = opts and opts.playthroughIds and opts.playthroughIds.heartgold
    return byVer and byVer[slot or c.SaveData.activeSlot("heartgold")] or nil
  end

  local function snapshot()
    local out = copyTable(c.files)
    -- Strip ephemeral test mod sources so each cold restart injects them fresh.
    for path in pairs(out) do
      if path:sub(1, 5) == "mods/" then out[path] = nil end
    end
    return out
  end

  return {
    c = c,
    g = g,
    loader = loader,
    probe = probe,
    api3 = api3,
    SaveData = c.SaveData,
    Title = Title,
    Actors = Actors,
    Encoder = Encoder,
    readOptions = readOptions,
    mappedId = mappedId,
    snapshot = snapshot,
    newGame = function(name)
      g.title = nil
      g:newGame(Actors.male, name)
    end,
    continueGame = function()
      T.eq(g.title and g.title.mode, "menu", "title is on the Continue menu")
      g.title.index = 1
      g.title:action(g, "z")
      T.eq(g.title, nil, "Continue left the title screen")
    end,
    returnToTitle = function()
      local p = g:openSlot()
      g.title = Title.new(g, p)
      if p then g.title.mode = "menu" end
    end,
  }
end

-- Seed an empty registered slot1 in memory (matches normal slot registry startup).
local disk, slot1, pid1
do
  local init = Session.start({ initialFiles = {} })
  slot1 = assert(init.SaveData.createSlot("heartgold"))
  assert(init.SaveData.setActiveSlot("heartgold", slot1))
  disk = copyTable(init.files)
end

-- ------- 1. Saved counter survives cold Continue (and title selected()) via real Loader + mod.game
do
  local s = bootCold(disk, true)
  T.eq(s.SaveData.activeSlot("heartgold"), slot1, "cold boot starts on registered slot1")

  -- Title before any save: active storage unavailable; selected reports no durable state.
  local okCtx, ctxRes = pcallMod("title context before save", s.probe.context)
  if okCtx then
    T.eq(ctxRes[2], nil, "title before save has no active storage context")
    T.eq(ctxRes[3], "not_in_playthrough", "title before save reports not_in_playthrough")
  end
  local okSel0, sel0Res = pcallMod("title selected before save", s.probe.selected)
  if okSel0 then
    T.eq(sel0Res[2], nil, "empty slot has no selected playthrough")
    T.eq(sel0Res[3], "no_selected_playthrough", "empty slot reports no_selected_playthrough")
  end
  T.eq(s.mappedId(slot1), nil, "checking empty title mints no playthroughId")

  -- Start New Game on real Game4, write counter + bytes through sandboxed mod.storage(mod.game).
  s.newGame("GOLD")
  T.check(s.g.adopted ~= nil and s.g.adopted.player == s.g.player, "New Game adopted active player")
  T.eq(type(s.g.save), "function", "Game4:save stays a method after New Game")
  pid1 = s.g.player.meta and s.g.player.meta.playthroughId
  T.check(type(pid1) == "string" and pid1 ~= "", "New Game minted in-memory playthroughId")

  local okSelPlay, selPlayRes = pcallMod("selected during play", s.probe.selected)
  if okSelPlay then
    T.eq(selPlayRes[2], nil, "selected() refused during active gameplay")
    T.eq(selPlayRes[3], "not_at_title", "selected() reports not_at_title during gameplay")
  end

  local okActiveCtx, activeCtxRes = pcallMod("active context", s.probe.context)
  if okActiveCtx then
    local ctx = activeCtxRes[2]
    T.check(type(ctx) == "table", "active HeartGold playthrough exposes storage context")
    if type(ctx) == "table" then
      T.eq(ctx.gameVersion, "heartgold", "context reports heartgold gameVersion")
      T.eq(ctx.playthroughId, pid1, "context matches adopted playthroughId")
    end
  end

  local okW, wRes = pcallMod("write counter=9", s.probe.write, { n = 9 })
  if okW then T.eq(wRes[2], true, "sandboxed mod.storage:write persists counter on real Game4") end
  local okWB, wbRes = pcallMod("writeBytes", s.probe.writeBytes, "HG\0\255")
  if okWB then T.eq(wbRes[2], true, "sandboxed mod.storage:writeBytes persists opaque bytes on real Game4") end

  -- Namespace isolation: second API 3 mod loaded by the same Loader has its own isolated bucket.
  local okIso, isoRes = pcallMod("api3 isolated read", s.api3.read)
  if okIso then
    T.eq(isoRes[2], nil, "another mod cannot read probe's HeartGold storage bucket")
    T.eq(isoRes[3], "not_found", "another mod sees not_found in its own namespace")
  end
  local okA3W, a3WRes = pcallMod("api3 write counter=303", s.api3.write, { n = 303 })
  if okA3W then T.eq(a3WRes[2], true, "API 3 mod writes to its own HeartGold bucket via mod.game") end

  local okR, rRes = pcallMod("read counter=9", s.probe.read)
  if okR then T.same(rRes[2], { n = 9 }, "in-session read returns counter=9 unaffected by API 3 mod") end

  T.eq(s.g:save(), true, "real Game4:save succeeds")
  T.eq(s.mappedId(slot1), pid1, "first save records slot1 playthroughId in options")
  disk = s.snapshot()

  -- Cold restart: brand-new Session, Game4, Loader, sandboxed mod, and Storage over persisted bytes.
  local cold = bootCold(disk, true)
  T.eq(cold.g.adopted, nil, "cold restart at title has no adopted adventure")

  local okTitleRead, titleReadRes = pcallMod("cold title active read", cold.probe.read)
  if okTitleRead then
    T.eq(titleReadRes[2], nil, "active read refused on cold title")
    T.eq(titleReadRes[3], "not_in_playthrough", "active read reports not_in_playthrough on title")
  end

  local staleSel
  local okTitleSel, titleSelRes = pcallMod("cold title selected", cold.probe.selected)
  if okTitleSel then
    staleSel = titleSelRes[2]
    T.check(type(staleSel) == "table", "cold title selected() resolves saved HeartGold slot: " .. tostring(titleSelRes[3]))
    if type(staleSel) == "table" then
      local sctx = staleSel:context()
      T.eq(sctx.gameVersion, "heartgold", "selected context gameVersion is heartgold")
      T.eq(sctx.playthroughId, pid1, "selected context playthroughId matches slot1")
      T.check(type(sctx.normalSavedAt) == "number", "selected context exposes normalSavedAt")
      T.same(staleSel:read("counter"), { n = 9 }, "cold title selected() reads saved counter=9")
      T.eq(staleSel:readBytes("blob"), "HG\0\255", "cold title selected() reads saved bytes")
    end
  end

  local okA3Sel, a3SelRes = pcallMod("api3 cold title selected", cold.api3.selected)
  if okA3Sel and type(a3SelRes[2]) == "table" then
    T.same(a3SelRes[2]:read("counter"), { n = 303 }, "API 3 mod cold title selected() reads its own counter=303")
  else
    T.check(false, "API 3 mod cold title selected() resolves")
  end

  cold.continueGame()
  T.eq(type(cold.g.save), "function", "Game4:save remains callable after cold Continue")
  T.eq(cold.g.player.meta.playthroughId, pid1, "cold Continue preserves durable playthroughId")

  -- A title selected() handle captured before Continue must stop working once play begins.
  if type(staleSel) == "table" then
    local staleW, staleCode = staleSel:write("counter", { n = 999 })
    T.check(staleW == false and staleCode == "not_in_playthrough",
      "stale title selected() handle cannot write once Continue opens the adventure")
  end

  local okContR, contRRes = pcallMod("cold Continue read counter", cold.probe.read)
  if okContR then T.same(contRRes[2], { n = 9 }, "saved counter=9 survives cold Continue") end
  local okContRB, contRBRes = pcallMod("cold Continue readBytes", cold.probe.readBytes)
  if okContRB then T.eq(contRBRes[2], "HG\0\255", "saved bytes survive cold Continue") end
  local okA3Cont, a3ContRes = pcallMod("api3 cold Continue read", cold.api3.read)
  if okA3Cont then T.same(a3ContRes[2], { n = 303 }, "API 3 mod counter=303 survives cold Continue") end

  local okW10, w10Res = pcallMod("update counter=10", cold.probe.write, { n = 10 })
  if okW10 then T.eq(w10Res[2], true, "counter updated to 10 after Continue") end
  T.eq(cold.g:save(), true, "second save succeeds")
  disk = cold.snapshot()

  -- In-process return to title leaves g.player populated, but g.adopted becomes nil.
  cold.returnToTitle()
  T.check(cold.g.player ~= nil and cold.g.adopted == nil,
    "in-process return to title clears adoption even while g.player reference exists")
  local okRetRead, retReadRes = pcallMod("in-process title active read", cold.probe.read)
  if okRetRead then
    T.eq(retReadRes[2], nil, "stale g.player cannot be read after returning to title")
    T.eq(retReadRes[3], "not_in_playthrough", "in-process title read reports not_in_playthrough")
  end
  local okRetSel, retSelRes = pcallMod("in-process title selected", cold.probe.selected)
  if okRetSel and type(retSelRes[2]) == "table" then
    T.same(retSelRes[2]:read("counter"), { n = 10 }, "in-process title selected() reads updated counter=10")
  else
    T.check(false, "in-process title selected() resolves saved slot")
  end
end

-- ------- 2. Two slots side by side stay independent (including Title CHANGE SAVE SLOT)
local slot2, pid2
do
  local s = bootCold(disk)
  slot2 = s.SaveData.createSlot("heartgold")
  T.neq(slot2, slot1, "created distinct second HeartGold slot")
  s.SaveData.setActiveSlot("heartgold", slot2)
  disk = s.snapshot()

  local s2 = bootCold(disk)
  T.eq(s2.SaveData.activeSlot("heartgold"), slot2, "cold boot opens slot2")
  local okSelEmpty, selEmptyRes = pcallMod("slot2 empty selected", s2.probe.selected)
  if okSelEmpty then
    T.eq(selEmptyRes[2], nil, "fresh slot2 has no selected playthrough")
    T.eq(selEmptyRes[3], "no_selected_playthrough", "fresh slot2 reports no_selected_playthrough")
  end
  T.eq(s2.mappedId(slot2), nil, "browsing empty slot2 mints no playthroughId")

  s2.newGame("LYRA")
  pid2 = s2.g.player.meta and s2.g.player.meta.playthroughId
  T.check(type(pid2) == "string" and pid2 ~= "" and pid2 ~= pid1,
    "slot2 New Game gets its own playthroughId")

  local okBleed, bleedRes = pcallMod("slot2 read before write", s2.probe.read)
  if okBleed then
    T.eq(bleedRes[2], nil, "slot2 cannot see slot1 counter")
    T.eq(bleedRes[3], "not_found", "slot2 empty key reports not_found")
  end

  local okW77, w77Res = pcallMod("slot2 write counter=77", s2.probe.write, { n = 77 })
  if okW77 then T.eq(w77Res[2], true, "slot2 writes its own counter=77") end
  T.eq(s2.g:save(), true, "slot2 saves cleanly")
  disk = s2.snapshot()

  -- Cold restart on slot2 reads 77; Title CHANGE SAVE SLOT switches to slot1 and reads 10.
  local verify = bootCold(disk)
  local slot2Sel
  local okSel2, sel2Res = pcallMod("slot2 cold selected", verify.probe.selected)
  if okSel2 and type(sel2Res[2]) == "table" then
    slot2Sel = sel2Res[2]
    T.eq(slot2Sel:context().playthroughId, pid2, "slot2 cold title points to pid2")
    T.same(slot2Sel:read("counter"), { n = 77 }, "slot2 cold title reads counter=77")
  else
    T.check(false, "slot2 cold title selected() resolves")
  end

  T.eq(verify.g.nextSlot, slot1, "slot2 title offers slot1 via CHANGE SAVE SLOT")
  verify.g.title.index = 4
  verify.g.title:action(verify.g, "z")
  T.eq(verify.SaveData.activeSlot("heartgold"), slot1, "CHANGE SAVE SLOT switched to slot1")

  if type(slot2Sel) == "table" then
    local oldSlotW, oldSlotCode = slot2Sel:write("counter", { n = 555 })
    T.check(oldSlotW == false and oldSlotCode == "not_in_playthrough",
      "prior slot selected() handle cannot write after CHANGE SAVE SLOT")
  end

  local okSel1, sel1Res = pcallMod("slot1 selected after switch", verify.probe.selected)
  if okSel1 and type(sel1Res[2]) == "table" then
    T.eq(sel1Res[2]:context().playthroughId, pid1, "slot1 title points to pid1")
    T.same(sel1Res[2]:read("counter"), { n = 10 }, "slot1 counter=10 unaffected by slot2")
  else
    T.check(false, "slot1 selected() resolves after CHANGE SAVE SLOT")
  end

  verify.continueGame()
  local okCont1, cont1Res = pcallMod("slot1 Continue after slot2", verify.probe.read)
  if okCont1 then T.same(cont1Res[2], { n = 10 }, "slot1 Continue still reads counter=10") end
  disk = verify.snapshot()
end

-- ------- 3. Abandoned and failed same-slot replacements cannot change prior selected counter
do
  -- 3a. Abandoned New Game writes counter=42 without saving -> slot1 stays 10/pid1.
  local ab = bootCold(disk)
  T.eq(ab.SaveData.activeSlot("heartgold"), slot1, "starting replacement check on slot1")
  ab.newGame("TEMP")
  T.neq(ab.g.player.meta.playthroughId, pid1, "abandoned New Game uses fresh identity")
  local okAbW, abWRes = pcallMod("abandoned write counter=42", ab.probe.write, { n = 42 })
  if okAbW then T.eq(abWRes[2], true, "abandoned New Game writes to its own bucket") end
  T.eq(ab.mappedId(slot1), pid1, "unsaved New Game does not overwrite slot1 durable mapping")

  local checkAb = bootCold(ab.snapshot())
  local okCheckAbSel, checkAbSelRes = pcallMod("selected after abandoned NG", checkAb.probe.selected)
  if okCheckAbSel and type(checkAbSelRes[2]) == "table" then
    T.eq(checkAbSelRes[2]:context().playthroughId, pid1, "selected() stays pid1 after abandoned New Game")
    T.same(checkAbSelRes[2]:read("counter"), { n = 10 }, "selected counter stays 10 after abandoned New Game")
  else
    T.check(false, "selected() resolves slot1 after abandoned New Game")
  end
  checkAb.continueGame()
  local okCheckAbR, checkAbRRes = pcallMod("Continue after abandoned NG", checkAb.probe.read)
  if okCheckAbR then T.same(checkAbRRes[2], { n = 10 }, "Continue counter stays 10 after abandoned New Game") end

  -- 3b. Failed first save (disk full on slot1 write) after writing counter=99 -> slot1 stays 10/pid1.
  local fl = bootCold(disk)
  fl.newGame("FAIL")
  T.neq(fl.g.player.meta.playthroughId, pid1, "failing replacement uses fresh identity")
  local okFlW, flWRes = pcallMod("failed replacement write counter=99", fl.probe.write, { n = 99 })
  if okFlW then T.eq(flWRes[2], true, "failing replacement writes counter=99 to its own bucket") end

  local savePath = fl.SaveData.saveFilename("heartgold")
  local origWrite = fl.c.fs.write
  fl.c.fs.write = function(path, body)
    if path:find(savePath, 1, true) then return false, "disk full" end
    return origWrite(path, body)
  end
  T.eq(fl.g:save(), false, "disk-full first save fails cleanly")
  fl.c.fs.write = origWrite
  T.eq(fl.mappedId(slot1), pid1, "failed first save preserves slot1 durable mapping")

  fl.returnToTitle()
  local okFlInSel, flInSelRes = pcallMod("in-process selected after failed save", fl.probe.selected)
  if okFlInSel and type(flInSelRes[2]) == "table" then
    T.eq(flInSelRes[2]:context().playthroughId, pid1, "in-process title selected stays pid1 after failed save")
    T.same(flInSelRes[2]:read("counter"), { n = 10 }, "in-process title selected stays counter=10 after failed save")
  else
    T.check(false, "in-process title selected() resolves after failed save")
  end

  local checkFl = bootCold(fl.snapshot())
  local okCheckFlSel, checkFlSelRes = pcallMod("cold selected after failed save", checkFl.probe.selected)
  if okCheckFlSel and type(checkFlSelRes[2]) == "table" then
    T.eq(checkFlSelRes[2]:context().playthroughId, pid1, "cold title selected stays pid1 after failed save")
    T.same(checkFlSelRes[2]:read("counter"), { n = 10 }, "cold title selected stays counter=10 after failed save")
  else
    T.check(false, "cold title selected() resolves after failed save")
  end
  checkFl.continueGame()
  T.eq(checkFl.g.player.meta.playthroughId, pid1, "cold Continue stays pid1 after failed save")
  local okCheckFlR, checkFlRRes = pcallMod("cold Continue after failed save", checkFl.probe.read)
  if okCheckFlR then T.same(checkFlRRes[2], { n = 10 }, "cold Continue stays counter=10 after failed save") end
end

-- ------- 4. Title browsing does not mint a new identity (+ vanilla Continue save.writing works)
do
  local br = bootCold(disk)
  local slot3 = br.SaveData.createSlot("heartgold")
  local slot4 = br.SaveData.createSlot("heartgold")
  -- Seed slot4 with a plain vanilla HeartGold save (no mods, no playthroughId).
  br.SaveData.setActiveSlot("heartgold", slot4)
  local Profile = require("src.core.game4.Profile")
  local vanilla = Profile.new(br.Actors.male, "PLAIN")
  Profile.prepare(vanilla)
  T.eq(br.SaveData.save(vanilla), true, "seeded plain vanilla HeartGold save in slot4")
  br.SaveData.setActiveSlot("heartgold", slot3)
  local browseDisk = br.snapshot()

  -- Browse empty slot3.
  local s3 = bootCold(browseDisk)
  local optionsBefore = s3.c.files["options.lua"]
  local idsBefore = copyTable(s3.readOptions().playthroughIds)
  T.eq(idsBefore.heartgold[slot3], nil, "fresh slot3 starts with no playthroughId")
  T.eq(idsBefore.heartgold[slot4], nil, "vanilla slot4 starts with no playthroughId")

  s3.returnToTitle()
  local okS3Sel, s3SelRes = pcallMod("browse empty slot3 selected", s3.probe.selected)
  if okS3Sel then
    T.eq(s3SelRes[2], nil, "empty slot3 selected() returns nil")
    T.eq(s3SelRes[3], "no_selected_playthrough", "empty slot3 reports no_selected_playthrough")
  end
  local okS3Ctx, s3CtxRes = pcallMod("browse empty slot3 context", s3.probe.context)
  if okS3Ctx then T.eq(s3CtxRes[2], nil, "empty slot3 has no active context") end
  local okS3W, s3WRes = pcallMod("browse empty slot3 write", s3.probe.write, { n = 1 })
  if okS3W then
    T.eq(s3WRes[2], false, "writing from title fails cleanly")
    T.eq(s3WRes[3], "not_in_playthrough", "writing from title reports not_in_playthrough")
  end
  T.eq(s3.c.files["options.lua"], optionsBefore,
    "title browsing and storage checks on empty slot write zero bytes to options.lua")
  T.same(s3.readOptions().playthroughIds, idsBefore,
    "title checks on empty slot mint no playthroughId")

  -- Browse slot1 -> cancel replace -> slot2 -> vanilla slot4 via real Title CHANGE SAVE SLOT.
  s3.SaveData.setActiveSlot("heartgold", slot1)
  s3.returnToTitle()
  local okSw1, sw1Res = pcallMod("browse to slot1 selected", s3.probe.selected)
  if okSw1 and type(sw1Res[2]) == "table" then
    T.same(sw1Res[2]:read("counter"), { n = 10 }, "browsing onto slot1 reads counter=10")
  else
    T.check(false, "browsing onto slot1 resolves selected()")
  end
  s3.g.title:action(s3.g, "down")
  s3.g.title:action(s3.g, "z")
  T.eq(s3.g.title.mode, "replace", "entered New Game replacement confirmation")
  s3.g.title:action(s3.g, "x")
  T.eq(s3.g.title.mode, "menu", "cancelled replacement back to menu")

  s3.g.title.index = 4
  s3.g.title:action(s3.g, "z")
  T.eq(s3.SaveData.activeSlot("heartgold"), slot2, "CHANGE SAVE SLOT moved to slot2")
  local okSw2, sw2Res = pcallMod("browse to slot2 selected", s3.probe.selected)
  if okSw2 and type(sw2Res[2]) == "table" then
    T.same(sw2Res[2]:read("counter"), { n = 77 }, "browsing onto slot2 reads counter=77")
  else
    T.check(false, "browsing onto slot2 resolves selected()")
  end

  s3.g.title.index = 4
  s3.g.title:action(s3.g, "z")
  T.eq(s3.SaveData.activeSlot("heartgold"), slot4, "CHANGE SAVE SLOT moved to vanilla slot4")
  local okSw4, sw4Res = pcallMod("browse to vanilla slot4 selected", s3.probe.selected)
  if okSw4 then
    T.eq(sw4Res[2], nil, "vanilla slot4 without mod identity returns nil selected()")
    T.eq(sw4Res[3], "no_selected_playthrough", "vanilla slot4 reports no_selected_playthrough")
  end
  T.same(s3.readOptions().playthroughIds, idsBefore,
    "browsing across occupied, vanilla, and empty slots mints zero new playthroughIds")

  -- Continuing the vanilla save assigns its identity at Continue so a mod writing
  -- mod.storage for the first time inside save.writing succeeds without tripping
  -- Lifecycle's identity check.
  s3.continueGame()
  local pid4 = s3.g.player.meta and s3.g.player.meta.playthroughId
  T.check(type(pid4) == "string" and pid4 ~= "" and pid4 ~= pid1 and pid4 ~= pid2,
    "Continue on pre-mod vanilla save assigns its own playthroughId")
  s3.probe.writeOnSave = 33
  T.eq(s3.g:save(), true, "first save.writing storage write on Continued vanilla save succeeds")
  T.eq(s3.probe.saveWrites, 1, "save.writing listener ran once")
  T.eq(s3.probe.lastSaveWriteOk, true, "save.writing mod.storage:write succeeded")
  local cold4 = bootCold(s3.snapshot())
  local okSel4, sel4Res = pcallMod("cold selected on upgraded vanilla slot4", cold4.probe.selected)
  if okSel4 and type(sel4Res[2]) == "table" then
    T.eq(sel4Res[2]:context().playthroughId, pid4, "upgraded vanilla slot4 retains pid4")
    T.same(sel4Res[2]:read("counter"), { n = 33 }, "counter written during save.writing survives cold restart")
  else
    T.check(false, "upgraded vanilla slot4 resolves selected()")
  end
end

-- ------- 5. Legacy control (Gen 1 Red table game.save + stack TitleState)
do
  local c = Session.start({ initialFiles = {} })
  local Loader = require("src.mods.Loader")
  local SaveData = c.SaveData
  c.GameVersion.set("red")
  c.files["mods/red_counter/manifest.json"] =
    '{"id":"red_counter","name":"Red Counter","version":"1.0.0","api":3,"games":["red"],"entry":"main.lua"}'
  c.files["mods/red_counter/main.lua"] = [[
    local mod = ...
    local out = mod.exports
    out.storage = mod.storage
    out.game = function() return mod.game end
  ]]
  local loader = Loader.new({ fs = c.fs, generation = 1, version = "red" })
  local active = { save = SaveData.newGame({ version = "red" }) }
  loader.game = active
  T.eq(loader:load({}), true, "legacy Red storage fixture loads cleanly")
  local redMod = loader.exports.red_counter
  local st = redMod and redMod.storage
  T.check(type(st) == "table", "legacy Red mod receives mod.storage")
  T.eq(redMod.game(), active, "legacy Red mod.game resolves to active table")
  T.eq(st:write(redMod.game(), "counter", { n = 5 }), true, "legacy Red writes counter=5")
  local redPid = active.save.meta and active.save.meta.playthroughId
  T.check(type(redPid) == "string" and redPid ~= "", "legacy Red allocates playthroughId")
  local selActive, selActiveCode = st:selected(active)
  T.check(selActive == nil and selActiveCode == "not_at_title",
    "legacy Red refuses selected() during active gameplay")

  SaveData.resetSlotState()
  local title = {
    save = SaveData.newGame({ version = "red" }),
    stack = { states = { { screenId = "TitleState" } } },
  }
  local selTitle, selErr = st:selected(title)
  T.check(type(selTitle) == "table",
    "legacy Red title selected() still works: " .. tostring(selErr))
  if type(selTitle) == "table" then
    T.eq(selTitle:context().playthroughId, redPid, "legacy Red selected() resolves redPid")
    T.same(selTitle:read("counter"), { n = 5 }, "legacy Red selected() reads counter=5")
  end
  T.eq(title.save.meta.playthroughId, nil,
    "legacy Red title selected() does not bind fresh title skeleton")
end

Session.restore()
T.finish()
