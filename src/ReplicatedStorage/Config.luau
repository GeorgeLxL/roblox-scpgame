--!strict
-- Shared tuning values for the SCP facility game.
-- Edit numbers here to retune the game without touching logic.

local Config = {}

-- Map / geometry
Config.WallHeight = 16
Config.WallThickness = 2
Config.DoorwayWidth = 10
Config.DoorHeight = 12

-- Round pacing (seconds)
Config.Round = {
	Intermission = 8, -- lobby time between rounds
	BreachDelay = 25, -- time after spawn before SCP-173 breaches
	MaxTime = 180, -- hard cap on a round
}

-- SCP-173 behaviour
Config.SCP173 = {
	WalkSpeed = 30, -- studs/sec when not observed (player default is 16)
	ObserveGrace = 0.25, -- if a living player reported "seeing" within this window, it freezes
	KillRange = 6.5, -- distance at which it snaps a player's neck
}

Config.MaxClearance = 3

return Config
