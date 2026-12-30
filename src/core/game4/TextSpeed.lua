-- src/options.c:53, src/text.c:172
local rates={[0]=7.5,15,60}

return function(settings) return rates[settings and settings[1] or 1] or 15 end
