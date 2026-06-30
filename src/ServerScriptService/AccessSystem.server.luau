-- Handles keycard pickups and keycard-gated sliding doors.
-- Doors open by tweening their slab down into the floor.

local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local notify = Net.event("Notify")

workspace:WaitForChild("Facility")

local function setSlab(model, open)
	local slab = model.PrimaryPart
	if not slab then
		return
	end
	local closedY = model:GetAttribute("ClosedY")
	local y = open and (closedY - (Config.DoorHeight + 1)) or closedY
	slab.CanCollide = not open
	TweenService
		:Create(slab, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(slab.Position.X, y, slab.Position.Z),
		})
		:Play()
end

local function setupDoor(model)
	model:GetAttributeChangedSignal("Open"):Connect(function()
		setSlab(model, model:GetAttribute("Open"))
	end)

	if model:GetAttribute("IsBreach") then
		return -- breach doors are opened by the RoundManager, not by players
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = "Door — Lvl " .. tostring(model:GetAttribute("RequiredLevel"))
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart

	prompt.Triggered:Connect(function(player)
		if model:GetAttribute("Open") then
			return
		end
		local req = model:GetAttribute("RequiredLevel") or 0
		if (player:GetAttribute("Clearance") or 0) >= req then
			model:SetAttribute("Open", true)
			task.delay(4, function()
				if model and model.Parent then
					model:SetAttribute("Open", false)
				end
			end)
		else
			notify:FireClient(player, "ACCESS DENIED — Requires Clearance Lvl " .. req)
		end
	end)
end

local function setupKeycard(card)
	local level = card:GetAttribute("Level") or 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take"
	prompt.ObjectText = "Keycard — Lvl " .. level
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = card

	prompt.Triggered:Connect(function(player)
		if (player:GetAttribute("Clearance") or 0) < level then
			player:SetAttribute("Clearance", level)
		end
		notify:FireClient(player, "Picked up Keycard Level " .. level)
	end)
end

for _, model in ipairs(CollectionService:GetTagged("Door")) do
	setupDoor(model)
end
CollectionService:GetInstanceAddedSignal("Door"):Connect(setupDoor)

for _, card in ipairs(CollectionService:GetTagged("Keycard")) do
	setupKeycard(card)
end
CollectionService:GetInstanceAddedSignal("Keycard"):Connect(setupKeycard)
