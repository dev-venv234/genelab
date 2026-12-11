--!strict
-- Biome hazards (Stage G). One meter per player (attribute HazardMeter, 0..Max), driven by the biome
-- they're standing in (Biomes.<biome>.Hazard). Tundra: FREEZING. It fills away from warmth (campfires,
-- generator huts), is worse in a blizzard, is reduced by cold-resistant genes, and slows your creature.
-- Everything is server-side; the client only draws the meter.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage:WaitForChild("Shared").Config.Biomes)
local CreatureService = require(script.Parent.CreatureService)
local DataService = require(script.Parent.DataService)

local HazardService = {}

local meters: { [Player]: number } = {}

local function nearWarmth(root: BasePart, tag: string): boolean
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") then
			local radius = tonumber(part:GetAttribute("WarmthRadius")) or 20
			local d = (part.Position - root.Position) * Vector3.new(1, 0.4, 1)
			if d.Magnitude <= radius then
				return true
			end
		end
	end
	return false
end

-- Fraction of the fill removed by the genes on this player's active creature.
local function resistanceOf(player: Player, hazard: any): number
	local record = DataService:GetActiveCreature(player)
	if not record then
		return 0
	end
	local total = 0
	local seen: { [string]: boolean } = {}
	for _, id in record.Genes do
		if not seen[id] then
			seen[id] = true
			total += hazard.ResistGenes[id] or 0
		end
	end
	return math.min(total, hazard.MaxResist)
end

-- Slow (or restore) the player's creature walking speed.
local function applySlow(player: Player, slow: number)
	local c = CreatureService:GetActive(player)
	if not c or not c.Model.Parent then
		return
	end
	local base = c.Model:GetAttribute("BaseWalkSpeed")
	if not base then
		if slow <= 0 then
			return
		end
		base = c.Humanoid.WalkSpeed
		c.Model:SetAttribute("BaseWalkSpeed", base)
	end
	c.Humanoid.WalkSpeed = (base :: number) * (1 - slow)
	if slow <= 0 then
		c.Model:SetAttribute("BaseWalkSpeed", nil)
	end
end

local function tick(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local biome = if root then Biomes.BiomeAt(root.Position) else nil
	local hazard = if biome then biome.Hazard else nil
	local meter = meters[player] or 0
	if not hazard or not root then
		-- out of any hazard biome: warm back up quickly
		if meter > 0 or player:GetAttribute("HazardId") ~= nil then
			meters[player] = 0
			player:SetAttribute("HazardMeter", 0)
			player:SetAttribute("HazardId", nil)
			player:SetAttribute("HazardWarm", nil)
			applySlow(player, 0)
		end
		return
	end
	local warm = nearWarmth(root, hazard.WarmthTag)
	if warm then
		meter -= hazard.RecoverPerSecond * hazard.TickSeconds
	else
		local rate = hazard.FillPerSecond
		if workspace:GetAttribute(biome.Attr .. "Weather") == "Blizzard" then
			rate *= hazard.BlizzardFillMultiplier
		end
		meter += rate * (1 - resistanceOf(player, hazard)) * hazard.TickSeconds
	end
	meter = math.clamp(meter, 0, hazard.Max)
	meters[player] = meter
	player:SetAttribute("HazardId", hazard.Id)
	player:SetAttribute("HazardMeter", math.floor(meter * 10) / 10)
	player:SetAttribute("HazardWarm", warm)
	local slow = 0
	if meter >= hazard.SlowAbove then
		slow = hazard.SlowPercent * (if meter >= hazard.FreezeAt then 2 else 1)
	end
	applySlow(player, slow)
end

function HazardService:Init() end

function HazardService:Start()
	Players.PlayerRemoving:Connect(function(player)
		meters[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(tick, player)
				if not ok then
					warn("[HazardService] " .. tostring(err))
				end
			end
		end
	end)
	-- a fresh character (death, knockout, respawn) starts warm
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			meters[player] = 0
		end)
	end)
end

function HazardService:DebugSetMeter(player: Player, value: number)
	meters[player] = value
end

return HazardService
