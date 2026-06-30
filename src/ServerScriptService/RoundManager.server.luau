-- Drives the game loop: intermission -> spawn D-class -> breach -> escape/death.
-- Awards an "Escapes" leaderstat for reaching the exit.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local Teams = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Net = require(ReplicatedStorage:WaitForChild("Net"))

local facility = workspace:WaitForChild("Facility")
local spawnPad = facility:WaitForChild("DClassSpawn")
local exitZone = facility:WaitForChild("ExitZone")
local scp = facility:WaitForChild("SCP173")
local breachDoor = CollectionService:GetTagged("BreachDoor")[1]

local roundState = Net.event("RoundState")
local notify = Net.event("Notify")

local function broadcast(text: string)
	roundState:FireAllClients(text)
end

-- ---- lighting moods ------------------------------------------------------
local orig = {
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
}
-- Looping alarm siren. Drop your own audio asset into the SoundId below to
-- enable it (left blank so the game never errors on a missing/moderated asset).
local siren = Instance.new("Sound")
siren.Name = "BreachSiren"
siren.Looped = true
siren.Volume = 0.5
siren.SoundId = "" -- e.g. "rbxassetid://1234567890"
siren.Parent = SoundService

local pulsing = false
local function breachLighting()
	Lighting.OutdoorAmbient = Color3.fromRGB(45, 5, 5)
	Lighting.Brightness = 1
	Lighting.ClockTime = 0
	if siren.SoundId ~= "" then
		siren:Play()
	end
	pulsing = true
	task.spawn(function()
		local bright = true
		while pulsing do
			Lighting.Ambient = bright and Color3.fromRGB(95, 8, 8) or Color3.fromRGB(28, 3, 3)
			bright = not bright
			task.wait(0.5)
		end
	end)
end
local function restoreLighting()
	pulsing = false
	siren:Stop()
	Lighting.Ambient = orig.Ambient
	Lighting.OutdoorAmbient = orig.OutdoorAmbient
	Lighting.Brightness = orig.Brightness
	Lighting.ClockTime = orig.ClockTime
end

-- ---- player setup --------------------------------------------------------
local function setupPlayer(player: Player)
	player:SetAttribute("InRound", false)
	player:SetAttribute("Escaped", false)
	player:SetAttribute("Clearance", 0)
	player:SetAttribute("Role", "Spectator")

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player

	local escapes = Instance.new("IntValue")
	escapes.Name = "Escapes"
	escapes.Parent = stats

	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Parent = stats

	local clearance = Instance.new("IntValue")
	clearance.Name = "Clearance"
	clearance.Parent = stats

	player:GetAttributeChangedSignal("Clearance"):Connect(function()
		clearance.Value = player:GetAttribute("Clearance") or 0
	end)

	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
		hum.Died:Connect(function()
			player:SetAttribute("InRound", false)
		end)
	end)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	setupPlayer(p)
end

-- ---- roles & teams -------------------------------------------------------
local function ensureTeam(name: string, color: BrickColor): Team
	local t = Teams:FindFirstChild(name)
	if not t then
		t = Instance.new("Team")
		t.Name = name
		t.AutoAssignable = false
		t.TeamColor = color
		t.Parent = Teams
	end
	return t :: Team
end

local teamD = ensureTeam("Class-D", BrickColor.new("Bright orange"))
local teamSci = ensureTeam("Scientist", BrickColor.new("Institutional white"))
local teamSec = ensureTeam("Security", BrickColor.new("Bright blue"))

local ROLES = {
	["D-Class"] = { clearance = 0, pos = spawnPad.Position + Vector3.new(0, 4, 0), team = teamD, objective = "Reach the EXIT alive." },
	["Scientist"] = { clearance = 1, pos = Vector3.new(70, 4, 0), team = teamSci, objective = "Escape the breach via the EXIT." },
	["Security"] = { clearance = 3, pos = Vector3.new(155, 4, 8), team = teamSec, weapon = true, objective = "Stop the Class-D. Survive SCP-173." },
}

local function givePistol(player: Player)
	local tool = Instance.new("Tool")
	tool.Name = "Pistol"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool:SetAttribute("Weapon", true)
	tool:SetAttribute("Damage", 34)
	tool:SetAttribute("Range", 120)
	tool:SetAttribute("Cooldown", 0.4)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(1, 1, 3)
	handle.Color = Color3.fromRGB(30, 30, 35)
	handle.Material = Enum.Material.Metal
	handle.Parent = tool

	tool.Parent = player:WaitForChild("Backpack")
