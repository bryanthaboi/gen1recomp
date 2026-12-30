return function(T, D, S, version, edit)
  local Events = require("DSEvents")
  local DSSave = require("src.save_convert.ds.DSSave")
  local SaveData = require("src.core.SaveData")
  local four = D.gen4(S)
  local Image = require(four and "src.save_convert.ds.HeartGoldImage" or "src.save_convert.ds.BlackImage")
  local kept = S.save
  local base = four and 0x2E0 or 0x27C
  local function file() return Image.open(assert(DSSave.export(SaveData.decode(SaveData.encode(S.save)), version))):chunk(four and "FLAGS" or "EVENTS") end
  local function agree(why)
    local v, wrong = file(), {}
    for _, tab in ipairs({ "story", "trainers", "items", "toggles", "system" }) do
      for _, row in ipairs(Events.list(S, tab)) do
        if Events.get(S, row.id) ~= v:flag(base, row.id) then wrong[#wrong + 1] = row.label end
      end
    end
    T.eq(table.concat(wrong, ", "), "", "every event is as in the cartridge file " .. why)
  end
  S.save = SaveData.decode(SaveData.encode(S.save))
  S.revision = S.revision + 1
  local own
  if four then
    own = { 0x6B, 0x9C, 0x11B, 0x11C, 0x11D, 0x11E, 0x76, 0x986 }
    for _, id in ipairs(own) do S.save[require("src.core.game4.field.Script").names[id]] = true end
  else
    own = { 0x84 }
    S.save.potionGift, S.save.services.visited = true, S.save.services.visited or {}
    for _, place in ipairs(require("src.core.game5.menu.TownMap").places(D.game(S).cart)) do
      if place.flag and #own < 4 then own[#own + 1], S.save.services.visited[place.zone] = place.flag, true end
    end
  end
  for _, id in ipairs(own) do S.save.flags[four and tostring(id) or id] = nil end
  S.revision = S.revision + 1
  agree("when the game keeps some elsewhere")
  for _, id in ipairs(own) do
    T.check(Events.get(S, id), "it shows as on")
    edit("turning it off", function() return Events.set(S, { id = id, label = "Event" }, false) end)
    T.check(not Events.get(S, id) and not file():flag(base, id), "and it stays off in the file")
  end
  if four then
    local was = S.save.starter
    T.check(not Events.setVar(S, { id = 0x4030, label = "Starter" }, 25), "a starter is one of the three")
    edit("the starter", function() return Events.setVar(S, { id = 0x4030, label = "Starter" }, was == 152 and 158 or 152) end)
    T.eq(file():u16(0x60), S.save.starter, "the file has the new starter")
  else
    local stage = S.save.stage
    Events.setVar(S, { id = 0x407C, label = "Story" }, 0)
    local back = assert(DSSave.import(assert(DSSave.export(SaveData.decode(SaveData.encode(S.save)), version)), version))
    T.eq(back.stage, S.save.stage, "the story's point is as the file reads (" .. stage .. ")")
  end
  S.save = kept
  S.save = assert(DSSave.import(assert(DSSave.export(SaveData.decode(SaveData.encode(S.save)), version)), version))
  S.revision = S.revision + 1
  local start = assert(DSSave.export(S.save, version))
  local function pick(tab, wanted)
    for _, row in ipairs(Events.list(S, tab)) do if wanted(row) and not Events.get(S, row.id) then return row end end
  end
  local function changed(bytes)
    local a, b, out = Image.open(start), Image.open(bytes), {}
    for name, row in pairs(Image.chunks) do
      local x, y = a:chunk(name), b:chunk(name)
      for at = 0, row[2] - 1 do
        if x:u8(at) ~= y:u8(at) then out[#out + 1] = name end
      end
    end
    return table.concat(out, " ")
  end
  local chunk = four and "FLAGS" or "EVENTS"
  for _, tab in ipairs({ "story", "trainers", "items", "toggles" }) do
    local row = assert(pick(tab, function(r) return r.named end), tab)
    local before = SaveData.encode(S.save)
    edit(row.label, function() return Events.set(S, row, true) end)
    T.check(Events.get(S, row.id), "it is on")
    local bytes = assert(DSSave.export(S.save, version))
    T.eq(changed(bytes), chunk, "one byte of the cartridge file changes")
    S.save = assert(DSSave.import(bytes, version))
    S.revision = S.revision + 1
    T.check(Events.get(S, row.id), "it is on when read back")
    edit("undoing it", function() return Events.set(S, row, false) end)
    T.eq(assert(DSSave.export(S.save, version)), start, "and the file is as before")
    S.save = SaveData.decode(before)
    S.revision = S.revision + 1
  end
  local vars = Events.list(S, "vars")
  local row = vars[#vars]
  edit("a variable", function() return Events.setVar(S, row, 300) end)
  T.check(not Events.setVar(S, row, 65536), "no more than two bytes")
  S.eventsTab = "vars"
  T.eq(Events.rows(S, row.label)[1].val, 300, "the page shows it")
  S.eventsTab = nil
  S.save = kept
  S.revision = S.revision + 1
end
