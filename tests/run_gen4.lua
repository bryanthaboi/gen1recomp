package.path = "./?.lua;./?/init.lua;" .. package.path
require("tests.tier_runner").main({"tests/gen4"}, "gen4")
