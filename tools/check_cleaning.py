"""Compile Luau and exercise actual inventory/dust modules with bounded test doubles.

Usage: python3 tools/check_cleaning.py --luau-dir /path/to/luau/binaries
This is not a Roblox physics, Tool grip, UI, or replication test.
"""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--luau-dir", required=True, type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
sources = sorted((root / "src").rglob("*.luau"))
sources += [root / "studio/InstallPhase2.luau"]
subprocess.run([str(args.luau_dir / "luau-compile"), "--null", *map(str, sources)], check=True)
print(f"Compiled {len(sources)} Luau files")

config_source = (root / "src/shared/CleaningConfig.luau").read_text()
inventory_source = (root / "src/server/InventoryService.luau").read_text()
dust_source = (root / "src/server/DustService.luau").read_text()
setup = r'''
local Config = (function()
CONFIG_SOURCE
end)()
local Shared = {CleaningConfig=Config}
local game = {GetService=function() return {Dustfall=Shared} end}
local require = function(module) return module end
local script = {Parent={}}
local Inventory = (function()
INVENTORY_SOURCE
end)()
script.Parent.InventoryService = Inventory

local vector = {}
vector.__index = function(self,key)
 if key == "Magnitude" then return math.sqrt(self.x*self.x+self.y*self.y+self.z*self.z) end
 return vector[key]
end
local function vec(x,y,z) return setmetatable({x=x,y=y,z=z},vector) end
vector.__sub = function(a,b) return vec(a.x-b.x,a.y-b.y,a.z-b.z) end
function vector:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
local function player(id)
 return {UserId=id, attrs={},SetAttribute=function(self,k,v) self.attrs[k]=v end}
end
local function patch(x,z)
 return {Parent=true,Position=vec(x,0,z),Destroy=function(self) self.Parent=nil end}
end
local pending = {}
script.Parent.DustGenerator = {generate=function() return pending end}
local Dust = (function()
DUST_SOURCE
end)()
local a,b = player(1),player(2)
Inventory.addPlayer(a); Inventory.addPlayer(b)
local moon = {Parent=true,attrs={},GetAttribute=function(self,k) return self.attrs[k] end}
local effectCount = 0
local effects = {FireAllClients=function() effectCount+=1 end}
local nozzle = {WorldPosition=vec(0,0,0),WorldCFrame={LookVector=vec(0,0,-1)}}
local function seed(p)
 pending = {[p]=1}
 Dust.start(moon,effects)
end

-- Two callers contend for a single actual resource record.
local resource = patch(0,-1)
seed(resource)
assert(Dust.collectNearest(a,nozzle))
assert(not Dust.collectNearest(b,nozzle))
assert(a.attrs.Dust+b.attrs.Dust == 1 and resource.Parent == nil and effectCount == 1)

-- Out of range and behind the nozzle do not award or remove resources.
resource = patch(0,-3); seed(resource)
assert(not Dust.collectNearest(a,nozzle) and resource.Parent)
resource = patch(0,2); seed(resource)
assert(not Dust.collectNearest(a,nozzle) and resource.Parent)

-- Capacity rejects the entire patch; sell is exact and cannot repeat payout.
for i=2,30 do assert(Inventory.collect(a,1)) end
resource = patch(0,-1); seed(resource)
assert(not Dust.collectNearest(a,nozzle) and resource.Parent and a.attrs.Dust==30)
Inventory.sell(a)
assert(a.attrs.Dust==0 and a.attrs.Credits==60)
Inventory.sell(a)
assert(a.attrs.Credits==60)
assert(Dust.collectNearest(a,nozzle) and a.attrs.Dust==1)

-- Owned planets default private; visitors must be explicitly allowed.
moon.attrs.OwnerUserId = 1
resource=patch(0,-1); seed(resource)
assert(not Dust.collectNearest(b,nozzle) and resource.Parent)
moon.attrs.AllowVisitorCleaning=true
assert(Dust.collectNearest(b,nozzle) and b.attrs.Dust==1)
Inventory.removePlayer(a)
assert(not Inventory.hasRoom(a,1))
print("PASS: single award, deletion, range, direction, capacity, selling, permissions, cleanup")
'''
setup = setup.replace("CONFIG_SOURCE", config_source).replace("INVENTORY_SOURCE", inventory_source).replace("DUST_SOURCE", dust_source)
with tempfile.TemporaryDirectory(prefix="dustfall-cleaning-check-") as directory:
    harness = Path(directory) / "check.luau"
    harness.write_text(setup)
    subprocess.run([str(args.luau_dir / "luau"), str(harness)], check=True)

# Spherical placement check for the analytic sphere used by Phase 1. A raycast
# in Studio must still verify an uneven imported replacement surface.
count = 0
for i in range(1, 541):
    y = 1 - (i-.5)/540*(1-math.cos(.30))
    phi = i*math.pi*(3-math.sqrt(5))
    x,z = 110*math.sqrt(1-y*y)*math.cos(phi),110*math.sqrt(1-y*y)*math.sin(phi)
    if math.hypot(x,z)<9 or math.hypot(x-13,z)<4:
        continue
    count += 1
assert 300 <= count <= 600
corner_gap = 110-math.sqrt(110**2-2*(2.65/2)**2)+.025
assert corner_gap < .05
print(f"PASS: {count} starter patches; spherical corner gap {corner_gap:.4f} studs")
