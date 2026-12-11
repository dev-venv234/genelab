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

return Genes
