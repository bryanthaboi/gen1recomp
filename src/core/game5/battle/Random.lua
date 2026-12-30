-- One battle can own its stream. It is installed while that battle's
-- script runs, so field and activity draws keep using the global one.
local Random={}
local stream

-- Park and Miller's minimal standard generator, as in the Subway draw.
function Random.new(seed)
  return function(low,high)
    seed=seed*48271%2147483647
    if not low then return (seed-1)/2147483646 end
    if not high then low,high=1,low end
    return low+seed%(high-low+1)
  end
end

function Random.dice(...)
  if stream then return stream(...) end
  return math.random(...)
end

function Random.with(source,fn,...)
  local old=stream
  stream=source
  local ok,a,b=pcall(fn,...)
  stream=old
  if not ok then error(a,0) end
  return a,b
end

return Random
