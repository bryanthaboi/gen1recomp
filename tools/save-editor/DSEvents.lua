local D = require("DSOps")
local DS = require("src.box.DS")
local Ops = require("Ops")

local M = {}
local floor = math.floor

local Four = { trainers = 0x550, trainerCount = 738, first = 0x41, last = 2911, vars = 0x170, system = 0x960,
  continue = 0x966, starter = 0x4030 }
local Five = { trainers = 0x58C, trainerCount = 615, first = 100, last = 0xB5F, vars = 0x13E, continue = 0x966,
  clear = 0x960, potion = 0x84, progress = { [0x4030] = true, [0x4078] = true, [0x4079] = true, [0x407C] = true,
    [0x4081] = true, [0x4085] = true } }

local HINTS = {
  story = "Story events. Checked means it has happened. Events nobody has named yet show their number.",
  trainers = "Checked means that Trainer stays beaten.",
  items = "Item balls and hidden items. Checked means the item has been picked up.",
  toggles = "People and objects the story hides. Checked means hidden.",
  system = "Places you can fly to, what the game has switched on, and events that reset every day.",
  vars = "Numbers the story counts with. Click a number to type one.",
}
local TABS = { { id = "story", label = "Story events" }, { id = "trainers", label = "Trainers" },
  { id = "items", label = "Items taken" }, { id = "toggles", label = "Hidden people" },
  { id = "system", label = "System events" }, { id = "vars", label = "Variables" } }

local function rules(S) return D.gen4(S) and Four or Five end

