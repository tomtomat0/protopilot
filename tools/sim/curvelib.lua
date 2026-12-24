-- loads a Sable air curve: returns pressure(y), points for SIM.srvPts
return function(file)
  local f = assert(io.open(file)); local js = f:read("a"); f:close(); local p = {}
  for a, v, m in js:gmatch('"altitude"%s*:%s*([-%d.eE]+)%s*,%s*"value"%s*:%s*([-%d.eE]+)%s*,%s*"slope"%s*:%s*([-%d.eE]+)') do p[#p + 1] = { altitude = tonumber(a), value = tonumber(v), slope = tonumber(m) } end
  assert(#p > 1, "no curve points")
  return function(y)
    if y <= p[1].altitude then return p[1].value end
    for i = 2, #p do local A, B = p[i - 1], p[i]; if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h
      return math.max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end
    return p[#p].value end, p
end
