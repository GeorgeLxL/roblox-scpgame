-- When the player equips a weapon tool, clicking fires a shot toward the
-- mouse aim point. Aim resolution is the client's job; the server validates.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local fire = Net.event("Fire")

local hooked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or not tool:GetAttribute("Weapon") or hooked[tool] then
		return
	end
	hooked[tool] = true -- a tool re-enters the character on every equip; only hook once
	tool.Activated:Connect(function()
		fire:FireServer(mouse.Hit.Position)
	end)
end

local function hookCharacter(char: Model)
	char.ChildAdded:Connect(hookTool)
	for _, child in ipairs(char:GetChildren()) do
		hookTool(child)
	end
end

if player.Character then
	hookCharacter(player.Character)
end
player.CharacterAdded:Connect(hookCharacter)
