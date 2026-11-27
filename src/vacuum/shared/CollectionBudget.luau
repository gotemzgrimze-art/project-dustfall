local Budget={}
function Budget.advance(tokens,dt,rate,active,maxElapsed)
	if not active then return 0 end
	-- Carry the fractional part when a simulation tick crosses one unit.
	-- Capping before consumption loses that fraction at 30/60/144 Hz.
	-- Idle/full buckets and long stalls still never bank catch-up bursts.
	local window=maxElapsed or 1/rate
	local burst=math.max(1,window*rate)
	if tokens>=burst then return burst end
	return math.min(burst+1,tokens+math.clamp(dt,0,window)*rate)
end
return Budget
