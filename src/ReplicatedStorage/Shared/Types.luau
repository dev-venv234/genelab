--!strict
-- Shared data shapes used by both server and client.

export type StatBlock = {
	HP: number,
	Speed: number,
	Damage: number,
	AttackSpeed: number,
	Size: number,
}

export type AbilityDef = {
	Id: string,
	Name: string,
	Description: string,
	Cooldown: number,
	Duration: number?,
	DamageReduction: number?,
	Distance: number?,
	IFrames: number?,
	DamageMultiplier: number?,
	BleedDps: number?,
	BleedDuration: number?,
	PoisonDps: number?,
	PoisonDuration: number?,
	HealPercentPerSecond: number?,
	ReflectPercent: number?,
	Radius: number?,
	SlowPercent: number?,
	SlowDuration: number?,
	BlindDuration: number?,
	Windup: number?,
	StunDuration: number?,
	BonusDamage: number?,
	Damage: number?,
	AttackSpeedBonus: number?,
	Charges: number?,
	Dps: number?,
}

export type GenePassive = {
	Reflect: number?, -- fraction of melee damage reflected
	WindupWarning: boolean?, -- see enemy wind-up timing
	PerfectDodgeRefund: number?, -- fraction of dodge cooldown refunded on a perfect dodge
}

export type MutationDef = {
	Id: string,
	Name: string,
	Kind: string, -- "Random" | "Combo"
	Order: number,
	RequiredGenes: { string }?, -- Combo only
	Color: Color3,
	Visual: string,
	Description: string,
	Hint: string, -- vague clue shown on the Discovery Board before anyone finds it
	StatMultipliers: { [string]: number }?,
	StatBonus: { [string]: number }?,
	Bonus: {
		DamageTakenMultiplier: number?,
		ShellReflect: number?,
		RendBleedMultiplier: number?,
		DashInvisibility: number?,
		FlashSilence: number?,
	}?,
	Secret: AbilityDef,
}

-- One usable ability on a creature (slot 1 = Q, 2 = E, ...).
export type AbilitySlot = {
	Slot: number,
	Key: string,
	GeneId: string?, -- nil for a mutation's secret ability
	Ability: AbilityDef,
	Cooldown: number, -- after the duplicate-gene discount
}

export type GeneDef = {
	Biome: string?, -- nil = core gene; "tundra" | "volcanic" | "ocean" | "toxic" = only drops in that biome
	Id: string,
	Name: string,
	Rarity: string,
	Order: number, -- display order in UIs
	Color: Color3,
	Stats: StatBlock, -- modifiers added to base stats
	Visual: string, -- which snap-on body part this gene adds
	Description: string,
	Ability: AbilityDef,
	Passive: GenePassive?,
}

export type CreatureRecord = {
	Id: string,
	Name: string,
	Genes: { string },
	MutationId: string?,
	Wins: number,
	Losses: number,
	RestUntil: number?, -- os.time() until a knocked-out creature finishes resting in the Incubator
}

-- The saved shape (DataVersion 1).
-- Graphics/sound choices (Config/Graphics). Missing keys = use the mode's default; no Mode = auto-detect.
export type PlayerSettings = {
	Mode: string?, -- "Phone" | "PC"
	Shadows: boolean?,
	Particles: string?, -- "Low" | "High"
	PostProcessing: boolean?,
	AmbientSound: boolean?,
}

export type PlayerData = {
	DataVersion: number,
	Biomass: number,
	LabLevel: number,
	Genes: { [string]: number },
	Creatures: { CreatureRecord },
	ActiveCreatureId: string?,
	Discoveries: { [string]: boolean }, -- [mutationId] = true
	UnlockedBiomes: { [string]: boolean }, -- [biomeId] = true (Config/Biomes.Transit)
	PredictionPoints: number, -- Arena predictions: earned by being right, spent on cosmetics only (never bought or traded)
	PredictionDaily: { Day: number, Earned: number },
	Cosmetics: { Owned: { [string]: boolean }, Title: string?, NameColor: string? },
	BiomeStats: { [string]: { Visits: number } },
	Landmarks: { [string]: boolean }, -- [landmarkId] = true (Config/Biomes)
	Stats: { Battles: number, Wins: number, WinStreak: number?, BestStreak: number?, HighestBiome: number? },
	NextSpecimenNumber: number,
	Settings: PlayerSettings,
	Badge: { Number: string, IssuedAt: number }, -- ZETA LABS staff ID (issued at the security checkpoint on a player's first visit)
}

-- What the client receives about its own player (never other players).
export type ClientView = {
	Genes: { [string]: number },
	Biomass: number,
	LabLevel: number,
	Creatures: { CreatureRecord },
	ActiveCreatureId: string?,
	ActiveCreature: CreatureRecord?,
	StorageCapacity: number,
	IsIncubating: boolean,
	Stats: { Battles: number, Wins: number, WinStreak: number?, BestStreak: number?, HighestBiome: number? },
	Discoveries: { [string]: boolean },
	Settings: PlayerSettings,
	Landmarks: { [string]: boolean }?,
	UnlockedBiomes: { [string]: boolean }?,
	PredictionPoints: number?,
	Cosmetics: { Owned: { [string]: boolean }, Title: string?, NameColor: string? }?,
}

return {}
