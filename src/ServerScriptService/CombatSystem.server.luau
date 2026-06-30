-- Processes Security pistol fire: validates the shooter, raycasts toward the
-- reported aim point, damages Class-D, draws a tracer, and awards Kills.

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local fire = Net.event("Fire")
local lastShot: { [Player]: number } = {}

local function tracer(from: Vector3, to: Vector3)
	local dist = (to - from).Magnitude
	if dist < 0.1 then
		return
	end
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 230, 130)
	beam.Size = Vector3.new(0.15, 0.15, dist)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -dist / 2)
	beam.Parent = workspace
	Debris:AddItem(beam, 0.08)
end

fire.OnServerEvent:Connect(function(player, aimPoint)
	if typeof(aimPoint) ~= "Vector3" then
		return
	end

	local char = player.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	if not tool or not tool:GetAttribute("Weapon") then
		return -- not holding a weapon: ignore
	end

	local cooldown = tool:GetAttribute("Cooldown") or 0.4
	local now = os.clock()
	if lastShot[player] and now - lastShot[player] < cooldown then
		return
	end
	lastShot[player] = now

	local head = char:FindFirstChild("Head")
	if not head then
		return
	end

	local origin = head.Position
	local range = tool:GetAttribute("Range") or 120
	local direction = aimPoint - origin
	if direction.Magnitude > range then
		direction = direction.Unit * range
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local result = workspace:Raycast(origin, direction, params)

	local hitPoint = result and result.Position or (origin + direction)
	tracer(origin, hitPoint)

	if not result or not result.Instance then
		return
	end

	local victimChar = result.Instance:FindFirstAncestorWhichIsA("Model")
	local victim = victimChar and Players:GetPlayerFromCharacter(victimChar)
	if not victim then
		return
	end

	-- Guards only harm active Class-D
	if victim:GetAttribute("Role") ~= "D-Class" or victim:GetAttribute("Escaped") then
		return
	end
	local hum = victimChar:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end

	local damage = tool:GetAttribute("Damage") or 34
	hum:TakeDamage(damage)
	if hum.Health <= 0 then
		local stats = player:FindFirstChild("leaderstats")
		if stats and stats:FindFirstChild("Kills") then
			stats.Kills.Value += 1
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	lastShot[p] = nil
end)
