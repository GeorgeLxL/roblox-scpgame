--!strict
-- Tiny networking helper. The server creates RemoteEvents on demand;
-- the client waits for them. Both sides call Net.event("Name").

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

local folder: Folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: string): RemoteEvent
	if RunService:IsServer() then
		local e = folder:FindFirstChild(name)
		if not e then
			e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
		return e :: RemoteEvent
	else
		return folder:WaitForChild(name) :: RemoteEvent
	end
end

return Net
