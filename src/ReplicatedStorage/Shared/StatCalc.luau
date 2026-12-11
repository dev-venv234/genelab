--!strict
-- Pure function: genes (+ mutation later) -> final creature stats.
-- Used by BOTH the client preview and the server, so they always match.
local Config = script.Parent:WaitForChild("Config")
local Genes = require(Config:WaitForChild("Genes"))
local Mutations = require(Config:WaitForChild("Mutations"))
local Balance = require(Config:WaitForChild("Balance"))
local Types = require(script.Parent:WaitForChild("Types"))

local StatCalc = {}

-- Stats shown in UIs, in order, with display labels.
StatCalc.DisplayStats = {
	{ Key = "HP", Label = "HP" },
	{ Key = "Speed", Label = "Speed" },
	{ Key = "Damage", Label = "Damage" },
	{ Key = "AttackSpeed", Label = "Attack Speed" },
}

function StatCalc.IsValidGene(geneId: any): boolean
	return type(geneId) == "string" and Genes[geneId] ~= nil
end

function StatCalc.CountGenes(geneIds: { string }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, id in geneIds do
		counts[id] = (counts[id] or 0) + 1
	end
	return counts
end

local function round2(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

function StatCalc.Calculate(geneIds: { string }, mutationId: string?): Types.StatBlock
	local base = Balance.BaseStats
	local stats: { [string]: number } = {
		HP = base.HP,
		Speed = base.Speed,
		Damage = base.Damage,
		AttackSpeed = base.AttackSpeed,
		Size = base.Size,
	}
	for _, id in geneIds do
		local gene = Genes[id]
		if gene then
			for key, value in gene.Stats :: any do
				stats[key] += value
			end
		end
	end
	-- Mutation: multipliers first, then flat bonuses.
	local mutation = if mutationId then Mutations[mutationId] else nil
	if mutation then
		for key, mult in mutation.StatMultipliers or {} do
			stats[key] *= mult
		end
		for key, add in mutation.StatBonus or {} do
			stats[key] += add
		end
	end
	for key, minimum in Balance.StatMinimums :: any do
		stats[key] = math.max(stats[key], minimum)
	end
	for key, value in stats do
		stats[key] = round2(value)
	end
	stats.HP = math.floor(stats.HP + 0.5)
	return (stats :: any) :: Types.StatBlock
end

-- Matchmaking power tier (formula weights live in Balance.Queue.PowerTier).
function StatCalc.PowerTier(stats: Types.StatBlock): number
	local w = Balance.Queue.PowerTier
	local score = stats.HP * w.HP + stats.Damage * w.Damage + stats.Speed * w.Speed + stats.AttackSpeed * w.AttackSpeed
	return math.floor(score / w.Divisor + 1e-6)
end

-- Abilities a creature gets: one per DIFFERENT gene, in recipe order (Q, E, R, F).
-- A gene that appears more than once gives its ability once with a cooldown discount.
function StatCalc.GetAbilities(geneIds: { string }, mutationId: string?): { Types.AbilitySlot }
	local counts = StatCalc.CountGenes(geneIds)
	local seen: { [string]: boolean } = {}
	local slots: { Types.AbilitySlot } = {}
	for _, id in geneIds do
		local gene = Genes[id]
		if gene and not seen[id] and gene.Ability then
			seen[id] = true
			local slot = #slots + 1
			local key = Balance.Controls.AbilityKeys[slot]
			if not key then
				break
			end
			local cooldown = gene.Ability.Cooldown
			if counts[id] > 1 then
				cooldown *= Balance.Combat.DuplicateCooldownMultiplier
			end
			table.insert(slots, {
				Slot = slot,
				Key = key,
				GeneId = id,
				Ability = gene.Ability,
				Cooldown = round2(cooldown),
			})
		end
	end
	-- A mutation adds its secret ability on the secret key (G).
	local mutation = if mutationId then Mutations[mutationId] else nil
	if mutation then
		table.insert(slots, {
			Slot = #slots + 1,
			Key = Balance.Controls.SecretKey,
			GeneId = nil,
			Ability = mutation.Secret,
			Cooldown = mutation.Secret.Cooldown,
		})
	end
	return slots
end

-- Combined passives from a recipe (each gene counted once).
function StatCalc.GetPassives(geneIds: { string }): { Reflect: number, WindupWarning: boolean, PerfectDodgeRefund: number }
	local result = { Reflect = 0, WindupWarning = false, PerfectDodgeRefund = 0 }
	local seen: { [string]: boolean } = {}
	for _, id in geneIds do
		local gene = Genes[id]
		if gene and gene.Passive and not seen[id] then
			seen[id] = true
			result.Reflect += gene.Passive.Reflect or 0
			result.WindupWarning = result.WindupWarning or gene.Passive.WindupWarning == true
			result.PerfectDodgeRefund = math.max(result.PerfectDodgeRefund, gene.Passive.PerfectDodgeRefund or 0)
		end
	end
	return result
end

-- Which combo mutations a recipe qualifies for, plus all random ones.
function StatCalc.EligibleMutations(geneIds: { string }): ({ string }, { string })
	local have: { [string]: boolean } = {}
	for _, id in geneIds do
		have[id] = true
	end
	local combos, randoms = {}, {}
	for id, m in Mutations do
		if m.Kind == "Combo" then
			local ok = true
			for _, req in m.RequiredGenes or {} do
				if not have[req] then
					ok = false
				end
			end
			if ok then
				table.insert(combos, id)
			end
		else
			table.insert(randoms, id)
		end
	end
	table.sort(combos)
	table.sort(randoms)
	return combos, randoms
end

function StatCalc.Base(): Types.StatBlock
	return StatCalc.Calculate({})
end

-- Body color = even blend of all gene colors.
function StatCalc.BlendColor(geneIds: { string }): Color3
	local r, g, b, n = 0, 0, 0, 0
	for _, id in geneIds do
		local gene = Genes[id]
		if gene then
			r += gene.Color.R
			g += gene.Color.G
			b += gene.Color.B
			n += 1
		end
	end
	if n == 0 then
		return Color3.fromRGB(163, 162, 165)
	end
	return Color3.new(r / n, g / n, b / n)
end

return StatCalc
