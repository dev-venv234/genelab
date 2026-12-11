--!strict
-- Every biome's layout and spawn rules (Stage E: the Jungle; Stage G adds the rest).
-- Coordinates are world studs. The jungle runs from the Jungle Gate (Z -255) deeper along -Z.
-- Zone Rarities are weights for gene samples, drops and wild creature genes.
local Biomes = {}

Biomes.Jungle = {
	Id = "jungle",
	Attr = "Jungle", -- workspace attribute prefix (JungleWeather, JungleBossAlive)
	Name = "The Jungle",
	Depth = 1, -- biome number (Hall of Fame "highest biome", lab window view)
	Bounds = { MinX = -560, MaxX = 560, ZStart = -255, ZEnd = -2050, Ceiling = 220 },
	EntranceZ = -255, -- past this Z you're in the jungle

	Zones = {
		{
			Name = "Outer",
			Title = "Outer Jungle",
			ZStart = -260,
			ZEnd = -640,
			Rarities = { Common = 1 },
			CreatureGenes = 2,
			CreatureCount = 10,
			SampleCount = 16,
			StatMultiplier = 1.0, -- wild creature HP + damage scale
			KillBiomass = 5,
		},
		{
			Name = "Mid",
			Title = "Mid Jungle",
			ZStart = -640,
			ZEnd = -1100,
			Rarities = { Uncommon = 70, Rare = 30 },
			CreatureGenes = 3,
			CreatureCount = 10,
			SampleCount = 14,
			StatMultiplier = 1.5,
			KillBiomass = 12,
		},
		{
			Name = "Deep",
			Title = "Deep Jungle",
			ZStart = -1100,
			ZEnd = -1700,
			Rarities = { Rare = 70, Epic = 30 },
			CreatureGenes = 4,
			CreatureCount = 9,
			SampleCount = 12,
			StatMultiplier = 2.2,
			KillBiomass = 25,
		},
		{
			Name = "Heart",
			Title = "The Heart",
			ZStart = -1700,
			ZEnd = -2040,
			Rarities = { Rare = 40, Epic = 60 },
			CreatureGenes = 4,
			CreatureCount = 3,
			SampleCount = 4,
			StatMultiplier = 2.6,
			KillBiomass = 35,
		},
	},

	-- The Heart's boss: guards the exclusive gene, long respawn.
	Boss = {
		Name = "Canopy Tyrant",
		Zone = "Heart",
		Lair = Vector3.new(-80, 0, -1890), -- Y is found from the ground
		Genes = { "claws", "muscle", "spines", "venom", "armor" },
		StatMultiplier = 3.2, -- HP + damage scale (normal Heart creatures use 2.6)
		ModelScale = 2.2,
		AggroRadius = 40,
		LeashRadius = 45, -- it never wanders further than this from its lair
		RespawnSeconds = 15 * 60,
		KillBiomass = 200,
		ExclusiveGeneId = "apex",
		ExclusiveGeneChance = 1, -- beating it always gives the Apex Crown
	},

	-- The river: control points from the spring (deep) to the lake (outer). Terrain + minimap use these.
	River = {
		Width = 24,
		Depth = 7,
		RapidsWidth = 15, -- narrower, rockier stretch (Mid)
		Points = {
			Vector3.new(-60, 0, -1640),
			Vector3.new(-170, 0, -1520),
			Vector3.new(-80, 0, -1360),
			Vector3.new(110, 0, -1220),
			Vector3.new(120, 0, -1100), -- the waterfall (cliff edge)
			Vector3.new(130, 0, -1000),
			Vector3.new(250, 0, -880),
			Vector3.new(200, 0, -730),
			Vector3.new(30, 0, -610),
			Vector3.new(-130, 0, -500),
			Vector3.new(-60, 0, -390),
			Vector3.new(140, 0, -340),
		},
		Rapids = { ZFrom = -1060, ZTo = -900 },
		Lake = { Center = Vector3.new(200, 0, -330), Radius = 55 },
	},

	-- Big terrain features (used by the terrain builder and the minimap).
	Cliff = { Z = -1100, Height = 34, Ramps = { { MinX = -490, MaxX = -420 }, { MinX = 390, MaxX = 460 } }, RampLength = 150 },
	Ravine = { From = Vector3.new(-560, 0, -870), To = Vector3.new(-90, 0, -900), Width = 30, Depth = 42 },
	Ridge = { Z = -1712, Thickness = 28, Height = 48, Gorge = { MinX = -245, MaxX = -200 } },

	-- Handcrafted points of interest. Walk within Radius to discover one (saved, shown on the minimap).
	Landmarks = {
		{ Id = "fence", Name = "Broken Perimeter Fence", Zone = "Outer", Position = Vector3.new(-170, 0, -300), Radius = 45 },
		{ Id = "outpost", Name = "Research Outpost Alpha", Zone = "Outer", Position = Vector3.new(-290, 0, -430), Radius = 50 },
		{ Id = "supply", Name = "Supply Drop Site", Zone = "Outer", Position = Vector3.new(330, 0, -530), Radius = 45 },
		{ Id = "ruins", Name = "Ancient Ruins", Zone = "Mid", Position = Vector3.new(-260, 0, -730), Radius = 60 },
		{ Id = "camp", Name = "Field Lab Camp", Zone = "Mid", Position = Vector3.new(400, 0, -760), Radius = 50 },
		{ Id = "bridge", Name = "Collapsed Bridge", Zone = "Mid", Position = Vector3.new(-310, 0, -880), Radius = 50 },
		{ Id = "tower", Name = "Observation Tower", Zone = "Mid", Position = Vector3.new(20, 0, -980), Radius = 45 },
		{ Id = "waterfall", Name = "Waterfall Cave", Zone = "Mid", Position = Vector3.new(120, 0, -1090), Radius = 50 },
		{ Id = "heli", Name = "Crashed Helicopter", Zone = "Deep", Position = Vector3.new(320, 0, -1390), Radius = 50 },
		{ Id = "caves", Name = "Glowshroom Caves", Zone = "Deep", Position = Vector3.new(-380, 0, -1400), Radius = 70 },
		{ Id = "heart", Name = "The Heart", Zone = "Heart", Position = Vector3.new(-80, 0, -1880), Radius = 90 },
	},
	LandmarkCheckSeconds = 1,

	-- Weather: one shared cycle for the whole server.
	Weather = {
		ClearMin = 240, -- seconds of clear weather between showers
		ClearMax = 480,
		RainMin = 70, -- seconds a shower lasts
		RainMax = 150,
		FadeSeconds = 6, -- lighting / sound fade in and out
	},

	-- Ambient sound (client, through the Ambient sound group; all free Creator Store sounds)
	Sounds = {
		Day = "rbxassetid://9112801967", -- jungle birds + insects loop (Outer / Mid)
		Deep = "rbxassetid://9114891426", -- darker insects + distant birds (Deep / Heart)
		Rain = "rbxassetid://5911952995", -- seamless rain loop
		Roar = "rbxassetid://116576934219692", -- distant roar, played now and then
		Waterfall = "rbxassetid://9120552550",
		AmbientVolume = 0.35,
		RainVolume = 0.55,
		RoarEverySeconds = { 70, 150 },
	},

	-- Minimap (client)
	Minimap = { SizePixels = 190, ShowUndiscovered = false },
}

