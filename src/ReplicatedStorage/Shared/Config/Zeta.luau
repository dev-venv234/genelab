--!strict
-- ZETA LABS: company name, staff ID badge and the security checkpoint guard. All numbers live here.
local Zeta = {}

Zeta.Company = "ZETA LABS"
Zeta.Division = "GENETIC RESEARCH DIVISION"

Zeta.Checkpoint = {
	ScanRadius = 17, -- studs from the guard before he asks to see your ID
	PollSeconds = 0.4,
	TurnSeconds = 0.5,
	BeamSeconds = 1.6, -- how long the scanner beam stays on
	SpeechSeconds = 5,
	AskLine = "Hold it right there. Show me your ZETA LABS ID.",
	IssueLine = "No ID on file. Here, take a new one. Keep it safe.",
	GrantedLine = "ID verified. Welcome to ZETA LABS, %s.", -- %s = display name
}

-- Clearance by Lab Level (first entry whose MinLevel is reached wins, checked from the top).
Zeta.Clearances = {
	{ MinLevel = 8, Name = "DIRECTOR", Color = Color3.fromRGB(255, 210, 90) },
	{ MinLevel = 6, Name = "SENIOR SCIENTIST", Color = Color3.fromRGB(255, 150, 90) },
	{ MinLevel = 4, Name = "RESEARCHER", Color = Color3.fromRGB(120, 230, 160) },
	{ MinLevel = 2, Name = "TECHNICIAN", Color = Color3.fromRGB(110, 200, 255) },
	{ MinLevel = 1, Name = "TRAINEE", Color = Color3.fromRGB(200, 210, 225) },
}

-- Strength rating shown on the badge: purely a display of how far the player has come.
Zeta.Strength = { PerLabLevel = 100, PerWin = 10, PerCreature = 15, PerGene = 2 }

-- Animations (Roblox's standard R15 emotes) and the prop the player holds up while being scanned.
Zeta.Anim = { Idle = "rbxassetid://507766666", Wave = "rbxassetid://507770239", Point = "rbxassetid://507770453" }
Zeta.HeldCard = { Size = Vector3.new(1.6, 1.0, 0.06), Offset = CFrame.new(0, -0.35, -0.55) }

-- Decorative ZETA LABS drones. Purely visual, client-side, never collidable. Phone mode gets fewer.
Zeta.Drones = {
	HallCount = 10,
	PhoneHallCount = 4,
	ArenaCount = 5,
	PhoneArenaCount = 2,
	Hall = { Min = Vector3.new(-105, 30, -235), Max = Vector3.new(105, 115, 625) }, -- air space inside the main hall
	Arena = { Center = Vector3.new(-214, 0, -32), MinRadius = 52, MaxRadius = 76, MinY = 64, MaxY = 74 }, -- orbit lane inside the stadium roof
	Speed = { 14, 26 }, -- studs per second
	TurnRate = 1.6, -- how sharply they steer
	BobHeight = 0.5,
	RotorSpin = 40, -- radians per second
	ActiveDistance = 320, -- drones further than this from the camera are frozen/hidden
	Color = Color3.fromRGB(34, 40, 52),
	Glow = Color3.fromRGB(70, 225, 255),
}

-- ZETA scooters: take one from a dock, ride faster, get off with a button / X. Cosmetic transport only: no gameplay effect.
Zeta.Scooter = {
	Speed = 34, -- walking is 16
	JumpHeight = 2.2,
	HipBoost = 0.35, -- lifts the character onto the deck
	TakeCooldown = 1.0,
	CheckSeconds = 0.5, -- how often riders are checked against the "no scooters here" rules
	DismountKey = Enum.KeyCode.X,
	PromptDistance = 18,
	RideAnimation = "rbxassetid://507766666", -- standing idle pose, so legs don't "run" on the deck
	Blocked = {
		Busy = "You can't ride while queued or in a fight.",
		Wild = "Scooters stay in the lab. Parked it.",
		Spectating = "Parked your scooter to spectate.",
		Controlling = "Parked your scooter.",
	},
}

Zeta.Card = { ShowSeconds = 7, FirstShowSeconds = 9 }

function Zeta.ClearanceFor(level: number): { Name: string, Color: Color3 }
	for _, c in Zeta.Clearances do
		if level >= c.MinLevel then
			return c
		end
	end
	return Zeta.Clearances[#Zeta.Clearances]
end

return Zeta
