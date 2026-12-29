local M = {}

M.SCREENS = { [4] = "src.ui.g3u.ds.HeartGold", [5] = "src.ui.g3u.ds.Black" }

function M.start(game, bs, opts)
  if type(bs) ~= "table" then return nil, "no_session" end
  local gen = opts and opts.gen or bs.gens and tonumber(bs.gens[bs.seat])
  local screen = M.SCREENS[gen]
  if not screen then return nil, "bad_gen" end
  return require(screen).start(game, bs, opts or {})
end

return M
