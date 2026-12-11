--!strict
-- Lab level perks. Your lab level decides splice slots, incubation time,
-- creature storage and mutation bonus. Level 1 is free.

export type LabLevel = {
	Level: number,
	Cost: number, -- Biomass to buy this level
	SpliceSlots: number,
	IncubateSeconds: number,
	Storage: number, -- total creatures you can own (active one included)
	MutationBonus: number, -- added to Balance.Mutations.BaseChance
	Unlocks: string, -- shown on the Upgrade Terminal
	Visuals: { string }, -- lab look models (LevelVisuals/<key>) this level switches ON
	Retires: { string }?, -- visuals from earlier levels this level switches OFF
}

local Levels: { LabLevel } = {
	{ Level = 1, Cost = 0, SpliceSlots = 2, IncubateSeconds = 10, Storage = 3, MutationBonus = 0, Unlocks = "2 splice slots, 10s incubation, 3 storage", Visuals = { "Rundown", "WindowCover" } },
	{ Level = 2, Cost = 150, SpliceSlots = 2, IncubateSeconds = 7, Storage = 5, MutationBonus = 0, Unlocks = "Incubation 7s, 5 storage", Visuals = { "Incubator2" }, Retires = { "Rundown" } },
	{ Level = 3, Cost = 400, SpliceSlots = 3, IncubateSeconds = 7, Storage = 5, MutationBonus = 0, Unlocks = "3rd splice slot", Visuals = { "EditorSlot3", "VaultExpansion", "WallMonitors" } },
	{ Level = 4, Cost = 900, SpliceSlots = 3, IncubateSeconds = 4, Storage = 8, MutationBonus = 0.02, Unlocks = "Incubation 4s, 8 storage, mutation chance +2%", Visuals = { "FloorStrips", "RoboticArm", "CryoWallLarge", "Incubator3" } },
	{ Level = 5, Cost = 2000, SpliceSlots = 4, IncubateSeconds = 4, Storage = 12, MutationBonus = 0.02, Unlocks = "4th splice slot, 12 storage", Visuals = { "HoloTable", "Chrome", "BiomeWindow" }, Retires = { "WindowCover" } },
}

local LabUpgrades = {}
LabUpgrades.Levels = Levels
LabUpgrades.MaxLevel = #Levels

-- Perks for a level (clamped to 1..MaxLevel).
function LabUpgrades.Get(level: number?): LabLevel
	local l = math.clamp(math.floor(tonumber(level) or 1), 1, #Levels)
	return Levels[l]
end

-- Which lab look models are ON at a level (everything switched on up to it, minus retired ones).
-- Level 1 is a run-down lab with flickering lights; each upgrade visibly improves it.
function LabUpgrades.VisualsFor(level: number?): { [string]: boolean }
	local l = math.clamp(math.floor(tonumber(level) or 1), 1, #Levels)
	local on: { [string]: boolean } = {}
	for i = 1, l do
		for _, key in Levels[i].Visuals do
			on[key] = true
		end
		for _, key in Levels[i].Retires or {} do
			on[key] = nil
		end
	end
	return on
end

-- Lights flicker until the lab reaches this level ("lights fixed").
LabUpgrades.FlickerUntilLevel = 2

return LabUpgrades
