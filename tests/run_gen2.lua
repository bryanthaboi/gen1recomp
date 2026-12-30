-- T2 Gen 2 tier. Only run suites, leaving the fixtures and ROM probes to their callers.
--   luajit tests/run_gen2.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

require("tests.tier_runner").main({ "tests" }, "gen2", function(path)
  return path:match("^tests/gen2_.*_test%.lua$")
    or path:match("^tests/crystal_.*_test%.lua$")
    or path == "tests/rom_lz3_test.lua"
end)
