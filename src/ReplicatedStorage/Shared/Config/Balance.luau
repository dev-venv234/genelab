--!strict
-- ALL tunable numbers live here. Change a number, the game changes.

local Balance = {}

-- Creature stats before any genes are added.
Balance.BaseStats = {
	HP = 100,
	Speed = 12, -- studs per second
	Damage = 10, -- per hit
	AttackSpeed = 1.0, -- attacks per second
	Size = 1.0, -- body scale
}

-- Final stats can never go below these.
Balance.StatMinimums = {
	HP = 20,
	Speed = 4,
	Damage = 1,
	AttackSpeed = 0.3,
}

-- What a brand-new player starts with: [geneId] = copies
Balance.StarterGenes = {
	armor = 2,
	speed = 2,
	claws = 2,
}

Balance.Data = {
	DataVersion = 7, -- bump when the save format changes, and add a step in DataService.migrate
	StoreName = "GeneLab_PlayerData",
	KeyPrefix = "Player_",
	AutosaveSeconds = 120,
	MaxRetries = 3,
	RetryBackoff = { 1, 2, 4 }, -- seconds to wait after failed attempt 1, 2, 3
	SessionLockStaleSeconds = 300, -- a lock older than this is treated as abandoned (crashed server)
	ShutdownTimeout = 25, -- max seconds BindToClose waits for saves
	LoadFailMessage = "Your data didn't load, so we stopped you to keep it safe. Please rejoin!",
	LockedMessage = "Your data is still being saved by another server. Please rejoin in a moment!",
}

Balance.Lab = {
	-- Splice slots, incubation time and storage come from LabUpgrades (by lab level).
	MinGenesPerSplice = 2,
	MaxStationDistance = 14, -- how close (studs) you must be to a station to use it
	CreatureSpawnOffset = 7, -- studs in front of the incubator where creatures pop out
}

-- The main hall and its lab doors.
Balance.Hall = {
	LabDoorCount = 24, -- doors that can be assigned (the hall has 12 built; extras show SEALED)
	TouchCooldown = 1.5, -- seconds between door / pad / airlock triggers per player
	MutationLightSeconds = 15, -- door light stays purple this long after a mutation hatches
}

-- Private lab copies (one per player), far away from the hall.
Balance.Labs = {
	Origin = Vector3.new(5000, 0, 0),
	Spacing = 1100, -- more than twice the streaming radius + lab size, so other players' labs never load on your device
	Columns = 6, -- labs fill a compact grid (6 across, then the next row) instead of one endless line
}

-- Private lab airlock (decontamination sequence)
Balance.Airlock = {
	DoorSeconds = 0.6, -- door slide time
	MistSeconds = 2.2, -- mist jets firing
	ScanSeconds = 1.6, -- scan light sweep
	AutoCloseSeconds = 5, -- an open door closes itself after this long
}

Balance.Trade = {
	RequestCooldown = 5, -- seconds between trade requests per player
	RequestTimeout = 20, -- an unanswered request expires
	CountdownSeconds = 3,
	MaxCreatures = 4, -- per side
	MaxGeneCopies = 99, -- per gene per side
	ZoneCheckSeconds = 0.5,
	PromptDistance = 10,
	LogStoreName = "GeneLab_TradeLog",
	-- Stage D: trading wing
	BoothCheckSeconds = 0.4, -- how often booths look for two players facing each other
	BoothLeaveTolerance = 3, -- studs you can drift out of your booth side before the trade cancels
	VipLabLevel = 4, -- Lab Level needed to go up to the VIP balcony (cosmetic)
	MarketStoreName = "GeneLab_Market",
	MarketKey = "Market_v1",
	MarketSyncSeconds = 120, -- merge this server's trade stats into the global market every N seconds
	MarketRecentCount = 10, -- recent trades shown on the big screen
	MarketTopCount = 6, -- "most traded genes" rows
}

Balance.Discovery = {
	StoreName = "GeneLab_Discoveries",
	Key = "FirstDiscoverers",
	RefreshSeconds = 60,
	BannerSeconds = 6,
}

-- The Wild (jungle past the Jungle Gate). Zones run deeper along -Z.
Balance.Wild = {
	-- Layout, zones, spawn counts and rarities now live in Config/Biomes (Biomes.Jungle).
	SampleRespawnMin = 180, -- seconds (3-5 min)
	SampleRespawnMax = 300,
	SampleHoldDuration = 1,
	CreatureRespawnSeconds = 45,
	AggroRadius = 28, -- studs from a wild creature to your creature
	LeashDistance = 60, -- run this far from your opponent and the fight ends (escaped)
	WanderRadius = 30,
	WanderInterval = 4,
	GeneDropChance = 0.25, -- chance a beaten wild creature drops a zone gene
	KnockoutRestSeconds = 60, -- knocked-out creature rests this long in the Incubator
	ThinkSeconds = 0.25,
}

