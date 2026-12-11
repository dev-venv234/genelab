--!strict
-- Every gene in the game. Stats are MODIFIERS added to Balance.BaseStats.
-- Ability = the active ability it gives (Q/E/R/F). Passive = always-on effects.
local Types = require(script.Parent.Parent:WaitForChild("Types"))

local Genes: { [string]: Types.GeneDef } = {
	------------------------------------------------------------------ Common
	armor = {
		Id = "armor",
		Name = "Carapace",
		Rarity = "Common",
		Order = 1,
		Color = Color3.fromRGB(70, 70, 76), -- dark gray
		Stats = { HP = 60, Speed = -4, Damage = 0, AttackSpeed = 0, Size = 0.15 },
		Visual = "Plates",
		Description = "Thick slab plates on the back.",
		Ability = {
			Id = "ShellUp",
			Name = "Shell Up",
			Description = "Take 60% less damage for 2.5s. Can't move.",
			Cooldown = 9,
			Duration = 2.5,
			DamageReduction = 0.6,
		},
	},
	speed = {
		Id = "speed",
		Name = "Sprinter",
		Rarity = "Common",
		Order = 2,
		Color = Color3.fromRGB(245, 205, 40), -- yellow
		Stats = { HP = -20, Speed = 8, Damage = 0, AttackSpeed = 0.3, Size = 0 },
		Visual = "LongLegs",
		Description = "Longer, thinner legs.",
		Ability = {
			Id = "Dash",
			Name = "Dash",
			Description = "Burst 20 studs in your movement direction. Invulnerable for 0.3s.",
			Cooldown = 6,
			Distance = 20,
			Duration = 0.2,
			IFrames = 0.3,
		},
	},
	claws = {
		Id = "claws",
		Name = "Razor Claws",
		Rarity = "Common",
		Order = 3,
		Color = Color3.fromRGB(205, 40, 40), -- red
		Stats = { HP = -10, Speed = 0, Damage = 12, AttackSpeed = 0, Size = 0 },
		Visual = "Spikes",
		Description = "Spike blocks on the front.",
		Ability = {
			Id = "Rend",
			Name = "Rend",
			Description = "Next hit deals 2.5x damage and bleeds 4 dmg/s for 4s.",
			Cooldown = 8,
			DamageMultiplier = 2.5,
			BleedDps = 4,
			BleedDuration = 4,
		},
	},
	------------------------------------------------------------------ Uncommon
	venom = {
		Id = "venom",
		Name = "Venom Gland",
		Rarity = "Uncommon",
		Order = 4,
		Color = Color3.fromRGB(110, 210, 40), -- toxic green
		Stats = { HP = -10, Speed = 0, Damage = 4, AttackSpeed = 0, Size = 0 },
		Visual = "CheekSacs",
		Description = "Green venom sacs on the cheeks.",
		Ability = {
			Id = "ToxicBite",
			Name = "Toxic Bite",
			Description = "For 5s your hits poison: 3 dmg/s for 5s (refreshes).",
			Cooldown = 10,
			Duration = 5,
			PoisonDps = 3,
			PoisonDuration = 5,
		},
	},
	regen = {
		Id = "regen",
		Name = "Regen Tissue",
		Rarity = "Uncommon",
		Order = 5,
		Color = Color3.fromRGB(240, 130, 160), -- flesh pink
		Stats = { HP = 30, Speed = 0, Damage = -4, AttackSpeed = 0, Size = 0 },
		Visual = "FlankBulges",
		Description = "Pink regenerating bulges on the flanks.",
		Ability = {
			Id = "Regenerate",
			Name = "Regenerate",
			Description = "Heal 6% of max HP per second for 4s (24% total).",
			Cooldown = 14,
			Duration = 4,
			HealPercentPerSecond = 0.06,
		},
	},
	------------------------------------------------------------------ Rare
	spines = {
		Id = "spines",
		Name = "Bone Spines",
		Rarity = "Rare",
		Order = 6,
		Color = Color3.fromRGB(235, 228, 205), -- bone white
		Stats = { HP = 20, Speed = -2, Damage = 0, AttackSpeed = 0, Size = 0 },
		Visual = "SpineRow",
		Description = "A row of bone spikes along the spine. Reflects 20% of melee damage.",
		Passive = { Reflect = 0.2 },
		Ability = {
			Id = "Bristle",
			Name = "Bristle",
			Description = "Reflect 60% of melee damage for 3s.",
			Cooldown = 11,
			Duration = 3,
			ReflectPercent = 0.6,
		},
	},
	glow = {
		Id = "glow",
		Name = "Bioluminescence",
		Rarity = "Rare",
		Order = 7,
		Color = Color3.fromRGB(60, 230, 255), -- glowing cyan
		Stats = { HP = -15, Speed = 2, Damage = 0, AttackSpeed = 0, Size = 0 },
		Visual = "GlowStripes",
		Description = "Glowing stripes along the body.",
		Ability = {
			Id = "Flash",
			Name = "Flash",
			Description = "Enemy within 12 studs is slowed 40% for 2.5s and blinded for 1s.",
			Cooldown = 12,
			Radius = 12,
			SlowPercent = 0.4,
			SlowDuration = 2.5,
			BlindDuration = 1,
		},
	},
	muscle = {
		Id = "muscle",
		Name = "Mass Muscle",
		Rarity = "Rare",
		Order = 8,
		Color = Color3.fromRGB(150, 40, 60), -- deep maroon
		Stats = { HP = 40, Speed = -6, Damage = 8, AttackSpeed = 0, Size = 0.2 },
		Visual = "ShoulderBlocks",
		Description = "Huge shoulder muscles.",
		Ability = {
			Id = "GroundSlam",
			Name = "Ground Slam",
			Description = "0.5s wind-up, then 1.5x damage within 7 studs and a 0.6s stun. Dodgeable.",
			Cooldown = 10,
			Windup = 0.5,
			Radius = 7,
			DamageMultiplier = 1.5,
			StunDuration = 0.6,
		},
	},
	------------------------------------------------------------------ Epic
	chameleon = {
		Id = "chameleon",
		Name = "Chameleon Skin",
		Rarity = "Epic",
		Order = 9,
		Color = Color3.fromRGB(40, 165, 130), -- teal
		Stats = { HP = -10, Speed = 3, Damage = 0, AttackSpeed = 0, Size = 0 },
		Visual = "SideFins",
		Description = "Frilled color-shifting fins.",
		Ability = {
			Id = "Vanish",
			Name = "Vanish",
			Description = "Nearly invisible and untargetable for 3s (no auto-attacks while hidden). Your first hit after deals +50%.",
			Cooldown = 14,
			Duration = 3,
			BonusDamage = 0.5,
		},
	},
	echo = {
		Id = "echo",
		Name = "Echo Sense",
		Rarity = "Epic",
		Order = 10,
		Color = Color3.fromRGB(170, 110, 255), -- violet
		Stats = { HP = -10, Speed = 0, Damage = -2, AttackSpeed = 0.25, Size = 0 },
		Visual = "EarDishes",
		Description = "Big ear dishes. Shows enemy wind-up timing; perfect dodges refund half the dodge cooldown.",
		Passive = { WindupWarning = true, PerfectDodgeRefund = 0.5 },
		Ability = {
			Id = "EchoPing",
			Name = "Echo Ping",
			Description = "Reveal invisible enemies and reset your dodge.",
			Cooldown = 10,
		},
	},
	------------------------------------------------------------------ Breach-only (containment breach rewards)
	breach = {
		Id = "breach",
		Name = "Breach Core",
		Rarity = "Breach",
		Order = 11,
		Color = Color3.fromRGB(230, 30, 50), -- crimson
		Stats = { HP = 50, Speed = -2, Damage = 6, AttackSpeed = 0.1, Size = 0 },
		Visual = "BreachCore",
		Description = "A pulsing core torn from a breach creature.",
		Ability = {
			Id = "Rupture",
			Name = "Rupture",
			Description = "8-stud blast: 1.2x damage and 30% slow for 2s.",
			Cooldown = 12,
			Radius = 8,
			DamageMultiplier = 1.2,
			SlowPercent = 0.3,
			SlowDuration = 2,
		},
	},	------------------------------------------------------------------ Apex (jungle boss only)
	apex = {
		Id = "apex",
		Name = "Apex Crown",
		Rarity = "Apex",
		Order = 12,
		Color = Color3.fromRGB(120, 255, 90), -- toxic green-gold
		Stats = { HP = 70, Speed = 2, Damage = 5, AttackSpeed = 0.1, Size = 0.1 },
		Visual = "ApexCrown",
		Description = "A crest of glowing spikes taken from the Heart of the jungle's apex predator.",
		Ability = {
			Id = "Rupture", -- same blast mechanic as Rupture, bigger and stronger slow
			Name = "Apex Roar",
			Description = "12-stud roar: 1.1x damage and 45% slow for 2.5s.",
			Cooldown = 12,
			Radius = 12,
			DamageMultiplier = 1.1,
			SlowPercent = 0.45,
			SlowDuration = 2.5,
		},
	},
}

