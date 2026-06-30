-- Client: builds the HUD, shows round/notify messages, and reports whether
-- the local player can currently SEE SCP-173 (the heart of the freeze mechanic).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- ---- HUD -----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "SCPHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function label(name, size, pos, anchor, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Size = size
	l.Position = pos
	l.AnchorPoint = anchor
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.4
	l.TextScaled = true
	l.Text = ""
	l.Parent = gui
	return l
end

local status = label("Status", UDim2.fromScale(0.6, 0.08), UDim2.fromScale(0.5, 0.06), Vector2.new(0.5, 0.5), Color3.fromRGB(235, 235, 235))
local clearance = label("Clearance", UDim2.fromScale(0.25, 0.05), UDim2.new(0, 16, 1, -16), Vector2.new(0, 1), Color3.fromRGB(120, 200, 255))
clearance.TextXAlignment = Enum.TextXAlignment.Left
local toast = label("Toast", UDim2.fromScale(0.5, 0.06), UDim2.fromScale(0.5, 0.18), Vector2.new(0.5, 0.5), Color3.fromRGB(255, 210, 120))

Net.event("RoundState").OnClientEvent:Connect(function(text)
	status.Text = text
end)

local toastToken = 0
Net.event("Notify").OnClientEvent:Connect(function(text)
	toast.Text = text
	toastToken += 1
	local mine = toastToken
	task.delay(2.5, function()
		if toastToken == mine then
			toast.Text = ""
		end
	end)
end)

local function updateClearance()
	local role = player:GetAttribute("Role") or "Spectator"
	clearance.Text = string.upper(role) .. "  •  CLEARANCE LVL " .. (player:GetAttribute("Clearance") or 0)
end
player:GetAttributeChangedSignal("Clearance"):Connect(updateClearance)
player:GetAttributeChangedSignal("Role"):Connect(updateClearance)
updateClearance()

-- ---- observation reporting ----------------------------------------------
local observe = Net.event("Observe")
local acc = 0
local lastSent: boolean? = nil

RunService.RenderStepped:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0

	local facility = workspace:FindFirstChild("Facility")
	local scp = facility and facility:FindFirstChild("SCP173")
	local seeing = false

	if scp and scp.PrimaryPart then
		local char = player.Character
		local head = char and char:FindFirstChild("Head")
		if head then
			local base = scp.PrimaryPart
			local toScp = base.Position - camera.CFrame.Position
			-- roughly in front of the camera and not too far
			if toScp.Magnitude < 250 and camera.CFrame.LookVector:Dot(toScp.Unit) > 0.35 then
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { char, scp }
				local hit = workspace:Raycast(head.Position, base.Position - head.Position, params)
				seeing = hit == nil -- nothing blocking the line of sight
			end
		end
	end

	-- Send on change, and keep refreshing while seeing so the server's grace
	-- window stays alive.
	if seeing ~= lastSent or seeing then
		observe:FireServer(seeing)
		lastSent = seeing
	end
end)