-- Containment breach events (Phase 6).
Balance.Breach = {
	IntervalMin = 25 * 60, -- seconds between breaches (random in this range)
	IntervalMax = 40 * 60,
	DurationSeconds = 5 * 60, -- contain it in time or it escapes
	AlarmAfterEscapeSeconds = 30,
	BaseHP = 15000,
	HPPerExtraPlayer = 0.5, -- +50% HP for every player beyond the first
	WalkSpeed = 9,
	CreatureAggroRange = 120, -- creatures within this range of the boss attack it automatically
	SlamInterval = 5,
	ProwlRadius = 80, -- boss roams this far from the tank when no creature is near -- seconds between ground slams
	SlamWindup = 1.3, -- red ring warning before the slam lands
	SlamRadius = 16,
	SlamDamage = 70,
	MinContribution = 0.02, -- dealt at least 2% of the boss's HP to get a reward roll
	RewardBiomass = 60,
	ExclusiveGeneId = "breach",
	ExclusiveGeneChance = 0.10,
	RewardRarities = { Rare = 60, Epic = 40 }, -- otherwise one gene of these rarities
	KnockoutRestSeconds = 60,
}

-- Lighting presets (client blends between them as you move: hall / lab / wild / breach alarm).
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
Balance.Lighting = {
	BlendSeconds = 1.5,
	Presets = {
		Hub = {
			Ambient = rgb(95, 102, 112), OutdoorAmbient = rgb(140, 145, 150), Brightness = 2.4, ExposureCompensation = 0,
			Atmosphere = { Density = 0.33, Haze = 1.2, Glare = 0.2, Color = rgb(205, 222, 215), Decay = rgb(106, 124, 112) },
			Color = { TintColor = rgb(255, 250, 244), Contrast = 0.06, Saturation = 0.06, Brightness = 0.02 },
			Bloom = { Intensity = 0.6, Threshold = 1.6, Size = 24 },
			SunRays = { Intensity = 0.12, Spread = 0.6 },
		},
		Lab = {
			Ambient = rgb(88, 112, 145), OutdoorAmbient = rgb(90, 110, 140), Brightness = 1.2, ExposureCompensation = -0.15,
			Atmosphere = { Density = 0.22, Haze = 0, Glare = 0, Color = rgb(170, 200, 255), Decay = rgb(120, 150, 200) },
			Color = { TintColor = rgb(214, 232, 255), Contrast = 0.12, Saturation = -0.05, Brightness = 0 },
			Bloom = { Intensity = 0.9, Threshold = 1.2, Size = 24 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Wild = {
			Ambient = rgb(80, 102, 70), OutdoorAmbient = rgb(120, 140, 105), Brightness = 2.2, ExposureCompensation = 0,
			Atmosphere = { Density = 0.45, Haze = 2.2, Glare = 0.4, Color = rgb(175, 205, 150), Decay = rgb(90, 122, 80) },
			Color = { TintColor = rgb(242, 255, 236), Contrast = 0.06, Saturation = 0.15, Brightness = 0 },
			Bloom = { Intensity = 0.5, Threshold = 1.8, Size = 24 },
			SunRays = { Intensity = 0.22, Spread = 0.8 },
		},
		WildDeep = { -- under the Deep Jungle canopy: darker, greener, thicker haze
			Ambient = rgb(52, 74, 50), OutdoorAmbient = rgb(86, 110, 80), Brightness = 1.6, ExposureCompensation = -0.1,
			Atmosphere = { Density = 0.52, Haze = 2.8, Glare = 0.25, Color = rgb(140, 175, 125), Decay = rgb(60, 92, 58) },
			Color = { TintColor = rgb(230, 250, 228), Contrast = 0.1, Saturation = 0.2, Brightness = -0.02 },
			Bloom = { Intensity = 0.6, Threshold = 1.6, Size = 24 },
			SunRays = { Intensity = 0.3, Spread = 0.9 },
		},
		WildRain = { -- a rain shower anywhere in the jungle
			Ambient = rgb(60, 70, 68), OutdoorAmbient = rgb(92, 102, 100), Brightness = 1.1, ExposureCompensation = -0.2,
			Atmosphere = { Density = 0.6, Haze = 3, Glare = 0, Color = rgb(150, 162, 160), Decay = rgb(80, 90, 88) },
			Color = { TintColor = rgb(220, 232, 236), Contrast = 0.08, Saturation = -0.15, Brightness = -0.04 },
			Bloom = { Intensity = 0.4, Threshold = 2, Size = 24 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Tundra = { -- Frozen Tundra, clear: cold bright glare
			Ambient = rgb(120, 140, 165), OutdoorAmbient = rgb(150, 170, 195), Brightness = 2.2, ExposureCompensation = 0.1,
			Atmosphere = { Density = 0.32, Haze = 1.2, Glare = 0.2, Color = rgb(200, 222, 245), Decay = rgb(150, 180, 215) },
			Color = { TintColor = rgb(225, 238, 255), Contrast = 0.05, Saturation = -0.05, Brightness = 0.02 },
			Bloom = { Intensity = 0.5, Threshold = 1.8, Size = 26 },
			SunRays = { Intensity = 0.15, Spread = 0.8 },
		},
		TundraBlizzard = { -- whiteout: thick haze, short sight lines
			Ambient = rgb(130, 140, 155), OutdoorAmbient = rgb(150, 158, 170), Brightness = 1.2, ExposureCompensation = 0,
			Atmosphere = { Density = 0.78, Haze = 4, Glare = 0, Color = rgb(220, 228, 238), Decay = rgb(190, 200, 215) },
			Color = { TintColor = rgb(235, 240, 250), Contrast = -0.05, Saturation = -0.3, Brightness = 0.03 },
			Bloom = { Intensity = 0.3, Threshold = 2, Size = 22 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Volcanic = { -- Volcanic Wasteland, clear: dim red-orange sky
			Ambient = rgb(90, 50, 40), OutdoorAmbient = rgb(130, 80, 60), Brightness = 1.4, ExposureCompensation = 0,
			Atmosphere = { Density = 0.42, Haze = 2.6, Glare = 0.1, Color = rgb(190, 110, 80), Decay = rgb(120, 50, 35) },
			Color = { TintColor = rgb(255, 215, 190), Contrast = 0.12, Saturation = 0.05, Brightness = -0.02 },
			Bloom = { Intensity = 0.7, Threshold = 1.5, Size = 28 },
			SunRays = { Intensity = 0.08, Spread = 0.6 },
		},
		VolcanicAsh = { -- ash storm: grey-brown murk
			Ambient = rgb(70, 62, 60), OutdoorAmbient = rgb(100, 90, 86), Brightness = 0.9, ExposureCompensation = -0.1,
			Atmosphere = { Density = 0.75, Haze = 4.2, Glare = 0, Color = rgb(150, 130, 120), Decay = rgb(90, 70, 60) },
			Color = { TintColor = rgb(235, 215, 200), Contrast = 0.05, Saturation = -0.25, Brightness = -0.05 },
			Bloom = { Intensity = 0.5, Threshold = 1.8, Size = 24 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Ocean = { -- Deep Ocean Trench: shallows, teal and bright
			Ambient = rgb(40, 90, 110), OutdoorAmbient = rgb(70, 130, 155), Brightness = 1.6, ExposureCompensation = 0,
			Atmosphere = { Density = 0.55, Haze = 2.5, Glare = 0, Color = rgb(80, 160, 190), Decay = rgb(30, 90, 120) },
			Color = { TintColor = rgb(200, 235, 255), Contrast = 0.08, Saturation = 0.1, Brightness = 0 },
			Bloom = { Intensity = 0.6, Threshold = 1.6, Size = 26 },
			SunRays = { Intensity = 0.1, Spread = 0.8 },
		},
		OceanDeep = { -- past the Kelp Forest: nearly dark, only the glowing life shows
			Ambient = rgb(12, 24, 40), OutdoorAmbient = rgb(18, 36, 60), Brightness = 0.5, ExposureCompensation = -0.2,
			Atmosphere = { Density = 0.8, Haze = 4, Glare = 0, Color = rgb(10, 30, 60), Decay = rgb(5, 15, 35) },
			Color = { TintColor = rgb(170, 205, 255), Contrast = 0.15, Saturation = 0, Brightness = -0.06 },
			Bloom = { Intensity = 0.9, Threshold = 1.2, Size = 30 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Toxic = { -- Toxic Quarantine Zone: sickly green-yellow murk
			Ambient = rgb(70, 82, 50), OutdoorAmbient = rgb(100, 118, 70), Brightness = 1.2, ExposureCompensation = -0.05,
			Atmosphere = { Density = 0.5, Haze = 3.2, Glare = 0, Color = rgb(150, 175, 80), Decay = rgb(90, 110, 40) },
			Color = { TintColor = rgb(225, 245, 190), Contrast = 0.1, Saturation = -0.05, Brightness = -0.02 },
			Bloom = { Intensity = 0.6, Threshold = 1.6, Size = 26 },
			SunRays = { Intensity = 0.05, Spread = 0.6 },
		},
		ToxicSmog = { -- smog bank: thick yellow-green fog
			Ambient = rgb(60, 70, 42), OutdoorAmbient = rgb(84, 96, 58), Brightness = 0.8, ExposureCompensation = -0.15,
			Atmosphere = { Density = 0.85, Haze = 4.5, Glare = 0, Color = rgb(150, 165, 70), Decay = rgb(80, 95, 35) },
			Color = { TintColor = rgb(215, 235, 160), Contrast = 0.05, Saturation = -0.15, Brightness = -0.05 },
			Bloom = { Intensity = 0.5, Threshold = 1.8, Size = 24 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
		Breach = {
			Ambient = rgb(125, 40, 40), OutdoorAmbient = rgb(140, 70, 70), Brightness = 1.6, ExposureCompensation = 0,
			Atmosphere = { Density = 0.4, Haze = 1.5, Glare = 0, Color = rgb(255, 140, 140), Decay = rgb(120, 40, 40) },
			Color = { TintColor = rgb(255, 175, 175), Contrast = 0.2, Saturation = -0.2, Brightness = 0 },
			Bloom = { Intensity = 1, Threshold = 1.2, Size = 30 },
			SunRays = { Intensity = 0, Spread = 0.5 },
		},
	},
	ScreenShakeBigHit = 0.9, -- studs of camera shake on big hits (Rend, slams, Supernova, ambush)
}

Balance.Prompts = {
	HoldDuration = 0.5,
	MaxActivationDistance = 10,
}

Balance.Creature = {
	NamePrefix = "Specimen #",
	FollowDistance = 6, -- studs of gap between the owner and the creature's front edge
	FollowTolerance = 1.5, -- don't bother moving if within this much of the follow distance
	ThinkInterval = 0.1, -- seconds between AI updates
	AttackRange = 5, -- studs from the creature's front edge to the target's edge
	PromptDistance = 12,
	TeleportIfFartherThan = 80, -- creature warps behind its owner if it falls this far behind (teleports, respawns)
	DummyMaxDistance = 120, -- "Attack Dummy" only works when the dummy is this close (i.e. in your own lab)
}

-- Body proportions for gray-box creatures (multiplied by Size).
Balance.CreatureVisuals = {
	BodyWidth = 4,
	BodyHeight = 2.5,
	BodyLength = 5,
	HeadSize = 2.5,
	LegLength = 2,
	LegThickness = 1,
	SprinterLegBonus = 1.5, -- extra leg length per Sprinter gene
	SprinterLegThickness = 0.6,
	PlateThickness = 0.7, -- per Carapace gene
	SpineHeight = 1.4,
	SpikeLength = 2.8, -- per Razor Claws gene
	SpikeThickness = 0.6,
	BodyTintToWhite = 0.35, -- lightens the blended body color so gene parts stand out
	EyeSize = 0.45,
	TailLength = 2.2,
	UseMeshBody = true, -- Phase 7: use the AI-generated body (ServerStorage.Templates.CreatureBody)
	MeshBodyScale = Vector3.new(1.05, 1.55, 0.95), -- mesh size relative to the body box (W, H, L)
	EyeTintValue = 0.3, -- eye brightness (0 = black, 1 = full gene color)
	EyeTintSaturationBoost = 0.35, -- makes the eye color richer than the pale body
	EyeShineSize = 0.22, -- white eye highlight, relative to eye size
}

-- Client-side creature animation (visual only).
Balance.CreatureAnimation = {
	StrideRate = 0.55, -- leg cycles per stud travelled
	LegSwingDegrees = 32,
	LungePullBack = 0.6, -- studs the head pulls back during an attack wind-up
	LungeThrust = 1.4, -- studs the head snaps forward on the hit
	LungeRecoverSeconds = 0.18,
}

-- Combat rules shared by lab and arena.
Balance.Combat = {
	AttackWindup = 0.25, -- telegraph before every auto-attack lands (this is what you dodge)
	HitLeeway = 1.5, -- extra studs of range allowed when a wind-up resolves
	DuplicateCooldownMultiplier = 0.75, -- same gene in two slots: ability once, -25% cooldown
	BleedTickSeconds = 1,
}

-- Space / A-button dodge.
Balance.Dodge = {
	Cooldown = 3,
	IFrames = 0.25,
	Distance = 8, -- studs sideways
	Duration = 0.2,
	HopVelocity = 10,
	PerfectWindow = 0.15, -- a dodge pressed this close to the hit counts as "perfect" (Echo Sense refund)
}

Balance.Battle = {
	CountdownSeconds = 3,
	MatchSeconds = 90,
	HealthMultiplier = 4, -- battle-only HP boost so fights last long enough for skill to matter (1 = raw stats)
	TickSeconds = 0.1,
	ArenaRadius = 60, -- 120-stud circle
	ArenaOrigin = Vector3.new(0, 0, 3000), -- far from the lab
	ArenaSpacing = 400, -- between simultaneous arenas
	SpawnOffset = 25, -- studs from center where each creature starts
	ResultsSeconds = 8, -- loser sees results this long before returning
	RewardChoiceSeconds = 20, -- winner must pick a gene within this time (else first is picked)
	WinnerBiomass = 50,
	LoserBiomass = 15,
	MoveSpeedTolerance = 1.6, -- anti-teleport: allowed speed multiplier
	MoveSlack = 3, -- anti-teleport: extra studs allowed per check
	CameraMinZoom = 10,
	CameraMaxZoom = 22,
	CameraOffset = Vector3.new(2, 1.5, 0), -- over-the-shoulder
}

Balance.Queue = {
	MatchmakingInterval = 1,
	-- After waiting AfterSeconds, accept opponents within +/-Range tiers.
	TierWidening = {
		{ AfterSeconds = 0, Range = 0 },
		{ AfterSeconds = 15, Range = 1 },
		{ AfterSeconds = 30, Range = 2 },
	},
	-- Power tier = floor((HP*HP + Damage*Damage + Speed*Speed + AttackSpeed*AttackSpeed) / Divisor)
	PowerTier = { HP = 0.1, Damage = 2, Speed = 1, AttackSpeed = 10, Divisor = 10 },
}

Balance.Controls = {
	AbilityKeys = { "Q", "E", "R", "F" },
	SecretKey = "G", -- mutation secret ability
	ToggleControlKey = "C", -- in the wild: switch between controlling yourself and your creature
}

Balance.Mutations = {
	BaseChance = 0.05, -- per splice (+ lab level MutationBonus)
	ComboPreference = 0.5, -- when a mutation rolls and the recipe qualifies for a combo one, chance it's the combo one
	RevealSeconds = 3.5, -- how long the MUTATION DETECTED banner stays up
}

-- Status effects in battle.
Balance.Effects = {
	TickSeconds = 1, -- poison / regen / aura tick rate
}

Balance.Rarities = {
	Common = Color3.fromRGB(170, 170, 175),
	Uncommon = Color3.fromRGB(95, 220, 115),
	Rare = Color3.fromRGB(80, 160, 255),
	Epic = Color3.fromRGB(190, 110, 255),
	Breach = Color3.fromRGB(255, 60, 70), -- exclusive: only from containment breaches
	Apex = Color3.fromRGB(120, 255, 90), -- exclusive: only from the jungle boss (the Heart)
}

-- REMOVE BEFORE LAUNCH: debug tools.
-- Practice bot only ever runs inside Roblox Studio. Debug commands (/gl ...) work in Studio
-- or for the place owner only.
Balance.Debug = {
	AllowDebugCommands = true,
	SimulateDataStoreFailure = false, -- Studio only: every DataStore call fails
	PracticeBotInStudio = true,
	PracticeBotAfterSeconds = 5,
	BotDodgeChance = 0.35, -- chance the bot dodges a wind-up
	BotAbilityChancePerTick = 0.06,
}

Balance.Dummy = {
	MaxHP = 500,
	RespawnSeconds = 3,
}

-- Max calls per player per remote within Window seconds. Extra calls are ignored and logged.
Balance.RateLimits = {
	Default = { MaxCalls = 10, Window = 1 },
	RequestSplice = { MaxCalls = 3, Window = 2 },
	GetPlayerData = { MaxCalls = 5, Window = 2 },
	UseAbility = { MaxCalls = 8, Window = 1 },
	Dodge = { MaxCalls = 6, Window = 1 },
	CancelQueue = { MaxCalls = 3, Window = 1 },
	ChooseReward = { MaxCalls = 3, Window = 1 },
	SetActiveCreature = { MaxCalls = 3, Window = 2 },
	ReleaseCreature = { MaxCalls = 3, Window = 2 },
	BuyLabUpgrade = { MaxCalls = 3, Window = 2 },
	TradeRespond = { MaxCalls = 3, Window = 2 },
	TradeSetOffer = { MaxCalls = 10, Window = 1 },
	TradeSetReady = { MaxCalls = 6, Window = 1 },
	TradeConfirm = { MaxCalls = 6, Window = 1 },
	TradeCancel = { MaxCalls = 3, Window = 1 },
	WildToggleControl = { MaxCalls = 4, Window = 1 },
	UpdateSettings = { MaxCalls = 3, Window = 2 },
	SpectateList = { MaxCalls = 3, Window = 2 },
	SpectateJoin = { MaxCalls = 3, Window = 2 },
	SpectateLeave = { MaxCalls = 3, Window = 2 },
	SpectateEmote = { MaxCalls = 3, Window = 3 },
	PredictionPick = { MaxCalls = 4, Window = 3 },
	ScooterDismount = { MaxCalls = 4, Window = 3 },
	PredictionShopBuy = { MaxCalls = 3, Window = 3 },
	PredictionShopEquip = { MaxCalls = 4, Window = 3 },
}

Balance.UI = {
	ToastSeconds = 3,
	DamageNumberSeconds = 0.9,
	HitFlashSeconds = 0.1,
	IncubatorPulseSpeed = 4, -- glass pulses per ~second
}

Balance.Assets = {
	PopSoundId = "rbxassetid://140323850218372",
	MutationSoundId = "rbxassetid://73774648241042",
	SirenSoundId = "rbxassetid://126273009125126",
	ClickSoundId = "rbxassetid://88442833509532",
	HitSoundId = "rbxassetid://109316755832781",
	SwingSoundId = "rbxassetid://132176641904643",
	TeleportSoundId = "rbxassetid://122252210397654",
	AbilitySoundId = "rbxassetid://90752152489928",
	SuccessSoundId = "rbxassetid://79679432766240",
	PickupSoundId = "rbxassetid://123626946290219",
	BigImpactSoundId = "rbxassetid://138533090376585",
}

-- Hall of Fame leaderboards (expansion Stage B)
Balance.HallOfFame = {
	RefreshSeconds = 180, -- how often boards re-read the global top lists (2-5 min)
	PushSeconds = 120, -- how often online players' scores are written
	TopCount = 10,
	StoreVersion = "v1", -- bump to reset all boards
	Boards = {
		{ Key = "Wins", Title = "TOP WINS", Board = "Board_Wins", Stat = "Wins" },
		{ Key = "Streak", Title = "BEST WIN STREAK", Board = "Board_Streak", Stat = "BestStreak" },
		{ Key = "Mutations", Title = "MUTATIONS DISCOVERED", Board = "Board_Mutations", Stat = "Discoveries" },
		{ Key = "Biome", Title = "DEEPEST BIOME REACHED", Board = "Board_Biome", Stat = "HighestBiome" },
		{ Key = "Predictors", Title = "TOP PREDICTORS", Board = "Board_Predictors", Stat = "PredCorrect" },
	},
	BiomeNames = { [0] = "—", [1] = "Jungle", [2] = "Tundra", [3] = "Volcanic", [4] = "Deep Ocean", [5] = "Toxic Wastes" },
	StatueBoard = "Wins", -- top 3 of this board stand on the pedestals
}
Balance.Hall.WalkwaySpeed = 14
Balance.Hall.ElevatorSpeed = 12
Balance.Hall.ElevatorWait = 4
Balance.Hall.Bounds = { MinX = -120, MaxX = 120, MinZ = -250, MaxZ = 650, MaxY = 140 } -- Grand Hall interior (breach + alarm UI)
Balance.Hall.LevelHeight = 30 -- ground floor + catwalks every 30 studs
Balance.Hall.DoorOpenDelay = 0.35 -- door slides open before the lab teleport

-- Stage H: music per area (free Creator Store tracks, chosen by description) + footsteps by surface.
Balance.Music = {
	Volume = 0.22,
	FadeSeconds = 3.5,
	CheckSeconds = 0.5,
	ArenaBox = { Min = Vector3.new(-310, -100, -125), Max = Vector3.new(-120, 100, 65) }, -- the stadium (hall coordinates)
	Tracks = {
		hub = "rbxassetid://139860228956398", -- calm focused ambient (the Grand Hall)
		lab = "rbxassetid://108419090121454", -- soft ambient pad (your private lab)
		arena = "rbxassetid://9040111018", -- martial drums (the stadium)
		jungle = "rbxassetid://1838926651",
		tundra = "rbxassetid://107004346866760",
		volcanic = "rbxassetid://1843867314",
		ocean = "rbxassetid://9112795463",
		toxic = "rbxassetid://9113048986",
	},
}

Balance.Footsteps = {
	Volume = 0.55,
	CheckSeconds = 0.25,
	Snow = "rbxassetid://510932495",
	Dust = "rbxassetid://136355513209326", -- sand / ash / basalt
	Hard = "rbxassetid://6362185620", -- concrete / tile / asphalt
	Metal = "rbxassetid://138678968143719",
	-- Enum.Material name -> which sound
	Surfaces = {
		Snow = "Snow", Glacier = "Snow", Ice = "Snow",
		Sand = "Dust", Basalt = "Dust", Slate = "Dust", Ground = "Dust", CrackedLava = "Dust", Limestone = "Dust", Mud = "Dust",
		Concrete = "Hard", Pavement = "Hard", Asphalt = "Hard", Marble = "Hard", Granite = "Hard", Brick = "Hard", Cobblestone = "Hard",
		Metal = "Metal", DiamondPlate = "Metal", CorrodedMetal = "Metal",
	},
}

-- Arena Expansion: jumbotrons, spectating, emotes (predictions are added in the next stage).
Balance.Arena = {
	Display = {
		UpdateHz = 5, -- how often the live match data is published for the screens
		NearDistance = 330, -- clients only redraw the jumbotrons within this many studs of the stadium
		AbilityBannerSeconds = 3,
	},
	Spectate = {
		MaxRemote = 40, -- people watching by camera at once
		EmoteCooldown = 1.5, -- seconds between emotes per spectator
		EmoteSeconds = 3.5, -- how long an emote bubble floats above the stands
		LeaveReturnSeat = true, -- stepping out of the stands puts you back at the Arena Gate
		Emotes = {
			cheer = { Text = "CHEER!", Color = Color3.fromRGB(255, 220, 90) },
			gasp = { Text = "GASP!", Color = Color3.fromRGB(120, 210, 255) },
			fire = { Text = "FIRE!", Color = Color3.fromRGB(255, 130, 60) },
		},
		EmoteOrder = { "cheer", "gasp", "fire" },
		CameraHeight = 62, -- overview camera height above the floor
		CameraBack = 75, -- overview camera distance toward the hall side
		FollowBack = 17,
		FollowHeight = 9,
		TerminalPrompt = { ActionText = "Watch Fights", ObjectText = "Arena Screens", Distance = 12 },
	},

	-- Stage 4: the stadium floor rotates through these layouts, one per match. A biome floor is only offered once
	-- at least one of the two fighters has unlocked that biome. Only the Vent Floor changes the fight (it hurts
	-- both fighters equally); every other floor is looks-only.
	Variants = {
		Order = { "flat", "pillars", "hazard", "tundra", "volcanic", "ocean", "toxic" },
		Defs = {
			flat = { Name = "Classic Floor" },
			pillars = { Name = "Pillar Pit" },
			hazard = { Name = "Vent Floor" },
			tundra = { Name = "Frozen Floor", Biome = "tundra", FloorColor = Color3.fromRGB(190, 222, 245), Material = Enum.Material.Ice, Accent = Color3.fromRGB(150, 215, 255) },
			volcanic = { Name = "Magma Floor", Biome = "volcanic", FloorColor = Color3.fromRGB(46, 40, 42), Material = Enum.Material.Basalt, Accent = Color3.fromRGB(255, 110, 40) },
			ocean = { Name = "Tide Floor", Biome = "ocean", FloorColor = Color3.fromRGB(34, 86, 120), Material = Enum.Material.Slate, Accent = Color3.fromRGB(80, 200, 255) },
			toxic = { Name = "Quarantine Floor", Biome = "toxic", FloorColor = Color3.fromRGB(60, 70, 52), Material = Enum.Material.Concrete, Accent = Color3.fromRGB(150, 255, 70) },
		},
		Pillars = { Count = 6, Ring = 34, Radius = 3, Height = 22 },
		Vents = { Count = 6, Ring = 22, Radius = 6.5, WarnSeconds = 2, BurstSeconds = 0.8, Damage = 12, CycleMin = 7, CycleMax = 12 },
		AccentParts = 16, -- decorative pieces on a biome floor
		CleanupSeconds = 14, -- after a match ends, the layout is cleared if no new match has started
	},

	-- Crowd sound (client): louder with more spectators, and it reacts to big hits.
	Crowd = {
		BaseVolume = 0.16, -- ambience level with the stadium nearly empty
		PerSpectator = 0.012, -- added per person spectating
		ActiveBoost = 0.08, -- added while a fight is on
		MaxVolume = 0.5,
		BigHitFraction = 0.05, -- a hit this big (fraction of max HP in one 0.2s tick) makes the crowd react; normal hits are ~3.5%, heavy hits and abilities reach 5%+
		PulseBoost = 0.26, -- extra volume right after a big hit, fading out
		PulseSeconds = 2.6,
		ReactVolume = 0.55,
		NearDistance = 280, -- you hear the crowd within this many studs of the stadium (or while spectating)
		Loop = "rbxassetid://9119562311",
		Gasp = "rbxassetid://9114013034",
		Cheer = "rbxassetid://132414301633353",
	},

	-- Win celebration (client): confetti, spotlight beams on the winner.
	Celebration = {
		Seconds = 8,
		ConfettiBursts = 5,
		ConfettiPerBurst = 90,
		BeamCount = 6,
		CheerVolume = 0.6,
		Colors = { Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 220, 80), Color3.fromRGB(90, 220, 255), Color3.fromRGB(150, 255, 120), Color3.fromRGB(220, 130, 255) },
	},
}

-- Arena Expansion, stage 3: PREDICTIONS. Read this before changing anything here.
-- HARD RULES (Roblox policy; see the compliance notes in the arena plan):
--   * Spectators never stake or lose anything. A wrong prediction costs nothing.
--   * Prediction Points can NOT be bought, traded, gifted, or converted. No Robux product, pass, or boost may ever
--     grant them or speed them up. (PredictionService has no MarketplaceService reference; keep it that way.)
--   * They are spent ONLY on cosmetics (titles, nameplate colors, stand emotes). Never genes, creatures, Biomass,
--     or anything that affects a battle.
--   * Rewards are FIXED amounts. No odds, multipliers, jackpots, or random payouts. No casino wording in the UI.
Balance.Predictions = {
	Purchasable = false, -- documentation flag: points are earned only by predicting correctly
	WindowSeconds = 15, -- the pick window before a fight's countdown (only when someone besides the fighters is online)
	MinBystanders = 1, -- players other than the two fighters needed for a window to open
	PointsPerCorrect = 10,
	StreakBonus = { [3] = 5, [5] = 10, [10] = 25 }, -- extra points when a correct streak REACHES this length (fixed, not random)
	DailyPointCap = 200, -- most points anyone can earn per UTC day, so it can't become a grind
	MaxPoints = 5000, -- stock cap
	Shop = {
		Titles = {
			{ Id = "t_rookie", Name = "Rookie Analyst", Cost = 30 },
			{ Id = "t_sharp", Name = "Sharp Eye", Cost = 80 },
			{ Id = "t_oracle", Name = "Arena Oracle", Cost = 200 },
			{ Id = "t_seer", Name = "Gene Seer", Cost = 400 },
		},
		NameColors = {
			{ Id = "c_cyan", Name = "Cyan", Color = Color3.fromRGB(90, 220, 255), Cost = 40 },
			{ Id = "c_gold", Name = "Gold", Color = Color3.fromRGB(255, 205, 70), Cost = 90 },
			{ Id = "c_lime", Name = "Lime", Color = Color3.fromRGB(150, 255, 90), Cost = 90 },
			{ Id = "c_violet", Name = "Violet", Color = Color3.fromRGB(190, 130, 255), Cost = 150 },
			{ Id = "c_rose", Name = "Rose", Color = Color3.fromRGB(255, 120, 170), Cost = 150 },
		},
		StandEmotes = {
			{ Id = "clap", Text = "CLAP!", Color = Color3.fromRGB(255, 240, 160), Cost = 50 },
			{ Id = "wow", Text = "WOW!", Color = Color3.fromRGB(150, 255, 230), Cost = 70 },
			{ Id = "party", Text = "PARTY!", Color = Color3.fromRGB(255, 150, 230), Cost = 120 },
		},
	},
	Nameplate = { MaxDistance = 70, TitleSize = 12, NameSize = 15, Height = 3.4 },
	DisplayDelaySeconds = 0.25, -- how often the live vote split is refreshed for spectators
}

return Balance