------------------------------------------------------------------------
-- Stage G: biome-exclusive genes (6 per biome). Each one: a stat trade-off + an ability that reuses
-- an existing combat mechanic with its own numbers. Boss genes (rarity Apex) only drop from that
-- biome's boss. `Biome` keeps them out of every other biome's sample / drop pool.
------------------------------------------------------------------------
local function derive(baseId: string, def: any)
	local base = Genes[baseId]
	local ability = table.clone(base.Ability)
	for k, v in def.Ability do
		(ability :: any)[k] = v
	end
	Genes[def.Id] = {
		Id = def.Id,
		Name = def.Name,
		Rarity = def.Rarity,
		Order = def.Order,
		Color = def.Color,
		Stats = def.Stats,
		Visual = base.Visual, -- reuses the base gene's body part (tinted with this gene's color)
		Description = def.Description,
		Passive = def.Passive,
		Biome = def.Biome,
		Ability = ability,
	}
end

local function stats(hp: number, speed: number, damage: number, attackSpeed: number, size: number)
	return { HP = hp, Speed = speed, Damage = damage, AttackSpeed = attackSpeed, Size = size }
end

-- Frozen Tundra
derive("armor", { Id = "thickfur", Name = "Thick Fur", Rarity = "Uncommon", Order = 13, Biome = "tundra", Color = Color3.fromRGB(235, 240, 250), Stats = stats(35, -3, 0, 0, 0.1),
	Description = "Dense white fur. Tough, a little slow.", Ability = { Name = "Fur Up", Description = "Take 45% less damage for 3s. Can't move.", Duration = 3, DamageReduction = 0.45, Cooldown = 9 } })