------------------------------------------------------------------------
-- Stage F: the Biome Transit Station (in the Grand Hall, east of the Jungle Gate)
-- Unlock rule: WINS or the KEY MUTATION (own a creature with it, or have discovered it).
-- Stage G replaces each placeholder Arrival with the real biome.
------------------------------------------------------------------------
Biomes.Transit = {
	Station = { Center = Vector3.new(272, 0, -120), Radius = 90, Height = 62 },
	Entrance = { WallX = 121, CenterZ = -120, Width = 50, Height = 40 }, -- opening cut into the hall's east wall
	ArrivalSpot = Vector3.new(222, 0, -120), -- where you appear when you come back to the station
	JungleReturn = Vector3.new(-40, 0, -278), -- return portal just inside the Jungle
	GateRadius = 78, -- gates stand on this circle around the station center
	GateAnglesDeg = { -72, -36, 0, 36, 72 },
	PromptDistance = 14, -- the server also re-checks the player is this close (+ slack)
	DistanceSlack = 8,
	SequenceSeconds = 2.4, -- flash + loading screen
	FlashSeconds = 0.45,
	StreamTimeout = 3, -- seconds to wait for the destination to load before moving the player
	UnlockCheckSeconds = 3,
	Tips = {
		"Wins OR a rare mutation will open the next biome. Splicers can skip ahead.",
		"Your creature follows you through the portal. Keep it healthy before you go.",
		"Deeper biomes hold rarer genes, and harder creatures.",
		"The Discovery Board shows hints for the key mutations.",
		"Every biome has a return portal back to the station.",
	},
	Gates = {
		{
			Id = "jungle", Name = "The Jungle", Depth = 1, Color = Color3.fromRGB(80, 210, 90), Tagline = "Humid. Dense. Alive.",
			Wins = 0, Mutation = nil,
			Arrival = nil, -- Stage E: the Jungle Gate side (found from the ground at runtime)
			JungleSpot = Vector3.new(0, 0, -272),
		},
		{
			Id = "tundra", Name = "Frozen Tundra", Depth = 2, Color = Color3.fromRGB(140, 215, 255), Tagline = "Glaciers, crevasses, and a cold that bites.",
			Wins = 25, Mutation = "cryoadaptation",
			Spot = Vector3.new(3000, 0, -45), -- real terrain (Stage G.1): the ground is found at runtime
			ReturnAt = Vector3.new(2945, 0, -75),
		},
		{
			Id = "volcanic", Name = "Volcanic Wasteland", Depth = 3, Color = Color3.fromRGB(255, 110, 40), Tagline = "Lava rivers under a sky of ash.",
			Wins = 75, Mutation = "magmablood",
			Arrival = Vector3.new(3400, 400, 0),
		},
		{
			Id = "ocean", Name = "Deep Ocean Trench", Depth = 4, Color = Color3.fromRGB(40, 140, 255), Tagline = "Pressure, darkness, and something huge below.",
			Wins = 150, Mutation = "abyssalgills",
			Arrival = Vector3.new(3800, 400, 0),
		},
		{
			Id = "toxic", Name = "Toxic Quarantine Zone", Depth = 5, Color = Color3.fromRGB(160, 255, 60), Tagline = "A city lost to the outbreak.",
			Wins = 300, Mutation = "plaguehost",
			Arrival = Vector3.new(4200, 400, 0),
		},
	},
}

