-- Saves that fail partway, more than once in a row, must leave the last good
-- save on disk: SaveData.save (the game) and SaveData.writeSlot (imports,
-- sync and copied slots) replace a slot's files the same way.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local GameVersion = require("src.core.GameVersion")
local Logger = require("src.core.Logger")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")

local realFS = love.filesystem
for _, level in ipairs({ "info", "warn", "error" }) do Logger[level] = function() end end

-- Only the slot's own files can go wrong here.  faults[n] is what happens to
-- the nth write or remove: "fail" refuses it, "part" stops halfway and says so,
-- "short" stops halfway and claims success, "kill" stops halfway for good.
local files, faults, ops, unreadable = {}, {}, 0, nil
local function hit(path)
  if not path:find("^saves/") then return end
  ops = ops + 1
  return faults[ops]
end
love.filesystem = {
  getInfo = function(path) return files[path] and { type = "file", size = #files[path] } or nil end,
  read = function(path)
    if path == unreadable then return nil, "I/O error" end
    return files[path]
  end,
  write = function(path, body)
    local how = hit(path)
    if how == "fail" then return nil, "disk full" end
    files[path] = how and body:sub(1, math.floor(#body / 2)) or body
    if how == "kill" then error("KILLED", 0) end
    if how == "part" then return nil, "disk full" end
    return true
  end,
  remove = function(path)
    local how = hit(path)
    if how == "kill" then error("KILLED", 0) end
    if how then return false end
    files[path] = nil
    return true
  end,
}

local version, main, writers
local function save(n) return { version = version, playTime = n, player = { name = "P" .. n } } end
writers = {
  save = function(n) return SaveData.save(save(n)) end,
  writeSlot = function(n) return (SaveData.writeSlot(version, "slot1", save(n))) end,
}
local function restart()
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
end
local base
local function begin()
  files, faults, ops, unreadable = {}, {}, 0, nil
  for name, body in pairs(base) do files[name] = body end
  restart()
end
local function number(path)
  local data = files[path] and SaveSerializer.decode(files[path])
  return data and data.playTime
end
local function state()
  return ("%s/%s/%s"):format(tostring(number(main)), tostring(number(main .. ".bak")),
    tostring(number(main .. ".tmp")))
end

for _, v in ipairs({ "heartgold", "red", "emerald" }) do
  version, main = v, "saves/" .. v .. "/slot1.lua"
  GameVersion.set(v)
  for how, write in pairs(writers) do
    local at = v .. " " .. how
    base = {}
    begin()
    SaveData.createSlot(v)
    SaveData.setActiveSlot(v, "slot1")

    -- ordinary saves rotate as they always have
    T.check(write(1), at .. ": the first save works")
    T.eq(state(), "1/nil/nil", at .. ": and has no backup yet")
    T.check(write(2) and write(3), at .. ": so do the next two")
    T.eq(state(), "3/2/nil", at .. ": and the backup is the save before")
    base = files

    -- the reported loss: the main file stops partway, then the staged copy does
    begin()
    faults = { [4] = "part" }
    T.eq(write(4), false, at .. ": a save that stops partway reports it")
    T.eq(state(), "nil/3/4", at .. ": and leaves the save before it")
    faults = { [6] = "part" }
    T.eq(write(5), false, at .. ": the next try can fail too")
    T.eq(state(), "nil/4/nil", at .. ": but what it had staged is the backup now")
    faults = {}
    T.check(write(6), at .. ": a later try works")
    T.eq(state(), "6/4/nil", at .. ": and still has the good backup")
    T.check(write(7), at .. ": and the one after")
    T.eq(state(), "7/6/nil", at .. ": rotates normally again")

    -- a main file that can't be read right now doesn't touch the backup either
    begin()
    unreadable = main
    faults = { [1] = "part" }
    write(4)
    T.eq(number(main .. ".bak"), 2, at .. ": an unreadable main file leaves the backup")
    T.eq(number(main), 3, at .. ": and is still there after a failed save")

    -- the backup is refused, then the main file and the next staged copy stop
    -- partway: save 3 is not in .bak yet, so .tmp has to go there first
    begin()
    faults = { [1] = "fail", [4] = "part" }
    write(4)
    T.eq(state(), "nil/2/4", at .. ": save 4 is only staged, over an older backup")
    restart()
    faults = { [6] = "part" }
    write(5)
    T.eq(number(main .. ".bak"), 4, at .. ": it is backed up before the next try")

    -- the same after a restart that can't read the staged copy just then:
    -- opening the older backup must not put it in front
    begin()
    faults = { [1] = "fail", [4] = "part" }
    write(4)
    for _, denied in ipairs({ main .. ".tmp", main }) do
      unreadable = denied
      restart()
      T.eq((SaveData.load(v) or {}).playTime, denied == main and 4 or 2, at .. ": the next best copy opens")
      unreadable = nil
      T.eq(number(main .. ".tmp"), 4, at .. ": the staged copy is kept")
      T.eq(number(main), nil, at .. ": and nothing is written in front of it")
    end
    restart()
    T.eq((SaveData.load(v) or {}).playTime, 4, at .. ": and opens next time")

    -- a staged copy that can't be read may be the only good one
    begin()
    files[main], files[main .. ".bak"] = "return {", "return {"
    files[main .. ".tmp"] = SaveSerializer.encode(save(9))
    unreadable = main .. ".tmp"
    T.eq(write(10), false, at .. ": a staged copy that can't be read is not written over")
    unreadable = nil
    T.eq(number(main .. ".tmp"), 9, at .. ": and loads later")
    T.check(write(10), at .. ": and the save works then")
    T.eq(state(), "10/9/nil", at .. ": keeping it as the backup")

    -- the staged copy is all that is left, and the backup can't be written
    begin()
    files[main], files[main .. ".bak"] = "return {", "return {"
    files[main .. ".tmp"] = SaveSerializer.encode(save(9))
    faults = { [1] = "part" }
    T.eq(write(10), false, at .. ": the only good copy is never written over")
    T.eq(number(main .. ".tmp"), 9, at .. ": so it still loads")

    -- Any faults over three saves in a row, with or without a restart between
    -- them: what loads next is the last save that reported success, or a newer
    -- one.
    local function chain(plan, name, restarts)
      begin()
      faults = plan
      local last = 3
      for n = 4, 6 do
        local ok, done = pcall(write, n)
        if ok and done then last = n end
        if restarts or not ok then
          restart()
          pcall(SaveData.load, v)
        end
      end
      faults = {}
      restart()
      local data = SaveData.load(v)
      if not (data and data.playTime >= last) then
        T.check(false, ("%s: %s loads %s, not %d"):format(at, name, tostring(data and data.playTime), last))
        return false
      end
      return true
    end
    local kinds, all, tried = { "part", "short" }, true, 0
    if v == "heartgold" then kinds = { "fail", "part", "short", "kill" } end
    -- a save is five operations, so the first fault is always in the first one
    for i = 1, 5 do
      for _, a in ipairs(kinds) do
        all = chain({ [i] = a }, a .. i) and all
        for j = i + 1, 15 do
          for _, b in ipairs(kinds) do
            tried = tried + 1
            local plan, name = { [i] = a, [j] = b }, a .. i .. " " .. b .. j
            all = chain(plan, name) and chain(plan, name .. " with restarts", true) and all
          end
        end
      end
    end
    for i = 1, v == "heartgold" and 5 or 0 do
      for j = i + 1, 14 do
        for k = j + 1, 15 do
          for bits = 4, 7 do
            local plan = { [i] = bits % 2 < 1 and "fail" or "part", [j] = bits % 4 < 2 and "fail" or "part",
              [k] = bits < 4 and "fail" or "part" }
            tried = tried + 1
            local name = ("%s%d %s%d %s%d"):format(plan[i], i, plan[j], j, plan[k], k)
            all = chain(plan, name) and chain(plan, name .. " with restarts", true) and all
          end
        end
      end
    end
    T.check(all, ("%s: %d runs of failures all keep the last good save"):format(at, tried))
  end
end

love.filesystem = realFS
T.finish("save_failed_writes")
