--!strict
-- REMOVE BEFORE LAUNCH (and set Balance.Debug.AllowDebugCommands = false).
-- Test commands, typed in chat as "/gl <command>". They only work inside Roblox Studio,
-- or for the place owner in a live server. Everyone else is ignored.
--   /gl biomass 500      add Biomass
--   /gl genes 2          add N copies of every gene
--   /gl reload           simulate leave + rejoin (save, forget, load again)
--   /gl save             save now
--   /gl failstore on|off Studio only: make every DataStore call fail
--   /gl peek             show what's actually stored for you
--   /gl failrejoin       Studio only: save, then rejoin while the DataStore is failing
--                        (you get kicked; your stored data must be untouched)
--   /gl forcemutation [id]  your next splice is guaranteed to mutate (random, or e.g. fortress)
--   /gl goto outer|mid|deep   teleport into a jungle zone
--   /gl breach           start a containment breach now
--   /gl bosshp N         set the breach boss's remaining HP
--   /gl breachends N     make the breach escape in N seconds
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Biomes = require(game:GetService("ReplicatedStorage").Shared.Config.Biomes)
local Genes = require(Shared.Config.Genes)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local LabService = require(script.Parent.LabService)
local EventService = require(script.Parent.EventService)
local WildService = require(script.Parent.WildService)
local TransitService = require(script.Parent.TransitService)
local HazardService = require(script.Parent.HazardService)
local CreatureService = require(script.Parent.CreatureService)
local BattleService = require(script.Parent.BattleService)
local ArenaVariantService = require(script.Parent.ArenaVariantService)
local CheckpointService = require(script.Parent.CheckpointService)
local ScooterService = require(script.Parent.ScooterService)
local Mutations = require(Shared.Config.Mutations)

local DebugService = {}

local function isAllowed(player: Player): boolean
	if Balance.Debug.AllowDebugCommands ~= true then
		return false
	end
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroup(game.CreatorId)
	end)
	return ok and rank >= 255
end