function Biomes.GateById(id: string): any
	for _, gate in Biomes.Transit.Gates do
		if gate.Id == id then
			return gate
		end
	end
	return nil
end

-- Pure progress check used by the server (authoritative) and the client (gate screens).
-- `data` is a profile or a ClientView: needs Stats.Wins, Creatures, Discoveries, UnlockedBiomes.
function Biomes.GateProgress(gate: any, data: any): any
	local wins = (data.Stats and tonumber(data.Stats.Wins)) or 0
	local needWins = gate.Wins or 0
	local hasMutation = false
	if gate.Mutation then
		if data.Discoveries and data.Discoveries[gate.Mutation] == true then
			hasMutation = true
		elseif data.Creatures then
			for _, creature in data.Creatures do
				if creature.MutationId == gate.Mutation then
					hasMutation = true
					break
				end
			end
		end
	end
	local byWins = wins >= needWins
	local unlocked = (data.UnlockedBiomes ~= nil and data.UnlockedBiomes[gate.Id] == true) or gate.Id == "jungle"
	return {
		Unlocked = unlocked,
		Eligible = unlocked or byWins or hasMutation,
		ByWins = byWins,
		ByMutation = hasMutation,
		Wins = wins,
		NeedWins = needWins,
	}
end

------------------------------------------------------------------------
-- Stage G.1: Frozen Tundra. Placed on its own patch of the map (X 2500..3500) and entered from the
-- Transit Station. Same shape as the Jungle: 3 depth zones + a boss area, landmarks, weather, a hazard.
------------------------------------------------------------------------
Biomes.Tundra = {
	Id = "tundra",
	Attr = "Tundra",
	Name = "Frozen Tundra",
	Depth = 2,
	Box = true,
	Bounds = { MinX = 2500, MaxX = 3500, MinZ = -1800, MaxZ = 20, Ceiling = 200 },
	Entrance = Vector3.new(3000, 0, -20), -- arrival point (Y found from the ground)

	Zones = {
		{ Name = "Fields", Title = "Glacier Fields", ZStart = -10, ZEnd = -600, Rarities = { Uncommon = 55, Rare = 45 }, CreatureGenes = 3, CreatureCount = 10, SampleCount = 16, StatMultiplier = 2.6, KillBiomass = 40 },
		{ Name = "Caves", Title = "Ice Caves", ZStart = -600, ZEnd = -1200, Rarities = { Rare = 65, Epic = 35 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 14, StatMultiplier = 3.0, KillBiomass = 60 },
		{ Name = "Depths", Title = "Frozen Depths", ZStart = -1200, ZEnd = -1650, Rarities = { Rare = 40, Epic = 60 }, CreatureGenes = 4, CreatureCount = 8, SampleCount = 12, StatMultiplier = 3.5, KillBiomass = 90 },
		{ Name = "Hollow", Title = "The Colossus Hollow", ZStart = -1650, ZEnd = -1790, Rarities = { Epic = 100 }, CreatureGenes = 4, CreatureCount = 2, SampleCount = 4, StatMultiplier = 3.8, KillBiomass = 120 },
	},

	Boss = {
		Name = "Glacier Colossus",
		Zone = "Hollow",
		Lair = Vector3.new(3000, 0, -1735),
		Genes = { "icearmor", "muscle", "frostbreath", "thickfur", "antifreeze" },
		StatMultiplier = 5,
		ModelScale = 2.4,
		AggroRadius = 42,
		LeashRadius = 45,
		RespawnSeconds = 20 * 60,
		KillBiomass = 400,
		ExclusiveGeneId = "glacierheart",
		ExclusiveGeneChance = 1,
	},

	-- Frozen lakes you can walk on, crevasses, and the ice-cave mountains (terrain + minimap)
	Lakes = {
		{ Center = Vector3.new(2800, 0, -330), Radius = 70 },
		{ Center = Vector3.new(3250, 0, -900), Radius = 85 },
		{ Center = Vector3.new(2780, 0, -1450), Radius = 60 },
	},
	Crevasses = {
		{ From = Vector3.new(2530, 0, -460), To = Vector3.new(2900, 0, -520), Width = 12, Depth = 38 },
		{ From = Vector3.new(3480, 0, -720), To = Vector3.new(3150, 0, -690), Width = 12, Depth = 38 },
		{ From = Vector3.new(2700, 0, -1050), To = Vector3.new(3020, 0, -1120), Width = 14, Depth = 44 },
	},
	IceMountains = {
		{ Center = Vector3.new(3290, 0, -820), Radius = 130, Height = 70 }, -- ice cave mountain
		{ Center = Vector3.new(2720, 0, -1330), Radius = 120, Height = 80 }, -- the deep ice cave
	},
	Ridge = { Z = -1635, Thickness = 26, Height = 55, Gorge = { MinX = 2980, MaxX = 3030 } }, -- hides the Hollow

	Landmarks = {
		{ Id = "t_station", Name = "Snow-Buried Research Station", Zone = "Fields", Position = Vector3.new(2890, 0, -170), Radius = 55 },
		{ Id = "t_generator", Name = "Generator Hut", Zone = "Fields", Position = Vector3.new(3160, 0, -300), Radius = 40 },
		{ Id = "t_wreck", Name = "Frozen Supply Plane", Zone = "Fields", Position = Vector3.new(2650, 0, -520), Radius = 50 },
		{ Id = "t_mammoth", Name = "Frozen-in-Ice Giant", Zone = "Caves", Position = Vector3.new(3380, 0, -700), Radius = 50 },
		{ Id = "t_cave", Name = "Blue Ice Cave", Zone = "Caves", Position = Vector3.new(3290, 0, -820), Radius = 70 },
		{ Id = "t_camp", Name = "Expedition Camp", Zone = "Caves", Position = Vector3.new(2900, 0, -1010), Radius = 45 },
		{ Id = "t_aurora", Name = "Aurora Overlook", Zone = "Depths", Position = Vector3.new(3250, 0, -1300), Radius = 50 },
		{ Id = "t_deepcave", Name = "The Deep Ice Cave", Zone = "Depths", Position = Vector3.new(2720, 0, -1330), Radius = 70 },
		{ Id = "t_hollow", Name = "The Colossus Hollow", Zone = "Hollow", Position = Vector3.new(3000, 0, -1725), Radius = 80 },
	},
	LandmarkCheckSeconds = 1,

	-- Hazard: FREEZING. The cold meter fills away from warmth, slows your creature, and blizzards make it worse.
	Hazard = {
		Id = "cold",
		Name = "Freezing",
		Max = 100,
		FillPerSecond = 2.2, -- ~45 s from empty to frozen in the open
		BlizzardFillMultiplier = 1.7,
		RecoverPerSecond = 14, -- standing near a heat source
		WarmthTag = "WarmthSource", -- campfires, generator huts (attribute WarmthRadius)
		SlowAbove = 60, -- meter at or above this slows your creature...
		SlowPercent = 0.3,
		FreezeAt = 100, -- ...and at 100 you are chilled to the bone: the slow is doubled
		ResistGenes = { thickfur = 0.3, antifreeze = 0.35, icearmor = 0.15, glacierheart = 0.25 }, -- fill reduction per gene (stacks, capped)
		MaxResist = 0.75,
		TickSeconds = 1,
		WarningAt = 50,
	},

	-- Weather: blizzards cut visibility.
	Weather = { ClearMin = 200, ClearMax = 420, StormMin = 60, StormMax = 130, FadeSeconds = 6 },
	Sounds = { Wind = "rbxassetid://9112801967", Storm = "rbxassetid://5911952995", AmbientVolume = 0.3, StormVolume = 0.6 },
}

-- Every biome that has wild zones (WildService runs all of them).
Biomes.Wild = { Biomes.Jungle, Biomes.Tundra }

-- Zone the given world position is in (nil if outside every zone).
function Biomes.ZoneAt(biome: any, position: Vector3): any
	local b = biome.Bounds
	if position.X < b.MinX - 30 or position.X > b.MaxX + 30 then
		return nil
	end
	for _, zone in biome.Zones do
		if position.Z <= zone.ZStart + 5 and position.Z >= zone.ZEnd - 5 then
			return zone
		end
	end
	return nil
end

-- Is this position inside the biome at all?
function Biomes.Contains(biome: any, position: Vector3): boolean
	local b = biome.Bounds
	if biome.Box then
		return position.Z < b.MaxZ and position.Z > b.MinZ - 50 and position.X > b.MinX - 30 and position.X < b.MaxX + 30 and position.Y > -200 and position.Y < b.Ceiling + 600
	end
	return position.Z < biome.EntranceZ and position.Z > b.ZEnd - 50 and position.X > b.MinX - 30 and position.X < b.MaxX + 30
end

-- The wild biome containing a point (nil if none).
function Biomes.BiomeAt(position: Vector3): any
	for _, biome in Biomes.Wild do
		if Biomes.Contains(biome, position) then
			return biome
		end
	end
	return nil
end

return Biomes
