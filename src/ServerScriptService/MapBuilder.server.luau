-- Builds the SCP facility out of parts at runtime (no manual F3X needed).
-- Everything is created inside one folder, tagged, then parented to Workspace
-- LAST so that other systems can safely WaitForChild("Facility") and find tags.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))

local H = Config.WallHeight
local T = Config.WallThickness
local GAP = Config.DoorwayWidth
local DOOR_H = Config.DoorHeight

local WALL_COLOR = Color3.fromRGB(96, 100, 108)
local FLOOR_COLOR = Color3.fromRGB(58, 60, 66)
local CEIL_COLOR = Color3.fromRGB(40, 42, 47)

local facility = Instance.new("Folder")
facility.Name = "Facility"

local function makePart(size: Vector3, pos: Vector3, color: Color3, name: string, parent: Instance, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.Position = pos
	p.Color = color
	p.Material = material or Enum.Material.Concrete
	p.Name = name
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Build a rectangular room centred at (cx, cz) with walls/floor/ceiling.
-- `doorways` is a list of sides ("+x","-x","+z","-z") that get a centred gap.
local function buildRoom(name: string, cx: number, cz: number, w: number, d: number, doorways: { string })
	local room = Instance.new("Folder")
	room.Name = name
	room.Parent = facility

	makePart(Vector3.new(w, 1, d), Vector3.new(cx, -0.5, cz), FLOOR_COLOR, "Floor", room)
	makePart(Vector3.new(w, 1, d), Vector3.new(cx, H + 0.5, cz), CEIL_COLOR, "Ceiling", room)

	-- ceiling light(s) so the enclosed rooms aren't pitch black
	local lightsX = math.max(1, math.floor(w / 40))
	for i = 1, lightsX do
		local lx = cx - w / 2 + (i - 0.5) * (w / lightsX)
		local fixture = makePart(Vector3.new(4, 0.4, 4), Vector3.new(lx, H - 0.4, cz), Color3.fromRGB(245, 245, 230), "Light", room, Enum.Material.Neon)
		fixture.CanCollide = false
		local light = Instance.new("PointLight")
		light.Brightness = 1.6
		light.Range = 34
		light.Color = Color3.fromRGB(255, 248, 224)
		light.Parent = fixture
	end

	local function hasDoor(side: string): boolean
		for _, s in ipairs(doorways) do
			if s == side then
				return true
			end
		end
		return false
	end

	-- +Z / -Z walls run along the X axis (thin in Z)
	for _, info in ipairs({ { s = "+z", zc = cz + d / 2 }, { s = "-z", zc = cz - d / 2 } }) do
		if hasDoor(info.s) then
			local segW = (w - GAP) / 2
			makePart(Vector3.new(segW, H, T), Vector3.new(cx - (w + GAP) / 4, H / 2, info.zc), WALL_COLOR, "Wall", room)
			makePart(Vector3.new(segW, H, T), Vector3.new(cx + (w + GAP) / 4, H / 2, info.zc), WALL_COLOR, "Wall", room)
			makePart(Vector3.new(GAP, H - DOOR_H, T), Vector3.new(cx, DOOR_H + (H - DOOR_H) / 2, info.zc), WALL_COLOR, "Lintel", room)
		else
			makePart(Vector3.new(w, H, T), Vector3.new(cx, H / 2, info.zc), WALL_COLOR, "Wall", room)
		end
	end

	-- +X / -X walls run along the Z axis (thin in X)
	for _, info in ipairs({ { s = "+x", xc = cx + w / 2 }, { s = "-x", xc = cx - w / 2 } }) do
		if hasDoor(info.s) then
			local segD = (d - GAP) / 2
			makePart(Vector3.new(T, H, segD), Vector3.new(info.xc, H / 2, cz - (d + GAP) / 4), WALL_COLOR, "Wall", room)
			makePart(Vector3.new(T, H, segD), Vector3.new(info.xc, H / 2, cz + (d + GAP) / 4), WALL_COLOR, "Wall", room)
			makePart(Vector3.new(T, H - DOOR_H, GAP), Vector3.new(info.xc, DOOR_H + (H - DOOR_H) / 2, cz), WALL_COLOR, "Lintel", room)
		else
			makePart(Vector3.new(T, H, d), Vector3.new(info.xc, H / 2, cz), WALL_COLOR, "Wall", room)
		end
	end

	return room
end

-- A sliding keycard / breach door that fills a doorway gap.
local function makeDoor(name: string, pos: Vector3, size: Vector3, requiredLevel: number, isBreach: boolean)
	local model = Instance.new("Model")
	model.Name = name

	-- The whole slab is tinted by required clearance so it reads at a glance.
	-- (Kept as one part so it slides cleanly as a single PrimaryPart.)
	local slabColor = isBreach and Color3.fromRGB(200, 30, 30)
		or (requiredLevel >= 3 and Color3.fromRGB(170, 70, 70))
		or (requiredLevel >= 1 and Color3.fromRGB(70, 110, 180))
		or Color3.fromRGB(90, 170, 110)
	local slab = makePart(size, pos, slabColor, "Slab", model, Enum.Material.DiamondPlate)
	model.PrimaryPart = slab

	model:SetAttribute("RequiredLevel", requiredLevel)
	model:SetAttribute("IsBreach", isBreach)
	model:SetAttribute("Open", false)
	model:SetAttribute("ClosedY", pos.Y)
	model.Parent = facility

	CollectionService:AddTag(model, "Door")
	if isBreach then
		CollectionService:AddTag(model, "BreachDoor")
	end
	return model
end

local function makeKeycard(x: number, z: number, level: number)
	local pedestal = makePart(Vector3.new(3, 4, 3), Vector3.new(x, 2, z), Color3.fromRGB(45, 47, 52), "Pedestal", facility, Enum.Material.Metal)
	local color = level >= 3 and Color3.fromRGB(220, 70, 70) or Color3.fromRGB(80, 150, 230)
	local card = makePart(Vector3.new(2, 0.3, 3), Vector3.new(x, 4.4, z), color, "Keycard", facility, Enum.Material.Neon)
	card.CanCollide = false
	card:SetAttribute("Level", level)
	CollectionService:AddTag(card, "Keycard")
	return card
end

-- ---- Layout -------------------------------------------------------------
-- Spawn room <-(free door)-> Corridor <-(L3 door)-> Exit room
--   Corridor branches to: SCP-173 chamber (breach door) and Keycard room (free)

buildRoom("SpawnRoom", 0, 0, 40, 40, { "+x" })
buildRoom("Corridor", 70, 0, 100, 16, { "-x", "+x", "+z", "-z" })
buildRoom("ChamberSCP173", 70, 28, 30, 40, { "-z" })
buildRoom("KeycardRoom", 70, -28, 30, 40, { "+z" })
buildRoom("ExitRoom", 140, 0, 40, 40, { "-x" })

makeDoor("Door_SpawnToHall", Vector3.new(20, DOOR_H / 2, 0), Vector3.new(1, DOOR_H, GAP), 0, false)
makeDoor("Door_HallToExit", Vector3.new(120, DOOR_H / 2, 0), Vector3.new(1, DOOR_H, GAP), 3, false)
makeDoor("Door_HallToKeycards", Vector3.new(70, DOOR_H / 2, -8), Vector3.new(GAP, DOOR_H, 1), 0, false)
makeDoor("Door_Breach", Vector3.new(70, DOOR_H / 2, 8), Vector3.new(GAP, DOOR_H, 1), 99, true)

makeKeycard(64, -36, 1)
makeKeycard(76, -36, 3)

-- D-class spawn pad
local spawn = Instance.new("SpawnLocation")
spawn.Name = "DClassSpawn"
spawn.Anchored = true
spawn.Size = Vector3.new(14, 1, 14)
spawn.Position = Vector3.new(0, 0.5, 0)
spawn.Color = Color3.fromRGB(200, 150, 40)
spawn.Material = Enum.Material.Metal
spawn.Neutral = true
spawn.Parent = facility

-- Exit zone
local exit = makePart(Vector3.new(20, 1, 20), Vector3.new(140, 0.6, 0), Color3.fromRGB(60, 220, 90), "ExitZone", facility, Enum.Material.Neon)
exit.CanCollide = false
exit.Transparency = 0.35

-- SCP-173 spawn marker (invisible)
local marker = makePart(Vector3.new(1, 1, 1), Vector3.new(70, 0.5, 28), Color3.new(1, 1, 1), "SCP173Spawn", facility)
marker.Transparency = 1
marker.CanCollide = false

facility.Parent = workspace
print("[MapBuilder] Facility built.")
