return function(T, D, S, version, edit)
  local Events = require("DSEvents")
  local DSSave = require("src.save_convert.ds.DSSave")
  local SaveData = require("src.core.SaveData")
  local four = D.gen4(S)
  local Image = require(four and "src.save_convert.ds.HeartGoldImage" or "src.save_convert.ds.BlackImage")
  local kept = S.save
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
