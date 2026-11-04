-- Optional: run this whole file in the Studio Command Bar in EDIT mode after
-- Rojo sync (or InstallLargeMoon). Save the place after generation completes.
assert(not game:GetService("RunService"):IsRunning(),"Stop Play before baking")
local runtime = game:GetService("ServerScriptService"):WaitForChild("MoonRuntime")
local module = runtime:WaitForChild("PlanetGenerator"):Clone()
local shared = game:GetService("ReplicatedStorage"):WaitForChild("DustfallMoon"):Clone()
shared.Name,shared.Parent = "BakeShared",module
module.Parent = runtime
-- Fresh identities for the complete dependency graph avoid Edit-mode require
-- caches after changing config or procedural source through Rojo.
local ok,result = pcall(function() return require(module).build() end)
module:Destroy()
assert(ok,result)
print("Moon baked. Save the place. Play will reuse this terrain if the signature matches.")
