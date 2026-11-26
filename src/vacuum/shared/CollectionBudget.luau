local Budget={}
function Budget.advance(tokens,dt,rate,active)
	if not active then return 0 end
	-- Carry the fractional part when a simulation tick crosses one unit.
	-- Capping before consumption loses that fraction at 30/60/144 Hz.
	-- Idle/full buckets and long stalls still never bank catch-up bursts.
	if tokens>=1 then return 1 end
	return tokens+math.clamp(dt,0,1/rate)*rate
end
return Budget
