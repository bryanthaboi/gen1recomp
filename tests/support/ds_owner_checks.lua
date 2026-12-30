return function(T, D, S, version, edit)
  local DSSave = require("src.save_convert.ds.DSSave")
  local SaveData = require("src.core.SaveData")
  local four = D.gen4(S)
  local function shiny(save, mon)
    if four then return require("src.core.game4.battle.Shiny").check(
      (mon.otId and mon.otSecret or save.secretId or 0) * 65536 + (mon.otId or save.trainerId), mon.pid) end
    return mon.shiny == true
  end
  local function looks(save)
    local out = {}
    for i, mon in ipairs(save.party) do out[i] = D.idOf(mon) .. ":" .. mon.pid .. ":" .. tostring(shiny(save, mon)) end
    return table.concat(out, " ")
  end
  D.select(S, { where = "party", index = 1 })
  edit("a shiny partner", function() return D.setShiny(S, true) end)
  local id, before, was = S.save.trainerId, SaveData.encode(S.save), looks(S.save)
  T.check(was:find("true", 1, true), "it is shiny")
  edit("another Trainer ID", function() return D.setTrainer(S, "id", 1) end)
  T.eq(looks(S.save), was, "every Pokémon looks as it did")
  T.eq(S.save.party[1].otId, id, "and remembers who caught it")
  edit("the old Trainer ID", function() return D.setTrainer(S, "id", id) end)
  T.eq(SaveData.encode(S.save), before, "brings everything back")

  local kept = S.save
  S.save = assert(DSSave.import(assert(DSSave.export(SaveData.decode(before), version)), version))
  S.revision = S.revision + 1
  was = looks(S.save)
  edit("a Trainer ID in a cartridge save", function() return D.setTrainer(S, "id", 1) end)
  edit("its Secret ID", function() return D.setTrainer(S, "secret", 2) end)
  edit("its name", function() return D.setName(S, "Zed") end)
  local Save = require(four and "src.save_convert.ds.HeartGoldSave" or "src.save_convert.ds.BlackSave")
  local Image = require(four and "src.save_convert.ds.HeartGoldImage" or "src.save_convert.ds.BlackImage")
  local file = Image.open(require("src.save_convert.gen3_port.imagepack").unpack(S.save.rawImport))
  T.check(Save.belongs(file, S.save), "it still belongs to its file")
  local back = assert(DSSave.import(assert(DSSave.export(S.save, version)), version))
  T.eq(back.name .. back.trainerId .. "/" .. back.secretId, "Zed1/2", "and the file gets the new owner")
  T.eq(looks(back), was, "with the same Pokémon")
  S.save = kept
  S.revision = S.revision + 1
end
