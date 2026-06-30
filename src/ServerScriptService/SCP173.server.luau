-- SCP-173: builds the statue and runs its "moves only when unobserved" AI.
-- The RoundManager toggles the model's "Active" attribute to enable/contain it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local facility = workspace:WaitForChild("Facility")
local marker = facility:WaitForChild("SCP173Spawn")
local spawnPos = Vector3.new(marker.Position.X, 4, marker.Position.Z)
local STATUE_COLOR = Color3.fromRGB(150, 140, 122)

local function buildStatue()
	local model = Instance.new("Model")
	model.Name = "SCP173"

	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.Size = Vector3.new(4, 8, 3)
	base.Color = STATUE_COLOR
	base.Material = Enum.Material.Concrete
	base.CFrame = CFrame.new(spawnPos)
	base.Parent = model
	model.PrimaryPart = base

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.Size = Vector3.new(3, 3, 2.5)
	head.Color = STATUE_COLOR
	head.Material = Enum.Material.Concrete
	head.CFrame = CFrame.new(spawnPos + Vector3.new(0, 5.5, 0))
	head.Parent = model

	for _, ex in ipairs({ -0.7, 0.7 }) do
		local eye = Instance.new("Part")
		eye.Anchored = true
		eye.Size = Vector3.new(0.5, 0.6, 0.3)
		eye.Color = Color3.fromRGB(15, 15, 15)
		eye.Material = Enum.Material.SmoothPlastic
		eye.CFrame = CFrame.new(spawnPos + Vector3.new(ex, 5.7, -1.3))
		eye.Parent = model
	end

	model:SetAttribute("Active", false)
	model.Parent = facility
	return model
end

local scp = buildStatue()
local base = scp.PrimaryPart

-- ---- observation: clients report when they can see it -------------------
local lastSeen: { [Player]: number } = {}
Net.event("Observe").OnServerEvent:Connect(function(player, seeing)
	if seeing == true then
		lastSeen[player] = os.clock()
	end
end)
Players.PlayerRemoving:Connect(function(p)
	lastSeen[p] = nil
end)

local function isPlayerActiveTarget(player: Player): boolean
	if not player:GetAttribute("InRound") or player:GetAttribute("Escaped") then
		return false
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function isObserved(): boolean
	local now = os.clock()
	for player, t in pairs(lastSeen) do
		if now - t <= Config.SCP173.ObserveGrace and isPlayerActiveTarget(player) then
			return true
		end
	end
	return false
end

local function nearestTarget(): (Model?, number?)
	local best, bestDist
	for _, player in ipairs(Players:GetPlayers()) do
		if isPlayerActiveTarget(player) then
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local d = (hrp.Position - base.Position).Magnitude
				if not bestDist or d < bestDist then
					best, bestDist = char, d
				end
			end
		end
	end
	return best, bestDist
end

-- ---- navigation ----------------------------------------------------------
-- A background loop recomputes a path to the nearest player; Heartbeat just
-- follows the cached waypoints. We keep a fixed Y so the statue glides along
-- the (single, flat) facility floor instead of dipping to waypoint height.
local fixedY = spawnPos.Y
local agentParams = {
	AgentRadius = 3,
	AgentHeight = 9,
	AgentCanJump = false,
	WaypointSpacing = 4,
}
local waypoints: { Vector3 } = {}
local wpIndex = 1

task.spawn(function()
	while true do
		task.wait(0.4)
		if not scp:GetAttribute("Active") then
			continue
		end
		local target = nearestTarget()
		local hrp = target and target:FindFirstChild("HumanoidRootPart")
		if not hrp then
			continue
		end
		local path = PathfindingService:CreatePath(agentParams)
		local ok = pcall(function()
			path:ComputeAsync(base.Position, hrp.Position)
		end)
		local list = {}
		if ok and path.Status == Enum.PathStatus.Success then
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(list, w.Position)
			end
		else
			list = { hrp.Position } -- straight-line fallback if no path
		end
		waypoints = list
		wpIndex = 1
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not scp:GetAttribute("Active") or isObserved() then
		return
	end
	local target, dist = nearestTarget()
	if not target or not dist then
		return
	end

	if dist < Config.SCP173.KillRange then
		local hum = target:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = 0
		end
		return
	end

	local cur = base.Position
	local goalPoint: Vector3? = nil

	-- advance past waypoints we've already reached, then aim at the next one
	while wpIndex <= #waypoints do
		local wp = waypoints[wpIndex]
		local flat = Vector3.new(wp.X, fixedY, wp.Z)
		if (Vector3.new(flat.X, 0, flat.Z) - Vector3.new(cur.X, 0, cur.Z)).Magnitude < 3 then
			wpIndex += 1
		else
			goalPoint = flat
			break
		end
	end

	-- fall back to heading straight at the target once the path is exhausted
	if not goalPoint then
		local hrp = target:FindFirstChild("HumanoidRootPart")
		if hrp then
			goalPoint = Vector3.new(hrp.Position.X, fixedY, hrp.Position.Z)
		end
	end
	if not goalPoint then
		return
	end

	local delta = goalPoint - cur
	if delta.Magnitude > 0.05 then
		local step = math.min(Config.SCP173.WalkSpeed * dt, delta.Magnitude)
		local newPos = cur + delta.Unit * step
		scp:PivotTo(CFrame.lookAt(newPos, goalPoint))
	end
end)

-- snap back to the chamber whenever it is contained
scp:GetAttributeChangedSignal("Active"):Connect(function()
	if not scp:GetAttribute("Active") then
		waypoints = {}
		wpIndex = 1
		scp:PivotTo(CFrame.new(spawnPos))
	end
end)