derive("regen", { Id = "antifreeze", Name = "Antifreeze Blood", Rarity = "Rare", Order = 14, Biome = "tundra", Color = Color3.fromRGB(120, 210, 255), Stats = stats(25, 0, -3, 0, 0),
	Description = "Blood that never freezes. Slows the cold meter.", Ability = { Name = "Warm Blood", Description = "Heal 7% of max HP per second for 4s (28% total).", HealPercentPerSecond = 0.07, Cooldown = 15 } })
derive("spines", { Id = "icearmor", Name = "Ice Armor", Rarity = "Rare", Order = 15, Biome = "tundra", Color = Color3.fromRGB(150, 215, 245), Stats = stats(45, -5, 0, 0, 0.1),
	Description = "Plates of living ice.", Ability = { Name = "Ice Mirror", Description = "Reflect 70% of melee damage for 3s.", ReflectPercent = 0.7, Cooldown = 12 } })
derive("glow", { Id = "frostbreath", Name = "Frost Breath", Rarity = "Epic", Order = 16, Biome = "tundra", Color = Color3.fromRGB(190, 235, 255), Stats = stats(-10, 0, 3, -0.1, 0),
	Description = "A freezing exhale.", Ability = { Name = "Frost Breath", Description = "Enemy within 14 studs is slowed 55% for 3s and blinded for 0.8s.", Radius = 14, SlowPercent = 0.55, SlowDuration = 3, BlindDuration = 0.8, Cooldown = 13 } })
derive("chameleon", { Id = "snowcamo", Name = "Snow Camouflage", Rarity = "Epic", Order = 17, Biome = "tundra", Color = Color3.fromRGB(245, 248, 255), Stats = stats(-15, 4, 0, 0, 0),
	Description = "White-on-white. Hard to see.", Ability = { Name = "Whiteout", Description = "Nearly invisible for 3.5s. Your first hit after deals +60%.", Duration = 3.5, BonusDamage = 0.6, Cooldown = 15 } })
derive("breach", { Id = "glacierheart", Name = "Glacier Heart", Rarity = "Apex", Order = 18, Biome = "tundra", Color = Color3.fromRGB(110, 190, 255), Stats = stats(65, -1, 4, 0, 0.15),
	Description = "A frozen heart from the Glacier Colossus.", Ability = { Name = "Avalanche", Description = "12-stud blast: 1.2x damage and 50% slow for 2.5s.", Radius = 12, DamageMultiplier = 1.2, SlowPercent = 0.5, SlowDuration = 2.5, Cooldown = 13 } })