end

local function shuffle(t)
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
end

local function assignRoles(players)
	local list = table.clone(players)
	shuffle(list)
	local n = #list
	local sec = (n >= 2) and math.max(1, math.floor(n * 0.25)) or 0
	local sci = (n >= 4) and math.max(1, math.floor(n * 0.2)) or 0
	while (sec + sci) >= n do -- always leave at least one Class-D
		if sci > 0 then
			sci -= 1
		elseif sec > 0 then
			sec -= 1
		else
			break
		end
	end
	local roles = {}
	for i, p in ipairs(list) do
		if i <= sec then
			roles[p] = "Security"
		elseif i <= sec + sci then
			roles[p] = "Scientist"
		else
			roles[p] = "D-Class"
		end
	end
	return roles
end

local function spawnPlayer(player: Player, role: string)
	local info = ROLES[role]
	player:SetAttribute("Role", role)
	player:SetAttribute("Clearance", info.clearance)
	player:SetAttribute("Escaped", false)
	player.Team = info.team
	player.Neutral = false

	player:LoadCharacter()
	local char = player.Character or player.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart")
	local offset = Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
	hrp.CFrame = CFrame.new(info.pos + offset)

	if info.weapon then
		givePistol(player)
	end
	player:SetAttribute("InRound", true)
	notify:FireClient(player, "You are " .. role .. " — " .. info.objective)
end

-- ---- escape detection ----------------------------------------------------
exitZone.Touched:Connect(function(hit)
	local player = Players:GetPlayerFromCharacter(hit.Parent)
	if not player or not player:GetAttribute("InRound") or player:GetAttribute("Escaped") then
		return
	end
	-- only escapee roles win by reaching the exit
	local role = player:GetAttribute("Role")
	if role ~= "D-Class" and role ~= "Scientist" then
		return
	end
	player:SetAttribute("Escaped", true)
	player:SetAttribute("InRound", false)
	local stats = player:FindFirstChild("leaderstats")
	if stats and stats:FindFirstChild("Escapes") then
		stats.Escapes.Value += 1
	end
	notify:FireClient(player, "You ESCAPED. +1")
	broadcast(player.Name .. " escaped the facility!")
end)

-- ---- main loop -----------------------------------------------------------
task.spawn(function()
	while true do
		scp:SetAttribute("Active", false)
		if breachDoor then
			breachDoor:SetAttribute("Open", false)
		end
		restoreLighting()

		if #Players:GetPlayers() == 0 then
			broadcast("Waiting for players...")
			task.wait(2)
			continue
		end

		for i = Config.Round.Intermission, 1, -1 do
			broadcast("Next breach drill in " .. i .. "...")
			task.wait(1)
		end

		local roundPlayers = Players:GetPlayers()
		local roles = assignRoles(roundPlayers)
		for _, p in ipairs(roundPlayers) do
			spawnPlayer(p, roles[p])
		end
		broadcast("Containment failing... D-class & Scientists, reach the EXIT.")

		for i = Config.Round.BreachDelay, 1, -1 do
			if i <= 5 then
				broadcast("BREACH IN " .. i .. "...")
			end
			task.wait(1)
		end

		if breachDoor then
			breachDoor:SetAttribute("Open", true)
		end
		scp:SetAttribute("Active", true)
		breachLighting()
		broadcast("!! CONTAINMENT BREACH !! SCP-173 is loose — RUN!")

		-- the round resolves once no escapees (D-Class / Scientist) are left in play
		local elapsed = 0
		while elapsed < Config.Round.MaxTime do
			task.wait(1)
			elapsed += 1
			local escapeesLeft = 0
			for _, p in ipairs(Players:GetPlayers()) do
				if p:GetAttribute("InRound") then
					local role = p:GetAttribute("Role")
					if role == "D-Class" or role == "Scientist" then
						escapeesLeft += 1
					end
				end
			end
			if escapeesLeft == 0 then
				break
			end
		end

		scp:SetAttribute("Active", false)
		restoreLighting()
		broadcast("Round over. Recontaining SCP-173...")
		task.wait(4)
	end
end)
