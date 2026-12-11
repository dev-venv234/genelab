--!strict
-- Every biome's layout and spawn rules (Stage E: the Jungle; Stage G adds the rest).
-- Coordinates are world studs. The jungle runs from the Jungle Gate (Z -255) deeper along -Z.
-- Zone Rarities are weights for gene samples, drops and wild creature genes.
local Biomes = {}

Biomes.Jungle = {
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
	return position.Z < biome.EntranceZ and position.Z > b.ZEnd - 50 and position.X > b.MinX - 30 and position.X < b.MaxX + 30
end

return Biomes