local commands: { [string]: (player: Player, args: { string }) -> string } = {
	biomass = function(player, args)
		local profile = DataService:Get(player)
		if not profile then
			return "No data loaded."
		end
		local amount = math.floor(tonumber(args[1]) or 500)
		profile.Biomass = math.max(0, profile.Biomass + amount)
		DataService:Sync(player)
		return string.format("Biomass is now %d.", profile.Biomass)
	end,
	genes = function(player, args)
		local profile = DataService:Get(player)
		if not profile then
			return "No data loaded."
		end
		local amount = math.floor(tonumber(args[1]) or 2)
		for id in Genes do
			profile.Genes[id] = math.max(0, (profile.Genes[id] or 0) + amount)
		end
		DataService:Sync(player)
		return string.format("Added %d of every gene.", amount)
	end,
	reload = function(player)
		return if DataService:Reload(player) then "Reloaded your data (simulated rejoin)." else "Reload failed - see Output."
	end,
	save = function(player)
		return if DataService:Save(player, false) then "Saved." else "Save failed - see Output."
	end,
	failstore = function(_player, args)
		if not RunService:IsStudio() then
			return "failstore only works in Studio."
		end
		local on = args[1] ~= "off"
		ServerStorage:SetAttribute("SimulateDataStoreFailure", on)
		return "Simulated DataStore failure is " .. (if on then "ON" else "OFF")
	end,
	breach = function()
		return if EventService:StartBreach() then "Containment breach started!" else "A breach is already running."
	end,
	bosshp = function(_player, args)
		return if EventService:DebugSetBossHP(tonumber(args[1]) or 100) then "Boss HP set." else "No breach running."
	end,
	breachends = function(_player, args)
		return if EventService:DebugEndsIn(tonumber(args[1]) or 5) then "Breach will escape soon." else "No breach running."
	end,
	goto = function(player, args)
		local want = (args[1] or "outer"):lower()
		local jungle = Biomes.Jungle
		local target: Vector3? = nil
		local label = ""
		for _, zone in jungle.Zones do
			if zone.Name:lower() == want then
				target = Vector3.new(0, 0, zone.ZStart - 20)
				label = zone.Title
			end
		end
		for _, lm in jungle.Landmarks do
			if lm.Id == want then
				target = lm.Position + Vector3.new(0, 0, 14)
				label = lm.Name
			end
		end
		if not target then
			local names = {}
			for _, zone in jungle.Zones do
				table.insert(names, zone.Name:lower())
			end
			for _, lm in jungle.Landmarks do
				table.insert(names, lm.Id)
			end
			return "Places: " .. table.concat(names, ", ")
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(Vector3.new(target.X, jungle.Bounds.Ceiling - 5, target.Z), Vector3.new(0, -400, 0), params)
		local character = player.Character
		if character then
			character:PivotTo(CFrame.new(target.X, (if hit then hit.Position.Y else 10) + 5, target.Z))
		end
		return "Teleported to " .. label .. "."
	end,
	wins = function(player, args)
		local profile = DataService:Get(player)
		if not profile then
			return "no profile"
		end
		profile.Stats.Wins = math.max(0, math.floor(tonumber(args[1]) or 0))
		DataService:Sync(player)
		return "Total wins set to " .. profile.Stats.Wins
	end,
	givemut = function(player, args)
		-- adds a test creature carrying the mutation (or, with "discover", just marks it discovered)
		local profile = DataService:Get(player)
		local id = args[1] or ""
		if args[2] == "discover" then
			profile.Discoveries[id] = true
		else
			table.insert(profile.Creatures, { Id = "dbg" .. id, Name = "Debug " .. id, Genes = { "speed" }, MutationId = id, Wins = 0, Losses = 0 })
		end
		DataService:Sync(player)
		return "ok " .. id
	end,
	droptest = function(player)
		local profile = DataService:Get(player)
		for i = #profile.Creatures, 1, -1 do
			if string.sub(profile.Creatures[i].Id, 1, 3) == "dbg" then
				table.remove(profile.Creatures, i)
			end
		end
		profile.Discoveries.plaguehost = nil
		DataService:Sync(player)
		return "test creatures removed"
	end,
	unlockcheck = function(player)
		TransitService:DebugEvaluate(player)
		local profile = DataService:Get(player)
		local list = {}
		for id in profile.UnlockedBiomes do
			table.insert(list, id)
		end
		table.sort(list)
		return "Unlocked: " .. table.concat(list, ", ")
	end,
	relock = function(player)
		local profile = DataService:Get(player)
		profile.UnlockedBiomes = { jungle = true }
		DataService:Sync(player)
		return "Biomes re-locked (except the Jungle)."
	end,
	travel = function(player, args)
		task.spawn(function()
			TransitService:DebugTravel(player, (args[1] or "station"):lower())
		end)
		return "Travelling..."
	end,
	gotob = function(player, args)
		-- /gl gotob <biome id | zone name | landmark id> : jump anywhere in any wild biome
		local want = (args[1] or ""):lower()
		local target: Vector3? = nil
		for _, biome in Biomes.Wild do
			if biome.Id == want then
				target = biome.Entrance or Vector3.new(0, 0, biome.EntranceZ - 20)
			end
			for _, zone in biome.Zones do
				if zone.Name:lower() == want then
					local midX = (biome.Bounds.MinX + biome.Bounds.MaxX) / 2
					target = Vector3.new(midX, 0, zone.ZStart - 30)
				end
			end
			for _, lm in biome.Landmarks do
				if lm.Id == want then
					target = lm.Position + Vector3.new(0, 0, 14)
				end
			end
		end
		if not target then
			return "Try: tundra, fields, caves, depths, hollow, t_station, t_cave ..."
		end
		local ceiling = 210
		local biome = Biomes.BiomeAt(Vector3.new(target.X, 0, target.Z))
		if biome then
			ceiling = biome.Bounds.Ceiling
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(Vector3.new(target.X, ceiling - 5, target.Z), Vector3.new(0, -400, 0), params)
		local character = player.Character
		if character then
			character:PivotTo(CFrame.new(target.X, (if hit then hit.Position.Y else 10) + 5, target.Z))
		end
		return "Teleported."
	end,
	cold = function(player, args)
		HazardService:DebugSetMeter(player, tonumber(args[1]) or 0)
		return "Hazard meter set to " .. tostring(tonumber(args[1]) or 0)
	end,
	mkcreature = function(player)
		-- a ready-to-fight test specimen (claws + armor + speed), set active and spawned next to you
		local profile = DataService:Get(player)
		if not profile then
			return "no profile"
		end
		local id = "dbgbeast" .. tostring(os.time())
		local record = { Id = id, Name = "Debug Beast", Genes = { "claws", "armor", "speed" }, MutationId = nil, Wins = 0, Losses = 0 }
		table.insert(profile.Creatures, record)
		profile.ActiveCreatureId = id
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			CreatureService:Despawn(player)
			CreatureService:Spawn(player, record, CFrame.new(root.Position + root.CFrame.LookVector * 8 - Vector3.new(0, 2.5, 0)))
		end
		DataService:Sync(player)
		return "Debug Beast is ready."
	end,
	botmatch = function(_player, args)
		local ok, msg = BattleService:DebugStartBotMatch(tonumber(args[1]), tonumber(args[2]))
		return msg
	end,
	predset = function(player, args)
		-- /gl predset points 500 | streak 2 | daily 195   (Studio test helper; real players can't do this)
		local profile = DataService:Get(player)
		local what, n = tostring(args[1] or ""), math.floor(tonumber(args[2]) or 0)
		if what == "points" then
			profile.PredictionPoints = n
		elseif what == "streak" then
			profile.Stats.PredStreak = n
		elseif what == "daily" then
			profile.PredictionDaily = { Day = os.time() // 86400, Earned = n }
		else
			return "usage: predset points|streak|daily <number>"
		end
		DataService:Sync(player)
		return string.format("points %d | streak %d | correct %d | daily earned %d", profile.PredictionPoints, profile.Stats.PredStreak or 0, profile.Stats.PredCorrect or 0, profile.PredictionDaily.Earned)
	end,
	scooter = function(player, args)
		if args[1] == "why" then
			return ScooterService:DebugReason(player)
		end
		return ScooterService:DebugToggle(player)
	end,
	idscan = function(player, args)
		-- /gl idscan [wipe] : the guard scans you again; 'wipe' removes your badge first so he issues a new one
		CheckpointService:DebugRescan(player, args[1] == "wipe")
		return "Walk near the guard at the checkpoint"
	end,
	arenavariant = function(_player, args)
		-- /gl arenavariant flat|pillars|hazard|tundra|volcanic|ocean|toxic  : forces the NEXT stadium match's floor
		local id = tostring(args[1] or "")
		if ArenaVariantService:DebugForce(id) then
			return "Next stadium match: " .. id
		end
		return "Options: flat, pillars, hazard, tundra, volcanic, ocean, toxic"
	end,
	queue = function(player)
		BattleService:Enqueue(player)
		return "Queued (a practice bot joins after a few seconds in Studio)."
	end,
	weather = function(_player, args)
		local want = if (args[1] or ""):lower() == "clear" then "Clear" else "Rain"
		WildService:DebugWeather(want, args[2])
		return "Jungle weather: " .. want
	end,
	spawnboss = function(_player, args)
		WildService:DebugSpawnBoss(args[1])
		return "Boss: " .. WildService:DebugCounts()
	end,
	forcemutation = function(player, args)
		local id = args[1]
		if id and id ~= "" and id ~= "random" and not Mutations[id] then
			local ids = {}
			for key in Mutations do
				table.insert(ids, key)
			end
			table.sort(ids)
			return "Unknown mutation. Options: random, " .. table.concat(ids, ", ")
		end
		LabService:ForceNextMutation(player, if id and Mutations[id] then id else nil)
		return "Your next splice will mutate (" .. (if id and Mutations[id] then Mutations[id].Name else "random") .. ")."
	end,
	failrejoin = function(player)
		if not RunService:IsStudio() then
			return "failrejoin only works in Studio."
		end
		if not DataService:Save(player, true) then
			return "Initial save failed."
		end
		local before = HttpService:JSONEncode(DataService:PeekStored(player.UserId))
		ServerStorage:SetAttribute("SimulateDataStoreFailure", true)
		DataService:ForgetAndLoad(player) -- should fail 3x and kick, without writing anything
		ServerStorage:SetAttribute("SimulateDataStoreFailure", false)
		local after = HttpService:JSONEncode(DataService:PeekStored(player.UserId))
		return string.format("Stored data unchanged: %s | kicked: %s", tostring(before == after), tostring(player.Parent == nil or DataService:Get(player) == nil))
	end,
	peek = function(player)
		local stored = DataService:PeekStored(player.UserId)
		if type(stored) ~= "table" then
			return "Nothing stored (or the store failed)."
		end
		return "Stored: " .. HttpService:JSONEncode(stored)
	end,
}

-- Runs one command line like "biomass 500". Returns a message.
function DebugService:Run(player: Player, line: string): string
	if not isAllowed(player) then
		return "Not allowed."
	end
	local args = string.split(string.lower(line), " ")
	local name = table.remove(args, 1) or ""
	local command = commands[name]
	if not command then
		return "Commands: biomass N, genes N, forcemutation [id], goto zone, breach, bosshp N, breachends N, reload, save, failstore on|off, failrejoin, peek"
	end
	local result = command(player, args)
	print(string.format("[DebugService] %s ran /gl %s -> %s", player.Name, line, result))
	return result
end

function DebugService:Init()
	if Balance.Debug.AllowDebugCommands ~= true then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "GeneLabDebugCommand"
	command.PrimaryAlias = "/gl"
	command.Parent = TextChatService
	command.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or not isAllowed(player) then
			return
		end
		local line = text:gsub("^%s*/gl%s*", "")
		RemoteService:Notify(player, DebugService:Run(player, line), "info")
	end)

	-- Studio-only hook so automated tests can run commands without typing in chat.
	if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "GeneLabDebugHook"
		hook.OnInvoke = function(player: Player, line: string)
			return DebugService:Run(player, line)
		end
		hook.Parent = ServerStorage
	end
end

function DebugService:Start() end

return DebugService
