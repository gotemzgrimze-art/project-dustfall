local Math = {}

function Math.unit(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 0.001 then v.Unit else fallback
end

function Math.tangent(v: Vector3, up: Vector3): Vector3
	return v - up * v:Dot(up)
end

function Math.forward(v: Vector3, up: Vector3): Vector3
	local projected = Math.tangent(v, up)
	if projected.Magnitude < 0.01 then
		projected = up:Cross(if math.abs(up.X) < 0.8 then Vector3.xAxis else Vector3.zAxis)
	end
	return projected.Unit
end

-- Keep the current source until another is substantially closer. This dead
-- band avoids source oscillation at the midpoint between planets.
function Math.source(position: Vector3, centers, current: number): number
	local best = current
	local distance = (position - centers[current]).Magnitude
	for i, center in centers do
		local candidate = (position - center).Magnitude
		if candidate < distance * 0.82 then
			best, distance = i, candidate
		end
	end
	return best
end

return Math
