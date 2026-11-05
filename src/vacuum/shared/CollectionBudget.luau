local Budget={}
function Budget.advance(tokens,dt,rate,active)
	if not active then return 0 end
	return math.min(1,tokens+math.max(0,dt)*rate)
end
return Budget