function M.tabs(S)
  if D.gen4(S) then return TABS, HINTS end
  local out = {}
  for _, tab in ipairs(TABS) do if tab.id ~= "system" then out[#out + 1] = tab end end
  return out, HINTS
end

local function trainerOf(set, id)
  return id >= set.trainers + (set == Five and 1 or 0) and id < set.trainers + set.trainerCount + (set == Five and 1 or 0)
    and id - set.trainers or nil
end

function Four.mirrors(S, save)
  local on = {}
  for id, key in pairs(require("src.core.game4.field.Script").names) do on[id] = save[key] == true or nil end
  for key in pairs(save.taken or {}) do
    local map, object = key:match("^(%d+):(%d+)$")
    object = map and M.world(S):object(tonumber(map), tonumber(object))
    if object and object.flag > 0 then on[object.flag] = true end
  end
  return on
end

function Four.get(S, save, id)
  local trainer = trainerOf(Four, id)
  if trainer then return save.trainers[tostring(trainer)] == true end
  return save.flags[tostring(id)] == true or M.mirrors(S, save)[id] == true
end

function Four.set(S, save, id, on)
  local trainer = trainerOf(Four, id)
  if trainer then save.trainers[tostring(trainer)] = on or nil return end
  require("src.core.game4.field.Script").flag({ p = save, game = {} }, id, on)
  if on then return end
  for key in pairs(save.taken or {}) do
    local map, object = key:match("^(%d+):(%d+)$")
    object = map and M.world(S):object(tonumber(map), tonumber(object))
    if object and object.flag == id then save.taken[key] = nil end
  end
end

function Four.var(save, id) return id == Four.starter and save.starter or save.vars[tostring(id)] or 0 end
function Four.setVar(_, save, id, value)
  if id == Four.starter then
    if value ~= 152 and value ~= 155 and value ~= 158 then return nil, "Choose 152, 155 or 158." end
    save.starter = value
    save.seen[tostring(value)], save.caught[tostring(value)] = true, true
  end
  require("src.core.game4.field.Script").set({ p = save }, id, value)
  return true
end

function Five.mirrors(S, save)
  local on = { [Five.potion] = save.potionGift == true or nil, [Five.clear] = save.postgame == true or nil }
  local visited = save.services and save.services.visited or {}
  for _, place in ipairs(require("src.core.game5.menu.TownMap").places(D.game(S).cart)) do
    if place.flag and visited[place.zone] then on[place.flag] = true end
  end
  return on
end

function Five.get(S, save, id)
  local trainer = trainerOf(Five, id)
  if trainer then return save.defeatedTrainers ~= nil and save.defeatedTrainers[trainer] == true end
  return save.flags[id] == true or M.mirrors(S, save)[id] == true
end

function Five.set(S, save, id, on)
  local trainer = trainerOf(Five, id)
  if trainer then
    save.defeatedTrainers = save.defeatedTrainers or {}
    save.defeatedTrainers[trainer] = on or nil
    return
  end
  save.flags[id] = on or nil
  if id == Five.potion then save.potionGift = on or nil end
  if id == Five.clear then save.postgame, save.credits = on, on and math.max(1, save.credits) or 0 end
  if on or not save.services then return end
  for _, place in ipairs(require("src.core.game5.menu.TownMap").places(D.game(S).cart)) do
    if place.flag == id then save.services.visited[place.zone] = nil end
  end
end

function Five.var(save, id) return save.vars[id] or 0 end
function Five.setVar(S, save, id, value)
  save.vars[id] = value > 0 and value or nil
  if not Five.progress[id] then return true end
  local g, Profile = D.game(S), require("src.core.game5.Profile")
  save.stage, save.starter = require("src.save_convert.ds.BlackSave").progress(save)
  if not Profile.valid(save, g.field, g.battle) then return nil, "The story can't be at that point with this team and place." end
  return true
end

function M.mirrors(S, save)
  local seen = S._dsMirrors
  if not seen or seen.save ~= save or seen.revision ~= S.revision then
    seen = { save = save, revision = S.revision, on = rules(S).mirrors(S, save) }
    S._dsMirrors = seen
  end
  return seen.on
end

function M.world(S)
  if not S._dsWorld then S._dsWorld = require("src.core.game4.World").new(D.game(S).cart) end
  return S._dsWorld
end

local function placeName(S, id)
  local name = DS.place(S.version, id)
  return name and name ~= "" and DS.plain(name) or "Unknown place"
end

local function gather(S)
  local found = { trainers = {}, items = {}, actors = {}, towns = {} }
  local function actor(place, flag, id)
    local row = found.actors[flag]
    if not row then row = { place = place, ids = {}, seen = {} } found.actors[flag] = row end
    if row.place == place and not row.seen[id] then row.seen[id] = true row.ids[#row.ids + 1] = id end
  end
  local function item(place, flag, id, hidden)
    local known = S.catalog.items[id]
    found.items[flag] = { place = place, name = known and known.name or "Item " .. id, hidden = hidden }
  end
  local g = D.game(S)
  if D.gen4(S) then
    local Maps, Hidden = require("src.core.game4.Maps"), require("src.core.game4.field.HiddenItems")
    local Binary = require("src.import.gen5.Binary")
    for id, map in pairs(Maps.all) do
      local place = placeName(S, map.section)
      for _, object in ipairs(M.world(S):allObjects(id)) do
        if object.trainer and not found.trainers[object.trainer] then found.trainers[object.trainer] = place end
        if object.flag > 0 then
          if object.item then item(place, object.flag, object.item) else actor(place, object.flag, object.id) end
        end
      end
      local r = Binary.reader(g.cart:member("a/0/3/2", map.events))
      for i = 0, r.u32(0) - 1 do
        local script = r.u16(4 + i * 20)
        if Hidden[script] then item(place, script - 7200, Hidden[script], true) end
      end
    end
    return found
  end
  local Rewards, Trainers = require("src.core.game5.script.Rewards"), require("src.core.game5.script.Trainers")
  for id = 0, g.field.zoneCount - 1 do
    local ok, zone = pcall(g.field.zone, g.field, g.field:mapName(id))
    if ok and zone then
      local place = placeName(S, zone.place)
      for _, object in ipairs(zone.list) do
        local trainer = Trainers.number(object)
        if trainer and not found.trainers[trainer] then found.trainers[trainer] = place end
        if object.flag > 0 then
          if object.script >= 7000 and object.script <= 7305 then item(place, object.flag, (Rewards.holds(g.cart, object.script)))
          else actor(place, object.flag, object.id) end
        end
      end
      for _, sign in ipairs(zone.signs) do
        if sign.script >= 8000 and sign.script <= 8176 then
          item(place, Rewards.hiddenFlag(g.cart, sign.script), (Rewards.holds(g.cart, sign.script)), true)
        end
      end
    end
  end
  for _, place in ipairs(require("src.core.game5.menu.TownMap").places(g.cart)) do
    if place.flag then
      local ok, zone = pcall(g.field.zone, g.field, g.field:mapName(place.zone))
      if ok and zone then found.towns[place.flag] = placeName(S, zone.place) end
    end
  end
  return found
end

local function trainerName(S, id)
  local g = D.game(S)
  if D.gen4(S) then
    local message = require("src.core.game4.battle.Data").message
    return message(g.cart, 730, g.cart:member("a/0/5/5", id):byte(2)) .. " " .. message(g.cart, 729, id)
  end
  return DS.plain(g.data.text:get(191, g.cart:member("a/0/9/2", id):byte(2)) .. " " .. g.data.text:get(190, id))
end

local function build(S)
  local set, found = rules(S), gather(S)
  local names = D.gen4(S) and require("Gen4FlagNames") or { flags = {}, vars = {} }
  local out = { story = {}, trainers = {}, items = {}, toggles = {}, system = {}, vars = {} }
  local function add(tab, id, label) out[tab][#out[tab] + 1] = { id = id, label = label, named = true } end
  for id = 1, set.trainerCount - (set == Four and 1 or 0) do
    local ok, name = pcall(trainerName, S, id)
    if ok and name:find("%w") then
      add("trainers", set.trainers + id, name .. (found.trainers[id] and ", " .. found.trainers[id] or "") .. " (" .. id .. ")")
    end
  end
  for id = set.first, set.last do
    if not trainerOf(set, id) and id ~= set.continue then
      local name, item, actor = names.flags[id], found.items[id], found.actors[id]
      if item then add("items", id, (item.hidden and "Hidden " or "") .. item.name .. ", " .. item.place)
      elseif name and name[2] then add("toggles", id, name[1])
      elseif name then add(set.system and id >= set.system and "system" or "story", id, name[1])
      elseif found.towns[id] then add("story", id, "Visited " .. found.towns[id])
      elseif id == set.clear then add("story", id, "Entered the Hall of Fame")
      elseif actor then
        table.sort(actor.ids)
        add("toggles", id, ("%s, %s %s (0x%X)"):format(actor.place, #actor.ids > 1 and "people" or "person",
          table.concat(actor.ids, ", "), id))
      else
        local tab = set.system and id >= set.system and "system" or "story"
        out[tab][#out[tab] + 1] = { id = id, label = ("Event 0x%X"):format(id) }
      end
    end
  end
  for i = 0, set.vars - 1 do
    local name = names.vars[0x4000 + i]
    out.vars[i + 1] = { id = 0x4000 + i, named = name ~= nil,
      label = name and name[1] or ("Variable 0x%X"):format(0x4000 + i) }
  end
  for _, tab in pairs(out) do
    table.sort(tab, function(a, b)
      if a.named ~= b.named then return a.named end
      return a.id < b.id
    end)
  end
  return out
end

function M.list(S, tab)
  S._dsEvents = S._dsEvents or build(S)
  return S._dsEvents[tab]
end

function M.get(S, id) return rules(S).get(S, S.save, id) end

function M.set(S, row, on)
  return D.change(S, row.label .. (on and ": on" or ": off"), function(save)
    rules(S).set(S, save, row.id, on)
    return true
  end)
end

function M.setVar(S, row, value)
  return D.change(S, row.label .. ": " .. value, function(save)
    if type(value) ~= "number" or value ~= floor(value) or value < 0 or value > 65535 then return nil, "Choose 0 to 65535." end
    return rules(S).setVar(S, save, row.id, value)
  end)
end

function M.clear(S, tab)
  local on = {}
  for _, row in ipairs(M.list(S, tab)) do if M.get(S, row.id) then on[#on + 1] = row.id end end
  if #on == 0 then return Ops.say(S, "Nothing here is checked", "info") end
  if not Ops.arm(S, "clear-" .. tab, ("Uncheck all %d? Click again to confirm"):format(#on)) then return false end
  return D.change(S, ("Unchecked %d"):format(#on), function(save)
    for _, id in ipairs(on) do rules(S).set(S, save, id, false) end
    return true
  end)
end

function M.rows(S, filter)
  local tab, seen = S.eventsTab, S._dsEventRows
  if seen and seen.tab == tab and seen.filter == filter and seen.revision == S.revision then return seen.rows end
  local rows, set, wanted = {}, rules(S), filter:lower()
  for _, row in ipairs(M.list(S, tab)) do
    if wanted == "" or row.label:lower():find(wanted, 1, true) or ("0x%x"):format(row.id):find(wanted, 1, true) then
      if tab == "vars" then
        rows[#rows + 1] = { isVar = true, label = row.label, val = set.var(S.save, row.id),
          set = function(value) M.setVar(S, row, value) end, typed = true }
      else
        rows[#rows + 1] = { label = row.label, checked = set.get(S, S.save, row.id), set = function(on) M.set(S, row, on) end }
      end
    end
  end
  S._dsEventRows = { tab = tab, filter = filter, revision = S.revision, rows = rows }
  return rows
end

return M
