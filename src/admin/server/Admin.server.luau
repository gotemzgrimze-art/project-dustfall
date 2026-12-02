local Replicated=game:GetService("ReplicatedStorage")
local folder=Instance.new("Folder")
folder.Name="DustfallAdmin"
folder.Parent=Replicated
local request=Instance.new("RemoteFunction")
request.Name="AdminRequest"
request.Parent=folder
require(script.Parent.AdminCommandService).start(request)