-- Volcanic Wasteland
derive("armor", { Id = "heatscales", Name = "Heat Scales", Rarity = "Uncommon", Order = 19, Biome = "volcanic", Color = Color3.fromRGB(190, 80, 40), Stats = stats(25, -2, 2, 0, 0),
	Description = "Scorched scales that shrug off heat.", Ability = { Name = "Scale Guard", Description = "Take 50% less damage for 2.5s. Can't move.", DamageReduction = 0.5, Duration = 2.5, Cooldown = 9 } })
derive("claws", { Id = "magmaglands", Name = "Magma Glands", Rarity = "Rare", Order = 20, Biome = "volcanic", Color = Color3.fromRGB(255, 120, 30), Stats = stats(-10, 0, 10, 0, 0),
	Description = "Glands that spit molten rock.", Ability = { Name = "Magma Rend", Description = "Next hit deals 2.5x damage and burns 6 dmg/s for 4s.", BleedDps = 6, Cooldown = 9 } })
derive("breach", { Id = "sporepods", Name = "Explosive Spores", Rarity = "Rare", Order = 21, Biome = "volcanic", Color = Color3.fromRGB(255, 170, 60), Stats = stats(-5, 1, 4, 0, 0),
	Description = "Pods that burst when struck.", Ability = { Name = "Spore Burst", Description = "7-stud blast: 1.4x damage and 20% slow for 1.5s.", Radius = 7, DamageMultiplier = 1.4, SlowPercent = 0.2, SlowDuration = 1.5, Cooldown = 10 } })
derive("spines", { Id = "obsidian", Name = "Obsidian Plating", Rarity = "Epic", Order = 22, Biome = "volcanic", Color = Color3.fromRGB(40, 36, 48), Stats = stats(55, -6, 3, 0, 0.15),
	Description = "Black volcanic glass for armor.", Ability = { Name = "Glass Edge", Description = "Reflect 75% of melee damage for 3s.", ReflectPercent = 0.75, Cooldown = 12 } })
derive("speed", { Id = "cinderwing", Name = "Cinder Wings", Rarity = "Epic", Order = 23, Biome = "volcanic", Color = Color3.fromRGB(255, 90, 50), Stats = stats(-20, 6, 0, 0.2, 0),
	Description = "Ember-edged wings. Fast and fragile.", Ability = { Name = "Cinder Dash", Description = "Burst 28 studs. Invulnerable for 0.4s.", Distance = 28, IFrames = 0.4, Cooldown = 7 } })
derive("breach", { Id = "titancore", Name = "Titan Core", Rarity = "Apex", Order = 24, Biome = "volcanic", Color = Color3.fromRGB(255, 70, 20), Stats = stats(60, -2, 8, 0, 0.15),
	Description = "A molten core from the Magma Titan.", Ability = { Name = "Eruption", Description = "12-stud blast: 1.5x damage and 35% slow for 2s.", Radius = 12, DamageMultiplier = 1.5, SlowPercent = 0.35, SlowDuration = 2, Cooldown = 13 } })

-- Deep Ocean Trench
derive("regen", { Id = "gills", Name = "Gills", Rarity = "Uncommon", Order = 25, Biome = "ocean", Color = Color3.fromRGB(90, 190, 230), Stats = stats(10, 3, -2, 0, 0),
	Description = "Fringed gills along the neck.", Ability = { Name = "Tidal Mend", Description = "Heal 6% of max HP per second for 5s (30% total).", Duration = 5, Cooldown = 15 } })
derive("glow", { Id = "lure", Name = "Lure Light", Rarity = "Rare", Order = 26, Biome = "ocean", Color = Color3.fromRGB(80, 255, 220), Stats = stats(-10, 2, 0, 0.1, 0),
	Description = "A glowing lure on a stalk.", Ability = { Name = "Lure Flash", Description = "Enemy within 13 studs is slowed 45% for 2.5s and blinded for 1.2s.", Radius = 13, SlowPercent = 0.45, BlindDuration = 1.2, Cooldown = 12 } })
derive("armor", { Id = "pressureshell", Name = "Pressure Shell", Rarity = "Rare", Order = 27, Biome = "ocean", Color = Color3.fromRGB(50, 90, 150), Stats = stats(50, -4, 0, 0, 0.1),
	Description = "A shell built to survive the deep.", Ability = { Name = "Deep Shell", Description = "Take 65% less damage for 2.5s. Can't move.", DamageReduction = 0.65, Cooldown = 10 } })
