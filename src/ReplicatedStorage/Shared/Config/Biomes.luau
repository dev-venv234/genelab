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
			Spot = Vector3.new(-3000, 0, -45), -- real terrain (Stage G.2)
			ReturnAt = Vector3.new(-3055, 0, -75),
		},
		{
			Id = "ocean", Name = "Deep Ocean Trench", Depth = 4, Color = Color3.fromRGB(40, 140, 255), Tagline = "Pressure, darkness, and something huge below.",
			Wins = 150, Mutation = "abyssalgills",
			Spot = Vector3.new(3000, 14, 3940), -- inside the air-filled base; Y is fixed (the sea surface would fool a ground ray)
			SpotFixedY = true,
			ReturnAt = Vector3.new(2980, 14, 3918),
		},
		{
			Id = "toxic", Name = "Toxic Quarantine Zone", Depth = 5, Color = Color3.fromRGB(160, 255, 60), Tagline = "A city lost to the outbreak.",
			Wins = 300, Mutation = "plaguehost",
			Spot = Vector3.new(3000, 0, -2105), -- real terrain (Stage G.4)
			ReturnAt = Vector3.new(2935, 0, -2140),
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

------------------------------------------------------------------------
-- Stage G.2: Volcanic Wasteland. Own patch of the map (X -3500..-2500), entered from the Transit Station.
-- Hazard: HEAT. Lava rivers burn on contact and cook you from nearby, vents erupt after a rumble,
-- ash storms make it worse. Gene resistance (scales, obsidian) helps.
------------------------------------------------------------------------
Biomes.Volcanic = {
	Id = "volcanic",
	Attr = "Volcanic",
	Name = "Volcanic Wasteland",
	Depth = 3,
	Box = true,
	Bounds = { MinX = -3500, MaxX = -2500, MinZ = -1800, MaxZ = 20, Ceiling = 260 },
	MidX = -3000,
	Entrance = Vector3.new(-3000, 0, -45),

	Zones = {
		{ Name = "Plains", Title = "Basalt Plains", ZStart = -10, ZEnd = -600, Rarities = { Uncommon = 40, Rare = 60 }, CreatureGenes = 3, CreatureCount = 10, SampleCount = 16, StatMultiplier = 3.4, KillBiomass = 60 },
		{ Name = "Spires", Title = "Obsidian Spires", ZStart = -600, ZEnd = -1200, Rarities = { Rare = 60, Epic = 40 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 14, StatMultiplier = 3.9, KillBiomass = 90 },
		{ Name = "Slopes", Title = "Volcano Slopes", ZStart = -1200, ZEnd = -1650, Rarities = { Rare = 30, Epic = 70 }, CreatureGenes = 4, CreatureCount = 8, SampleCount = 12, StatMultiplier = 4.5, KillBiomass = 130 },
		{ Name = "Lake", Title = "The Magma Lake", ZStart = -1650, ZEnd = -1790, Rarities = { Epic = 100 }, CreatureGenes = 4, CreatureCount = 2, SampleCount = 4, StatMultiplier = 5.0, KillBiomass = 170 },
	},

	Boss = {
		Name = "Magma Titan",
		Zone = "Lake",
		Lair = Vector3.new(-3000, 0, -1695),
		Genes = { "obsidian", "muscle", "magmaglands", "heatscales", "sporepods" },
		StatMultiplier = 6.5,
		ModelScale = 2.6,
		AggroRadius = 44,
		LeashRadius = 40,
		RespawnSeconds = 25 * 60,
		KillBiomass = 600,
		ExclusiveGeneId = "titancore",
		ExclusiveGeneChance = 1,
	},

	-- Lava rivers (terrain: CrackedLava channels; the hazard uses the same polylines) + lava lakes.
	LavaRivers = {
		{ Width = 18, Points = { Vector3.new(-2900, 0, -1250), Vector3.new(-2850, 0, -1050), Vector3.new(-3000, 0, -880), Vector3.new(-3150, 0, -700), Vector3.new(-3050, 0, -520), Vector3.new(-2900, 0, -380), Vector3.new(-2760, 0, -250) } },
		{ Width = 14, Points = { Vector3.new(-3300, 0, -1330), Vector3.new(-3250, 0, -1100), Vector3.new(-3350, 0, -900), Vector3.new(-3260, 0, -720) } },
	},
	LavaLakes = {
		{ Center = Vector3.new(-2740, 0, -230), Radius = 34 },
		{ Center = Vector3.new(-3000, 0, -1770), Radius = 42 }, -- the Magma Lake (boss arena edge)
	},
	Volcano = { Center = Vector3.new(-2900, 0, -1440), Radius = 215, Height = 150, CraterRadius = 38 },
	Ridge = { Z = -1635, Thickness = 26, Height = 55, Gorge = { MinX = -3030, MaxX = -2980 } },

	-- Vents: a rumble (warning) first, then an eruption that burns anyone standing close.
	Vents = {
		Positions = {
			Vector3.new(-3180, 0, -150), Vector3.new(-2820, 0, -320), Vector3.new(-3300, 0, -430), Vector3.new(-2650, 0, -520),
			Vector3.new(-3000, 0, -600), Vector3.new(-3250, 0, -800), Vector3.new(-2700, 0, -860), Vector3.new(-2950, 0, -1000),
			Vector3.new(-3400, 0, -1010), Vector3.new(-2620, 0, -1100), Vector3.new(-3150, 0, -1180), Vector3.new(-2800, 0, -1300),
			Vector3.new(-3300, 0, -1500), Vector3.new(-2650, 0, -1560),
		},
		Radius = 14,
		WarnSeconds = 3.2,
		EruptSeconds = 1.8,
		CycleMin = 14,
		CycleMax = 30,
		Damage = 24, -- to the player's body, once per eruption
		HeatAdd = 35, -- added to the heat meter
	},

	Landmarks = {
		{ Id = "v_facility", Name = "Half-Melted Geothermal Facility", Zone = "Plains", Position = Vector3.new(-3130, 0, -210), Radius = 60 },
		{ Id = "v_convoy", Name = "Scorched Convoy", Zone = "Plains", Position = Vector3.new(-2780, 0, -470), Radius = 50 },
		{ Id = "v_bridge", Name = "Basalt Bridge", Zone = "Spires", Position = Vector3.new(-3140, 0, -705), Radius = 50 },
		{ Id = "v_spires", Name = "Obsidian Spire Garden", Zone = "Spires", Position = Vector3.new(-2700, 0, -930), Radius = 70 },
		{ Id = "v_ventfield", Name = "The Vent Field", Zone = "Spires", Position = Vector3.new(-3020, 0, -1040), Radius = 60 },
		{ Id = "v_lavafall", Name = "The Lavafall", Zone = "Slopes", Position = Vector3.new(-3300, 0, -1300), Radius = 55 },
		{ Id = "v_rim", Name = "The Caldera Rim", Zone = "Slopes", Position = Vector3.new(-2900, 0, -1330), Radius = 60 },
		{ Id = "v_lake", Name = "The Magma Lake", Zone = "Lake", Position = Vector3.new(-3000, 0, -1720), Radius = 80 },
	},
	LandmarkCheckSeconds = 1,

	Hazard = {
		Id = "heat",
		Name = "Heat",
		Kind = "heat",
		Max = 100,
		LavaRange = 24, -- radiant heat reaches this far from lava
		NearLavaFill = 7, -- per second right at the lava's edge, fading to 0 at LavaRange
		InLavaFill = 40,
		InLavaDps = 8, -- body damage per second standing IN lava
		AshFill = 1.6, -- extra per second during an ash storm
		RecoverPerSecond = 6,
		SlowAbove = 70,
		SlowPercent = 0.25,
		FreezeAt = 100, -- overheated: slow doubles + body damage
		OverheatDps = 4,
		ResistGenes = { heatscales = 0.3, obsidian = 0.25, magmaglands = 0.2, titancore = 0.3, cinderwing = 0.1 },
		MaxResist = 0.75,
		TickSeconds = 1,
		WarningAt = 50,
	},

	Weather = { ClearMin = 200, ClearMax = 420, StormMin = 60, StormMax = 130, FadeSeconds = 6 },
	Sounds = { Wind = "rbxassetid://9112801967", Storm = "rbxassetid://5911952995", Rumble = "rbxassetid://9114891426", AmbientVolume = 0.3, StormVolume = 0.5 },
}

------------------------------------------------------------------------
-- Stage G.3: Deep Ocean Trench. Own patch of the map (X 2500..3500, Z 2000..4020), fully underwater.
-- You arrive in an air-filled research base on the sea floor and swim/walk out. Hazard: OXYGEN + PRESSURE.
-- The meter fills while you're underwater (faster the deeper you are) and refills in air pockets.
------------------------------------------------------------------------
Biomes.Ocean = {
	Id = "ocean",
	Attr = "Ocean",
	Name = "Deep Ocean Trench",
	Depth = 4,
	Box = true,
	Underwater = true,
	SurfaceY = 72, -- the water surface, everywhere in the biome
	Bounds = { MinX = 2500, MaxX = 3500, MinZ = 2000, MaxZ = 4020, Ceiling = 92, MinY = -330 },
	MidX = 3000,
	Entrance = Vector3.new(3000, 0, 3940),

	-- The research base: a flat, air-filled plateau (a glass dome) where you arrive.
	Base = { Center = Vector3.new(3000, 10, 3940), Radius = 34, AirHeight = 40 },
	-- Small air bubbles scattered over the sea floor (Y found from the floor). Refill oxygen.
	AirPockets = {
		Vector3.new(2820, 0, 3640), Vector3.new(3200, 0, 3480), Vector3.new(2780, 0, 3220), Vector3.new(3220, 0, 3000),
		Vector3.new(2900, 0, 2760), Vector3.new(3150, 0, 2600), Vector3.new(2820, 0, 2450), Vector3.new(3100, 0, 2330),
	},
	AirPocketRadius = 13,

	Zones = {
		{ Name = "Reef", Title = "Coral Reef", ZStart = 4000, ZEnd = 3350, Rarities = { Rare = 55, Epic = 45 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 16, StatMultiplier = 4.2, KillBiomass = 90 },
		{ Name = "Kelp", Title = "Kelp Forest", ZStart = 3350, ZEnd = 2750, Rarities = { Rare = 40, Epic = 60 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 14, StatMultiplier = 4.8, KillBiomass = 130 },
		{ Name = "Abyss", Title = "Abyssal Slope", ZStart = 2750, ZEnd = 2250, Rarities = { Rare = 25, Epic = 75 }, CreatureGenes = 4, CreatureCount = 8, SampleCount = 12, StatMultiplier = 5.5, KillBiomass = 180 },
		{ Name = "Trench", Title = "The Trench", ZStart = 2250, ZEnd = 2050, Rarities = { Epic = 100 }, CreatureGenes = 4, CreatureCount = 2, SampleCount = 4, StatMultiplier = 6.0, KillBiomass = 230 },
	},

	Boss = {
		Name = "Leviathan",
		Zone = "Trench",
		Lair = Vector3.new(3000, 0, 2130),
		Genes = { "tentacles", "pressureshell", "sonar", "lure", "gills" },
		StatMultiplier = 8,
		ModelScale = 2.8,
		AggroRadius = 46,
		LeashRadius = 40,
		RespawnSeconds = 30 * 60,
		KillBiomass = 900,
		ExclusiveGeneId = "leviathan",
		ExclusiveGeneChance = 1,
	},

	-- Sea-floor shape: the floor Y at a few Z stations (smoothly blended), then the trench canyon.
	Floor = {
		Stations = { { Z = 4020, Y = 40 }, { Z = 3940, Y = 10 }, { Z = 3700, Y = 6 }, { Z = 3350, Y = -8 }, { Z = 2900, Y = -22 }, { Z = 2750, Y = -30 }, { Z = 2250, Y = -150 }, { Z = 2060, Y = -230 }, { Z = 2000, Y = -150 } },
		TrenchZ = 2260, -- south of this the canyon walls close in
		TrenchHalfWidth = 120,
		TrenchRise = 70, -- walls rise this much above the canyon floor
	},
	Ridge = nil,

	Landmarks = {
		{ Id = "o_base", Name = "Abyss Research Base", Zone = "Reef", Position = Vector3.new(3000, 0, 3920), Radius = 60 },
		{ Id = "o_arch", Name = "The Coral Arch", Zone = "Reef", Position = Vector3.new(3150, 0, 3690), Radius = 50 },
		{ Id = "o_garden", Name = "Anemone Garden", Zone = "Reef", Position = Vector3.new(2850, 0, 3480), Radius = 55 },
		{ Id = "o_kelp", Name = "Kelp Maze", Zone = "Kelp", Position = Vector3.new(2900, 0, 3080), Radius = 60 },
		{ Id = "o_ship", Name = "The Sunken Ship", Zone = "Kelp", Position = Vector3.new(3200, 0, 2900), Radius = 60 },
		{ Id = "o_vents", Name = "Hydrothermal Vents", Zone = "Abyss", Position = Vector3.new(2800, 0, 2520), Radius = 60 },
		{ Id = "o_lab", Name = "Drowned Lab Wing", Zone = "Abyss", Position = Vector3.new(3150, 0, 2390), Radius = 55 },
		{ Id = "o_maw", Name = "The Leviathan's Maw", Zone = "Trench", Position = Vector3.new(3000, 0, 2120), Radius = 70 },
	},
	LandmarkCheckSeconds = 1,

	Hazard = {
		Id = "oxygen",
		Name = "Oxygen",
		Kind = "oxygen",
		Max = 100,
		BreathFill = 1.5, -- per second underwater, any depth
		DepthFill = 1.6, -- extra per second per 100 studs below the surface (pressure)
		SurgeFillMultiplier = 1.4, -- during a current surge
		RecoverPerSecond = 28, -- in an air pocket / the base / at the surface
		SlowAbove = 75, -- struggling for air slows your creature
		SlowPercent = 0.25,
		FreezeAt = 100, -- out of air: slow doubles + you start drowning
		OverheatDps = 7, -- drowning damage per second
		ResistGenes = { gills = 0.35, pressureshell = 0.3, lure = 0.1, sonar = 0.05, tentacles = 0.1, leviathan = 0.25 },
		MaxResist = 0.75,
		TickSeconds = 1,
		WarningAt = 55,
	},

	Weather = { ClearMin = 220, ClearMax = 420, StormMin = 50, StormMax = 110, FadeSeconds = 6 }, -- "Surge" = churning currents + murk
	Sounds = { Wind = "rbxassetid://9114891426", Storm = "rbxassetid://5911952995", AmbientVolume = 0.3, StormVolume = 0.4 },
}

------------------------------------------------------------------------
-- Stage G.4: Toxic Quarantine Zone (the endgame biome). Own patch of the map (X 2500..3500, Z -2060..-3880).
-- An abandoned city lost to an outbreak. Hazard: CONTAMINATION. The toxin meter fills in contaminated
-- areas (worse the deeper you go, and in toxic pools); decon showers wash it off. Creepy, not gory.
------------------------------------------------------------------------
Biomes.Toxic = {
	Id = "toxic",
	Attr = "Toxic",
	Name = "Toxic Quarantine Zone",
	Depth = 5,
	Box = true,
	Bounds = { MinX = 2500, MaxX = 3500, MinZ = -3880, MaxZ = -2060, Ceiling = 230 },
	MidX = 3000,
	Entrance = Vector3.new(3000, 0, -2105),

	Zones = {
		{ Name = "Perimeter", Title = "Quarantine Perimeter", ZStart = -2065, ZEnd = -2650, Rarities = { Rare = 40, Epic = 60 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 16, StatMultiplier = 5.5, KillBiomass = 150 },
		{ Name = "City", Title = "The Dead City", ZStart = -2650, ZEnd = -3250, Rarities = { Rare = 25, Epic = 75 }, CreatureGenes = 4, CreatureCount = 10, SampleCount = 14, StatMultiplier = 6.3, KillBiomass = 210 },
		{ Name = "Hospital", Title = "Hospital District", ZStart = -3250, ZEnd = -3700, Rarities = { Rare = 10, Epic = 90 }, CreatureGenes = 4, CreatureCount = 8, SampleCount = 12, StatMultiplier = 7.2, KillBiomass = 280 },
		{ Name = "Core", Title = "Ground Zero", ZStart = -3700, ZEnd = -3870, Rarities = { Epic = 100 }, CreatureGenes = 4, CreatureCount = 2, SampleCount = 4, StatMultiplier = 8.0, KillBiomass = 350 },
	},

	Boss = {
		Name = "Patient Zero",
		Zone = "Core",
		Lair = Vector3.new(3000, 0, -3795), -- the hospital basement pit (Y found from the ground)
		Genes = { "parasite", "mutagen", "toxinimmune", "rapidregen", "sporecloud" },
		StatMultiplier = 10,
		ModelScale = 2.7,
		AggroRadius = 48,
		LeashRadius = 38,
		RespawnSeconds = 40 * 60,
		KillBiomass = 2000,
		ExclusiveGeneId = "patientzero",
		ExclusiveGeneChance = 1,
	},

	-- City grid: a street every Block studs (Street wide), starting from the entrance.
	City = { Block = 110, Street = 30, FirstZ = -2160 },
	-- Basement pit under the boss
	Pit = { Center = Vector3.new(3000, 0, -3795), Radius = 52, Depth = 13, RampFromX = 3052 },

	-- Glowing toxic pools: walking in them is dangerous (heavy fill + body damage).
	ToxicPools = {
		{ Center = Vector3.new(3000, 0, -2950), Radius = 62 }, -- the Green Lake
		{ Center = Vector3.new(2700, 0, -2300), Radius = 26 },
		{ Center = Vector3.new(3300, 0, -2420), Radius = 22 },
		{ Center = Vector3.new(2760, 0, -2720), Radius = 20 },
		{ Center = Vector3.new(3250, 0, -2790), Radius = 28 },
		{ Center = Vector3.new(2680, 0, -3100), Radius = 24 },
		{ Center = Vector3.new(3340, 0, -3120), Radius = 30 },
		{ Center = Vector3.new(2800, 0, -3420), Radius = 22 },
		{ Center = Vector3.new(3220, 0, -3500), Radius = 26 },
		{ Center = Vector3.new(2900, 0, -3640), Radius = 18 },
		{ Center = Vector3.new(3120, 0, -3700), Radius = 20 },
	},

	-- Decon showers: stand in one to wash the toxin off (tagged DeconShower by the builder).
	DeconStations = {
		Vector3.new(3040, 0, -2190), Vector3.new(2800, 0, -2610), Vector3.new(3180, 0, -3010),
		Vector3.new(2780, 0, -3260), Vector3.new(3000, 0, -3640),
	},
	DeconRadius = 12,

	Landmarks = {
		{ Id = "x_wall", Name = "Quarantine Wall & Checkpoint", Zone = "Perimeter", Position = Vector3.new(3000, 0, -2112), Radius = 60 },
		{ Id = "x_camp", Name = "Abandoned Military Camp", Zone = "Perimeter", Position = Vector3.new(2780, 0, -2260), Radius = 55 },
		{ Id = "x_decon", Name = "Decon Station Alpha", Zone = "Perimeter", Position = Vector3.new(2800, 0, -2610), Radius = 40 },
		{ Id = "x_tower", Name = "The Fallen Skyscraper", Zone = "City", Position = Vector3.new(3260, 0, -2880), Radius = 70 },
		{ Id = "x_lake", Name = "The Green Lake", Zone = "City", Position = Vector3.new(3000, 0, -2950), Radius = 70 },
		{ Id = "x_plaza", Name = "Overgrown Plaza", Zone = "City", Position = Vector3.new(2720, 0, -3180), Radius = 55 },
		{ Id = "x_hospital", Name = "St. Mercy Hospital", Zone = "Hospital", Position = Vector3.new(3000, 0, -3450), Radius = 80 },
		{ Id = "x_facility", Name = "Outbreak Origin Facility", Zone = "Hospital", Position = Vector3.new(3290, 0, -3600), Radius = 60 },
		{ Id = "x_core", Name = "Patient Zero's Ward", Zone = "Core", Position = Vector3.new(3000, 0, -3790), Radius = 70 },
	},
	LandmarkCheckSeconds = 1,

	Hazard = {
		Id = "toxin",
		Name = "Toxin",
		Kind = "toxin",
		Max = 100,
		ZoneFill = { Perimeter = 0.3, City = 1.3, Hospital = 2.4, Core = 3.6 }, -- per second, by zone
		PoolFill = 22, -- extra per second standing in a toxic pool
		PoolDps = 7, -- body damage per second in a pool
		SmogMultiplier = 1.5, -- during a smog bank
		NaturalRecover = 0.4,
		DeconRecover = 35, -- per second inside a decon shower
		SlowAbove = 65,
		SlowPercent = 0.25,
		FreezeAt = 100, -- fully contaminated: slow doubles + you start to sicken
		OverheatDps = 5,
		ResistGenes = { toxinimmune = 0.35, rapidregen = 0.15, mutagen = 0.1, parasite = 0.2, sporecloud = 0.1, patientzero = 0.3, regen = 0.05 },
		MaxResist = 0.75,
		TickSeconds = 1,
		WarningAt = 50,
	},

	Weather = { ClearMin = 220, ClearMax = 440, StormMin = 60, StormMax = 130, FadeSeconds = 6 }, -- "Smog" = thick toxic fog
	Sounds = { Wind = "rbxassetid://9112801967", Storm = "rbxassetid://5911952995", AmbientVolume = 0.3, StormVolume = 0.45 },
}

-- Every biome that has wild zones (WildService runs all of them).
Biomes.Wild = { Biomes.Jungle, Biomes.Tundra, Biomes.Volcanic, Biomes.Ocean, Biomes.Toxic }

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
		return position.Z < b.MaxZ and position.Z > b.MinZ - 50 and position.X > b.MinX - 30 and position.X < b.MaxX + 30 and position.Y > (b.MinY or -200) and position.Y < b.Ceiling + 600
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
