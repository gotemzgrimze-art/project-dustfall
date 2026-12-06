-- Edit-mode Command Bar helper. Import a GameReady GLB, select its root Model,
-- change modelName to the matching assets/events/manifest.json key, then run.
local modelName="SupplyPod"
local valid={SupplyPod=true,GoldenMeteor=true,ResearchProbe=true,SilverVein=true,
 LostRover=true,MeteorFragment=true,MiningSatellite=true,AncientCore=true,
 GhostTransmitter=true,ScanStation=true,ResearchBeacon=true}
assert(valid[modelName],"Use a name from assets/events/manifest.json")
assert(not game:GetService("RunService"):IsRunning(),"Stop Play before preparing imports")
local selected=game:GetService("Selection"):Get()
assert(#selected==1 and selected[1]:IsA("Model"),"Select one imported Model")
local source=selected[1]
local storage=game:GetService("ServerStorage")
local folder=storage:FindFirstChild("DustfallEventAssets") or Instance.new("Folder")
folder.Name="DustfallEventAssets"
assert(not folder:FindFirstChild(modelName),"Existing event template; review before replacing")
local copy=source:Clone()
copy.Name=modelName
local bounds,size=copy:GetBoundingBox()
assert(size.X>0 and size.Y>0 and size.Z>0 and size.X<30 and size.Y<30 and size.Z<30,"Unexpected event prop scale")
local origin=CFrame.new(bounds.Position-bounds.UpVector*size.Y/2)*(bounds-bounds.Position)
local prefix=modelName.."__"
local found={}
local count=0
for _,piece in copy:GetDescendants() do
 if piece:IsA("BasePart") then
  piece.CFrame=origin:ToObjectSpace(piece.CFrame)
  piece.Anchored=true;piece.CanCollide=false;piece.CanTouch=false;piece.CanQuery=false
  if piece:IsA("MeshPart") then
   local node=piece
   local component
   while node~=copy do
    local candidate=node.Name:gsub("_Node$","")
    if candidate:sub(1,#prefix)==prefix then component=candidate;break end
    node=node.Parent
   end
   assert(component,"Selected GLB does not match event asset "..modelName..": "..piece.Name)
   assert(not found[component],"Duplicate event mesh component "..component)
   found[component]=true
   count+=1
  end
 end
end
assert(count>0,"No MeshParts in imported model")
copy.PrimaryPart=nil
copy.WorldPivot=CFrame.identity
copy.Parent=folder
folder.Parent=storage
print("Prepared event template",modelName,count,"meshes. Save this place; verify its bottom rests on terrain in Play mode.")