derive("muscle", { Id = "tentacles", Name = "Tentacles", Rarity = "Epic", Order = 28, Biome = "ocean", Color = Color3.fromRGB(150, 70, 190), Stats = stats(25, -2, 6, 0, 0.1),
	Description = "Coiling arms. Long reach.", Ability = { Name = "Constrict", Description = "0.5s wind-up, then 1.6x damage within 9 studs and a 0.8s stun. Dodgeable.", Radius = 9, DamageMultiplier = 1.6, StunDuration = 0.8, Cooldown = 10 } })
derive("echo", { Id = "sonar", Name = "Sonar", Rarity = "Epic", Order = 29, Biome = "ocean", Color = Color3.fromRGB(110, 150, 255), Stats = stats(-10, 0, -2, 0.3, 0),
	Description = "Clicking sonar clicks. Shows enemy wind-ups.", Passive = { WindupWarning = true, PerfectDodgeRefund = 0.6 }, Ability = { Name = "Sonar Pulse", Description = "Reveal invisible enemies and reset your dodge.", Cooldown = 9 } })
derive("breach", { Id = "leviathan", Name = "Leviathan Scale", Rarity = "Apex", Order = 30, Biome = "ocean", Color = Color3.fromRGB(30, 90, 200), Stats = stats(75, -1, 5, 0.1, 0.2),
	Description = "A scale from the thing in the trench.", Ability = { Name = "Maelstrom", Description = "13-stud blast: 1.2x damage and 55% slow for 3s.", Radius = 13, DamageMultiplier = 1.2, SlowPercent = 0.55, SlowDuration = 3, Cooldown = 13 } })

-- Toxic Quarantine Zone (endgame: strongest + rarest)
derive("regen", { Id = "toxinimmune", Name = "Toxin Immunity", Rarity = "Uncommon", Order = 31, Biome = "toxic", Color = Color3.fromRGB(140, 220, 90), Stats = stats(30, 0, -2, 0, 0),
	Description = "Blood that filters poison. Slows the toxin meter.", Ability = { Name = "Purge", Description = "Heal 7% of max HP per second for 4s (28% total).", HealPercentPerSecond = 0.07, Cooldown = 14 } })
derive("venom", { Id = "mutagen", Name = "Mutagen Gland", Rarity = "Rare", Order = 32, Biome = "toxic", Color = Color3.fromRGB(190, 255, 70), Stats = stats(-10, 0, 7, 0, 0),
	Description = "Glands brimming with raw mutagen.", Ability = { Name = "Mutagen Bite", Description = "For 6s your hits poison: 5 dmg/s for 5s (refreshes).", Duration = 6, PoisonDps = 5, Cooldown = 11 } })
derive("regen", { Id = "rapidregen", Name = "Rapid Regeneration", Rarity = "Rare", Order = 33, Biome = "toxic", Color = Color3.fromRGB(255, 130, 170), Stats = stats(45, 0, -4, 0, 0.1),
	Description = "Wounds close almost instantly.", Ability = { Name = "Surge", Description = "Heal 9% of max HP per second for 4s (36% total).", HealPercentPerSecond = 0.09, Cooldown = 16 } })
derive("venom", { Id = "parasite", Name = "Parasitic Spores", Rarity = "Epic", Order = 34, Biome = "toxic", Color = Color3.fromRGB(110, 200, 60), Stats = stats(10, 0, 8, 0.1, 0),
	Description = "Spores that feed on the host.", Ability = { Name = "Infest", Description = "For 6s your hits poison: 6 dmg/s for 6s (refreshes).", Duration = 6, PoisonDps = 6, PoisonDuration = 6, Cooldown = 12 } })
derive("glow", { Id = "sporecloud", Name = "Spore Cloud", Rarity = "Epic", Order = 35, Biome = "toxic", Color = Color3.fromRGB(210, 255, 120), Stats = stats(-10, 2, 0, 0.15, 0),
	Description = "A drifting cloud of glowing spores.", Ability = { Name = "Spore Flash", Description = "Enemy within 14 studs is slowed 50% for 3s and blinded for 1.2s.", Radius = 14, SlowPercent = 0.5, SlowDuration = 3, BlindDuration = 1.2, Cooldown = 12 } })
derive("breach", { Id = "patientzero", Name = "Patient Zero Strain", Rarity = "Apex", Order = 36, Biome = "toxic", Color = Color3.fromRGB(170, 255, 40), Stats = stats(80, 0, 10, 0.15, 0.2),
	Description = "The original strain. Strongest gene in the game.", Ability = { Name = "Outbreak", Description = "14-stud blast: 1.6x damage and 40% slow for 3s.", Radius = 14, DamageMultiplier = 1.6, SlowPercent = 0.4, SlowDuration = 3, Cooldown = 12 } })

return Genes
