-- Moving a flat pre-slots save into a slot must never cost another save: every
-- file already in saves/<version>/ stays byte for byte where it is, and the
-- flat files go only after their copies and the slot list are safely on disk.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local FsIo = require("tests.fs_io")
local GameVersion = require("src.core.GameVersion")
local Logger = require("src.core.Logger")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")

local realFS, realSystem = love.filesystem, love.system
for _, level in ipairs({ "info", "warn", "error" }) do Logger[level] = function() end end

-- A disk in memory.  fault(op, path, n) runs before the nth write or remove
-- and may return "fail" (refused), "short" (half written, reported as fine)
-- or "kill" (half written, then the process dies).
local files, fault, unreadable, ops
local function hit(op, path)
  ops = ops + 1
  return fault and fault(op, path, ops)
end
local disk = {
  getInfo = function(path)
    if files[path] then return { type = "file", size = #files[path] } end
    for name in pairs(files) do
      if name:sub(1, #path + 1) == path .. "/" then return { type = "directory" } end
    end
  end,
  read = function(path)
    if unreadable == path then return nil, "I/O error" end
    return files[path]
  end,
  write = function(path, body)
    local how = hit("write", path)
    if how == "fail" then return nil, "disk full" end
    files[path] = how and body:sub(1, math.floor(#body / 2)) or body
    if how == "kill" then error("KILLED", 0) end
    return true
  end,
  remove = function(path)
    local how = hit("remove", path)
    if how == "kill" then error("KILLED", 0) end
    if how == "fail" then return false end
    files[path] = nil
    return true
  end,
  createDirectory = function() return true end,
  getSaveDirectory = function() return "/nowhere" end,
}
local function listing(dir)
  local out = {}
  for name in pairs(files) do out[#out + 1] = name:match("^" .. dir .. "/([^/]+)$") end
  return out
end

local version, flat
local function slot(n) return "saves/" .. version .. "/slot" .. n .. ".lua" end
local function save(name)
  return SaveSerializer.encode({ version = version, player = { name = name }, name = name })
end
local function restart()
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
end
local function copy(from)
  local out = {}
  for name, body in pairs(from) do out[name] = body end
  return out
end
local function start(setup)
  files, fault, unreadable, ops = copy(setup), nil, nil, 0
  love.filesystem = disk
  disk.getDirectoryItems = listing
  restart()
end
local function nameOf(data) return data and (data.name or data.player and data.player.name) end
local function registry()
  restart()
  local ids = {}
  for _, row in ipairs(SaveData.listSlots(version)) do ids[#ids + 1] = row.id end
  return table.concat(ids, " "), SaveData.activeSlot(version)
end
-- Slot files stay put.  Flat files may move, but their bytes must survive.
local function kept(before, at)
  for name, body in pairs(before) do
    local safe = files[name] == body
    if not safe and not name:find("^saves/") then
      for other, now in pairs(files) do
        safe = safe or now == body and other:find("^saves/") ~= nil
      end
    end
    T.check(safe, at .. ": " .. name .. " is kept")
  end
end

for _, v in ipairs({ "heartgold", "red", "crystal", "emerald" }) do
  version, flat = v, "save" .. GameVersion.saveSuffix(v) .. ".lua"
  GameVersion.set(v)
  local OLD, OLDER, ONE, TWO = save("OLD"), save("OLDER"), save("ONE"), save("TWO")
  local bad = "return { malformed"
  local many = { [flat] = OLD }
  for i = 1, 31 do many[slot(i)] = save("S" .. i) end

  -- ---------------------------------------- what is there, and what comes out
  -- { name, files, slots listed, active slot, save that opens, unreadable }
  local cases = {
    { "clean save", { [flat] = OLD }, "slot1", "slot1", "OLD" },
    { "clean save and backup", { [flat] = OLD, [flat .. ".bak"] = OLDER }, "slot1", "slot1", "OLD" },
    { "only a backup", { [flat .. ".bak"] = OLDER }, "slot1", "slot1", "OLDER" },
    { "stopped while saving", { [flat .. ".tmp"] = OLD, [flat .. ".bak"] = OLDER },
      "slot1", "slot1", "OLD" },
    { "damaged, newer staged copy", { [flat] = bad, [flat .. ".tmp"] = OLD, [flat .. ".bak"] = OLDER },
      "slot1", "slot1", "OLD" },
    { "slot1 used", { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1)] = ONE, [slot(1) .. ".bak"] = TWO },
      "slot1 slot2", "slot2", "OLD" },
    { "slot1 used, flat backup only", { [flat .. ".bak"] = OLDER, [slot(1)] = ONE },
      "slot1 slot2", "slot2", "OLDER" },
    { "slot1 has only a backup", { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1) .. ".bak"] = ONE },
      "slot1 slot2", "slot2", "OLD" },
    { "slot1 has only a staged copy", { [flat] = OLD, [slot(1) .. ".tmp"] = ONE },
      "slot1 slot2", "slot2", "OLD" },
    { "slot1 damaged", { [flat] = OLD, [slot(1)] = bad }, "slot1 slot2", "slot2", "OLD" },
    { "slot1 empty", { [flat] = OLD, [slot(1)] = "" }, "slot1 slot2", "slot2", "OLD" },
    { "slot1 can't be read", { [flat] = OLD, [slot(1)] = ONE }, "slot1 slot2", "slot2", "OLD", slot(1) },
    { "same save in slot1 and slot7", { [flat] = OLD, [slot(1)] = ONE, [slot(7)] = ONE },
      "slot1 slot7 slot8", "slot8", "OLD" },
    { "sparse and high slots", { [flat] = OLD, [slot(7)] = ONE, [slot(105)] = TWO },
      "slot7 slot105 slot106", "slot106", "OLD" },
    { "journal left by a deleted slot", { [flat] = OLD, [slot(1):gsub("%.lua$", "_trade.lua")] = ONE },
      "slot2", "slot2", "OLD" },
    { "already in slot7", { [flat] = OLD, [slot(1)] = ONE, [slot(7)] = OLD, [slot(7) .. ".bak"] = TWO },
      "slot1 slot7", "slot7", "OLD" },
    { "half copied before", { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1)] = ONE, [slot(2)] = OLD },
      "slot1 slot2", "slot2", "OLD" },
    { "same save, other backup", { [flat] = OLD, [flat .. ".bak"] = OLDER,
        [slot(1)] = OLD, [slot(1) .. ".bak"] = TWO }, "slot1 slot2", "slot2", "OLD" },
    { "backup matches a slot with its own save", { [flat .. ".bak"] = OLDER,
        [slot(1)] = ONE, [slot(1) .. ".bak"] = OLDER }, "slot1 slot2", "slot2", "OLDER" },
    { "backup matches a slot with its own staged copy", { [flat .. ".bak"] = OLDER,
        [slot(1) .. ".tmp"] = ONE, [slot(1) .. ".bak"] = OLDER }, "slot1 slot2", "slot2", "OLDER" },
    { "backup matches a slot with nothing else", { [flat] = OLD, [flat .. ".bak"] = OLDER,
        [slot(1) .. ".bak"] = OLDER }, "slot1 slot2", "slot2", "OLD" },
    { "staged copy matches a slot with its own save", { [flat .. ".tmp"] = OLD,
        [slot(1)] = ONE, [slot(1) .. ".tmp"] = OLD }, "slot1 slot2", "slot2", "OLD" },
    { "same save, waiting trade", { [flat] = OLD, [slot(1)] = OLD,
        [slot(1):gsub("%.lua$", "_xtrade.lua")] = TWO }, "slot1 slot2", "slot2", "OLD" },
    { "same save, backup cut short", { [flat] = OLD, [flat .. ".bak"] = OLDER,
        [slot(1)] = OLD, [slot(1) .. ".bak"] = TWO:sub(1, 20) }, "slot1 slot2", "slot2", "OLD" },
    { "save cut short", { [flat] = OLD, [slot(1)] = OLD:sub(1, 20) },
      "slot1 slot2", "slot2", "OLD" },
    { "damaged save beside good slots", { [flat] = bad, [slot(1)] = bad, [slot(7)] = ONE },
      "slot1 slot7", "slot7", "ONE" },
    { "no flat save, slot with only a backup", { [slot(3) .. ".bak"] = ONE }, "slot3", "slot3", "ONE" },
  }
  for _, case in ipairs(cases) do
    local at = v .. ", " .. case[1]
    start(case[2])
    unreadable = case[6]
    SaveData.activeSlot(v)
    kept(case[2], at)
    unreadable = nil
    local ids, active = registry()
    T.eq(ids, case[3], at .. ": every slot is listed after a restart")
    T.eq(active, case[4], at .. ": and the right one is active")
    T.eq(nameOf(SaveData.load(v)), case[5], at .. ": and opens")
    local settled = copy(files)
    registry()
    SaveData.load(v)
    for name, body in pairs(files) do T.check(settled[name] == body, at .. ": a restart leaves " .. name) end
    if case[2][flat] ~= bad then
      T.check(not files[flat] and not files[flat .. ".bak"] and not files[flat .. ".tmp"],
        at .. ": the flat files are gone")
    end
    -- playing on touches the active slot alone
    local mine = SaveData.saveFilename(v)
    for _ = 1, 3 do SaveData.save({ version = v, name = "PLAYED", player = { name = "PLAYED" } }) end
    for name, body in pairs(case[2]) do
      if name:find("^saves/") and name:sub(1, #mine) ~= mine then
        T.check(files[name] == body, at .. ": three saves leave " .. name)
      end
    end
  end

  -- ---------------------------------------- no directory listing
  start(many)
  disk.getDirectoryItems = nil
  T.eq(SaveData.activeSlot(v), "slot32", v .. ": without a listing, taken names are still avoided")
  kept(many, v .. ", no listing")

  -- ---------------------------------------- a slot list that works is left alone
  start({ [flat] = OLD, [slot(1)] = ONE })
  local opts = SaveData.loadOptions()
  opts.saveSlots = { [v] = { list = { "slot1" }, active = "slot1" } }
  SaveData.saveOptions(opts)
  local before = copy(files)
  local ids, active = registry()
  T.eq(ids .. "/" .. tostring(active), "slot1/slot1", v .. ": a working slot list wins")
  for name, body in pairs(before) do T.check(files[name] == body, v .. ": and leaves " .. name) end

  -- ---------------------------------------- nothing that loads, nothing moved
  start({ [flat] = bad, [flat .. ".bak"] = bad })
  T.eq(SaveData.saveFilename(v), flat, v .. ": a damaged flat save alone stays in use")
  T.eq(files[slot(1)], nil, v .. ": and is not copied")
  T.eq(SaveData.createSlot(v), "slot1", v .. ": a new game can still have a slot")

  -- ---------------------------------------- the flat save can't be read just now
  local waiting = { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1)] = ONE }
  start(waiting)
  unreadable = flat
  T.eq(SaveData.saveFilename(v), flat, v .. ": an unreadable flat save is not passed over")
  T.eq(nameOf(SaveData.load(v)), "OLDER", v .. ": its backup opens")
  T.eq(files[flat], OLD, v .. ": without replacing the file that couldn't be read")
  kept(waiting, v .. ", unreadable flat save")
  unreadable = nil
  registry()
  T.eq(nameOf(SaveData.load(v)), "OLD", v .. ": the next start moves it")

  -- ---------------------------------------- writes that are refused
  local occupied = { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1)] = ONE }
  start(occupied)
  fault = function(op, path) return op == "write" and path:find("/slot%d+%.lua$") and "fail" end
  T.eq(SaveData.saveFilename(v), flat, v .. ": when no slot can be written, the flat save stays in use")
  for name, body in pairs(occupied) do T.check(files[name] == body, v .. ": and " .. name .. " is untouched") end
  T.eq(files[slot(2) .. ".bak"], nil, v .. ": and no half copy is left")
  T.eq(files["options.lua"], nil, v .. ": and nothing hides the flat save from the next start")
  fault = nil
  SaveData.save({ version = v, name = "NEWER", player = { name = "NEWER" } })
  T.eq(nameOf(SaveSerializer.decode(files[flat])), "NEWER", v .. ": playing on saves to the flat file")
  ids, active = registry()
  T.eq(ids .. "/" .. tostring(active), "slot1 slot2/slot2", v .. ": the next start moves it")
  T.eq(nameOf(SaveData.load(v)), "NEWER", v .. ": with the progress made since")
  T.eq(files[slot(1)], ONE, v .. ": beside the other save")

  start(occupied)
  fault = function(op, path) return op == "write" and path:find("/slot%d+%.lua$") and "fail" end
  SaveData.activeSlot(v)
  T.eq(SaveData.createSlot(v), "slot2", v .. ": a new slot made then avoids the occupied one")
  start(occupied)
  fault = function(op, path) return op == "write" and path:find("/slot%d+%.lua$") and "fail" end
  SaveData.activeSlot(v)
  fault = nil
  T.eq(SaveData.createSlot(v), "slot3", v .. ": or follows the flat save, moved at last")
  T.eq(files[slot(2)], OLD, v .. ": into slot2")

  local halfway = { [flat] = OLD, [flat .. ".bak"] = OLDER, [slot(1)] = OLD }
  start(halfway)
  fault = function(op, path) return op == "write" and path == slot(1) .. ".bak" and "short" end
  T.eq(SaveData.saveFilename(v), flat, v .. ": a copy that can't be finished is given up")
  for name, body in pairs(files) do T.check(halfway[name] == body, v .. ": leaving " .. name .. " as it was") end

  for _, before2 in ipairs({ false, true }) do
    start(occupied)
    if before2 then SaveData.saveOptions(SaveData.loadOptions()) end
    fault = function(op, path) return op == "write" and path:find("^options%.lua") and "fail" end
    SaveData.activeSlot(v)
    for name, body in pairs(occupied) do
      T.check(files[name] == body, v .. ": a refused slot list leaves " .. name)
    end
    fault = nil
    ids, active = registry()
    T.eq(ids .. "/" .. tostring(active), "slot1 slot2/slot2", v .. ": and the next start moves it once")
    T.eq(nameOf(SaveData.load(v)), "OLD", v .. ": and opens it")
  end
  -- options.lua alone is refused: the list survives in its staged copy
  start(occupied)
  fault = function(op, path) return op == "write" and path == "options.lua" and "fail" end
  SaveData.activeSlot(v)
  T.check(files[flat] == OLD and files[flat .. ".bak"] == OLDER,
    v .. ": the flat save outlives a failed options.lua")
  fault = nil
  ids, active = registry()
  T.eq(ids .. "/" .. tostring(active), "slot1 slot2/slot2", v .. ": and is not moved twice")

  -- ---------------------------------------- every single operation going wrong
  start(occupied)
  SaveData.activeSlot(v)
  local count = ops
  T.check(count >= 6, v .. ": a move takes several disk operations")
  for n = 1, count do
    for _, how in ipairs({ "fail", "short", "kill" }) do
      local at = ("%s, %s at operation %d"):format(v, how, n)
      start(occupied)
      ops = 0
      fault = function(_, _, i) return i == n and how end
      local ok, err = pcall(SaveData.activeSlot, v)
      T.check(ok or err == "KILLED", at .. ": no crash")
      kept(occupied, at)
      fault = nil
      local listed, now = registry()
      kept(occupied, at .. ", next start")
      T.eq(nameOf(SaveData.load(v)), "OLD", at .. ": the next start opens the old save")
      local loads = {}
      for _, row in ipairs(SaveData.listSlots(v)) do if row.exists then loads[#loads + 1] = row.id end end
      -- A file cut short by a crash can't be told from another damaged save, so
      -- its slot is left alone and the old save moves to the next one.
      T.check(#loads == 2 or how == "kill" and #loads == 3,
        at .. ": and lists it once (" .. listed .. ", " .. tostring(now) .. ")")
    end
  end
end

-- ---------------------------------------- a cart's flat save

start({ ["save_cart_nuz.lua"] = SaveSerializer.encode({ version = "red", player = { name = "CART" } }),
  ["saves/cart_nuz/slot1.lua"] = SaveSerializer.encode({ version = "red", player = { name = "FIRST" } }) })
local first = files["saves/cart_nuz/slot1.lua"]
T.eq(SaveData.activeCartSlot("nuz"), "slot2", "a cart's flat save gets its own slot")
T.eq(files["saves/cart_nuz/slot1.lua"], first, "and the cart's first slot is kept")

-- ---------------------------------------- a real folder

local tmp = os.tmpname()
os.remove(tmp)
if FsIo.isWindows then tmp = (os.getenv("TEMP") or ".") .. "\\" .. tmp:match("[^\\/]+$") end
local function onDisk(name) return tmp .. "/" .. name end
local function put(name, body)
  local f = assert(io.open(onDisk(name), "wb"))
  f:write(body)
  f:close()
end
local function get(name)
  local f = io.open(onDisk(name), "rb")
  if not f then return nil end
  local body = f:read("*a")
  f:close()
  return body
end
version, flat = "heartgold", "save_heartgold.lua"
GameVersion.set(version)
T.check(SaveData.mkdirNative(onDisk("saves/heartgold")), "a scratch folder can be made")
put("portable.txt", "")
put(flat, save("OLD"))
put(slot(1) .. ".bak", save("ONE"))
put(slot(12), save("TWELVE"))
love.filesystem = { getSource = function() return tmp end,
  getSourceBaseDirectory = function() return tmp end,
  isFused = function() return false end }
love.system = { getOS = function() return FsIo.isWindows and "Windows" or "OS X" end }
SaveData._resetPortableCacheForTests()
T.eq(SaveData.portableBaseDir(), tmp, "saves go to the scratch folder")
local ids, active = registry()
T.eq(ids .. "/" .. tostring(active), "slot1 slot12 slot13/slot13", "on disk: every slot is listed")
T.eq(nameOf(SaveData.load(version)), "OLD", "on disk: the old save opens")
T.eq(get(slot(1) .. ".bak"), save("ONE"), "on disk: slot1's backup is kept")
T.eq(get(slot(12)), save("TWELVE"), "on disk: slot12 is kept")
T.eq(get(flat), nil, "on disk: the flat file is gone")
for _, name in ipairs({ slot(1) .. ".bak", slot(12), slot(13), flat, "options.lua", "options.lua.bak",
    "options.lua.tmp", "portable.txt", "saves/heartgold", "saves", "." }) do
  os.remove(onDisk(name))
end

love.filesystem, love.system = realFS, realSystem
SaveData._resetPortableCacheForTests()
T.finish("save_legacy_migration")
