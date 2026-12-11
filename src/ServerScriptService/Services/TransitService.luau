--!strict
-- Biome Transit (Stage F). One place with streaming: "travel" = flash + loading screen, stream the
-- destination in, then move the player. Gate prompts and return-portal prompts are the only requests,
-- and the SERVER checks every one: range, not busy, and whether this player has earned the biome.
-- Unlock rule (Config/Biomes.Transit): wins OR the key mutation. Unlocks are saved forever.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes)
local Mutations = require(Shared.Config.Mutations)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local BattleService = require(script.Parent.BattleService)
local HallOfFameService = require(script.Parent.HallOfFameService)

local TransitService = {}

local T = Biomes.Transit
local traveling: { [Player]: boolean } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

-- Where a player arrives for a gate (nil if it can't be worked out).
local function destinationFor(gate: any): (Vector3?, Vector3?)
	if gate.Arrival then
		return gate.Arrival + Vector3.new(0, 4, 0), Vector3.new(0, 0, -1)
	end
	local s = gate.JungleSpot or gate.Spot
	if not s then
		return nil, nil
	end
	if gate.SpotFixedY then
		return s + Vector3.new(0, 2, 0), Vector3.new(0, 0, -1)
	end
	groundParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(s.X, 150, s.Z), Vector3.new(0, -300, 0), groundParams)
	return Vector3.new(s.X, (if hit then hit.Position.Y else 0) + 4, s.Z), Vector3.new(0, 0, -1)
end

local function requirementText(gate: any): string
	local parts = { string.format("%d wins", gate.Wins) }
	local m = gate.Mutation and Mutations[gate.Mutation]
	if m then
		table.insert(parts, "the mutation " .. m.Name)
	end
	return table.concat(parts, " OR ")
end

-- Unlock every biome this player has earned (and tell the server).
local function evaluate(player: Player)
	local profile = DataService:Get(player)
	if not profile then
		return
	end
	local changed = false
	for _, gate in T.Gates do
		local progress = Biomes.GateProgress(gate, profile)
		if progress.Eligible and not progress.Unlocked then
			profile.UnlockedBiomes[gate.Id] = true
			changed = true
			local how = if progress.ByWins then "wins" else "mutation"
			RemoteService:FireAllClients(RemoteNames.Events.BiomeUnlocked, player.DisplayName, gate.Name, gate.Color, how)
			RemoteService:Notify(player, string.format("BIOME UNLOCKED: %s! Head to the Transit Station.", gate.Name), "success")
		end
	end
	if changed then
		DataService:Sync(player)
		task.spawn(function()
			DataService:Save(player, false) -- unlocks are permanent: save right away
		end)
	end
end

local function finish(player: Player)
	traveling[player] = nil
	player:SetAttribute("Traveling", nil)
	if player.Parent then
		RemoteService:FireClient(RemoteNames.Events.TransitDone, player)
	end
end

-- target: a gate id, or "station" for the return portals.
local function travel(player: Player, target: string, source: BasePart)
	if traveling[player] or not alive(player) then
		return
	end
	local root = rootOf(player)
	if not root or not source.Parent then
		return
	end
	if (root.Position - source.Position).Magnitude > T.PromptDistance + T.DistanceSlack + source.Size.Magnitude / 2 then
		return -- not actually standing at the portal
	end
	if BattleService:IsBusy(player) then
		RemoteService:Notify(player, "Finish your battle before travelling.", "error")
		return
	end
	if player:GetAttribute("ControllingCreature") == true then
		RemoteService:Notify(player, "Switch back to yourself before travelling (press C).", "error")
		return
	end
	local profile = DataService:Get(player)
	if not profile then
		return
	end

	local gate: any = nil
	local dest: Vector3?, look: Vector3?
	if target == "station" then
		dest, look = T.ArrivalSpot + Vector3.new(0, 4, 0), Vector3.new(1, 0, 0)
	else
		gate = Biomes.GateById(target)
		if not gate then
			return
		end
		local progress = Biomes.GateProgress(gate, profile)
		if not progress.Eligible then
			RemoteService:Notify(player, string.format("%s is locked. Needs %s. (You have %d wins.)", gate.Name, requirementText(gate), progress.Wins), "error")
			return
		end
		evaluate(player) -- records the unlock + banner if this is the first time
		dest, look = destinationFor(gate)
	end
	if not dest or not look then
		RemoteService:Notify(player, "That destination isn't available right now.", "error")
		return
	end

	traveling[player] = true
	player:SetAttribute("Traveling", true)
	RemoteService:FireClient(RemoteNames.Events.TransitSequence, player, if gate then gate.Id else "station", T.SequenceSeconds)
	task.wait(T.SequenceSeconds * 0.55) -- screen is covered; now it's safe to move

	if not player.Parent or not alive(player) or BattleService:IsBusy(player) then
		finish(player) -- got hurt / pulled into a match mid-sequence: stay where you are
		return
	end
	local arrive = dest :: Vector3
	pcall(function()
		player:RequestStreamAroundAsync(arrive, T.StreamTimeout)
	end)
	local character = player.Character
	if not character or not alive(player) then
		finish(player)
		return
	end
	character:PivotTo(CFrame.lookAt(arrive, arrive + (look :: Vector3)))
	if gate then
		local stats = profile.BiomeStats[gate.Id]
		if not stats then
			stats = { Visits = 0 }
			profile.BiomeStats[gate.Id] = stats
		end
		stats.Visits += 1
		HallOfFameService:ReachedBiome(player, gate.Depth)
	end
	DataService:Sync(player)
	task.wait(T.SequenceSeconds * 0.45)
	finish(player)
end

local function bindPrompt(container: Instance, promptName: string, target: string?)
	local fill = container:FindFirstChild("PortalFill") :: BasePart?
	local prompt = fill and fill:FindFirstChild(promptName) :: ProximityPrompt?
	if not fill or not prompt then
		return
	end
	prompt.Triggered:Connect(function(player: Player)
		travel(player, target or tostring(container:GetAttribute("BiomeId")), fill)
	end)
end

function TransitService:Init() end

function TransitService:Start()
	for _, model in CollectionService:GetTagged("TransitGate") do
		bindPrompt(model, "TravelPrompt", nil)
	end
	for _, model in CollectionService:GetTagged("ReturnPortal") do
		bindPrompt(model, "ReturnPrompt", "station")
	end
	Players.PlayerRemoving:Connect(function(player)
		traveling[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(T.UnlockCheckSeconds)
			for _, player in Players:GetPlayers() do
				evaluate(player)
			end
		end
	end)
end

-- Debug helpers (DebugService calls these)
function TransitService:DebugEvaluate(player: Player)
	evaluate(player)
end

function TransitService:DebugTravel(player: Player, target: string)
	local gate = Biomes.GateById(target)
	local source = if target == "station" then workspace:FindFirstChild("ReturnPortals") else nil
	local part: BasePart? = nil
	if gate then
		local model = workspace.TransitStation.Gates:FindFirstChild("Gate_" .. gate.Id)
		part = model and model:FindFirstChild("PortalFill") :: BasePart?
	elseif source then
		local model = source:FindFirstChild("Return_jungle")
		part = model and model:FindFirstChild("PortalFill") :: BasePart?
	end
	if part then
		local root = rootOf(player)
		if root then
			root.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 0) + part.CFrame.LookVector * -4)
		end
		travel(player, target, part)
	end
end

function TransitService:IsTraveling(player: Player): boolean
	return traveling[player] == true
end

return TransitService
