--!strict
-- Loading and saving player data.
--  * One DataStore, key Player_<UserId>. Writes ONLY with UpdateAsync.
--  * Load/save retry 3x with backoff. If loading fails the player is kicked - we never
--    hand out a blank save that could overwrite their real data.
--  * Session lock: while one server has a player loaded, other servers won't overwrite them.
--  * Saves on leave, autosaves every Balance.Data.AutosaveSeconds, saves everyone on shutdown.
--  * DataVersion + migrate() so the save format can change later.
-- In an UNPUBLISHED place in Studio (no DataStore access) it falls back to an in-memory test
-- store that is wiped when the playtest stops.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local LabUpgrades = require(Shared.Config.LabUpgrades)
local Graphics = require(Shared.Config.Graphics)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)

local DataService = {}

local D = Balance.Data
local profiles: { [Player]: Types.PlayerData } = {}
local runtime: { [Player]: { IsIncubating: boolean } } = {}
local saveBusy: { [Player]: boolean } = {}
local loading: { [Player]: boolean } = {}

local loadedEvent = Instance.new("BindableEvent")
DataService.PlayerLoaded = loadedEvent.Event -- (player)

------------------------------------------------------------------------
-- Store (real DataStore, or an in-memory test store in unpublished Studio)
------------------------------------------------------------------------

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[deepCopy(k)] = deepCopy(v)
	end
	return copy
end

-- In-memory stand-in for a DataStore (same UpdateAsync/GetAsync shape).
local MockStore = {}
MockStore.__index = MockStore
function MockStore.new(): any
	return setmetatable({ Data = {} }, MockStore)
end
function MockStore:UpdateAsync(key: string, transform: (any) -> any): any
	local result = transform(deepCopy(self.Data[key]))
	if result ~= nil then
		self.Data[key] = deepCopy(result)
		return deepCopy(result)
	end
	return deepCopy(self.Data[key])
end
function MockStore:GetAsync(key: string): any
	return deepCopy(self.Data[key])
end

local store: any = nil
local usingMock = false
local namedStores: { [string]: any } = {} -- other DataStores (trade log, discoveries)
local mockStores: { [string]: any } = {}

local function useMock(reason: string)
	if not usingMock then
		usingMock = true
		store = MockStore.new()
		table.clear(namedStores)
		warn("[DataService] " .. reason .. " Using an in-memory TEST store - data will not persist after this playtest. Publish the place and enable Studio API access to test real saving.")
	end
end

local function simulatedFailure(): boolean
	if not RunService:IsStudio() then
		return false
	end
	return Balance.Debug.SimulateDataStoreFailure == true or ServerStorage:GetAttribute("SimulateDataStoreFailure") == true
end

-- Runs fn with retries + backoff. Returns (ok, resultOrError).
local function withRetries(label: string, fn: () -> any): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, D.MaxRetries do
		local ok, result = pcall(function()
			if simulatedFailure() then
				error("Simulated DataStore failure (debug)")
			end
			return fn()
		end)
		if ok then
			return true, result
		end
		lastErr = result
		local message = tostring(result)
		if RunService:IsStudio() and not usingMock and (message:find("StudioAccessToApisNotAllowed") or message:find("API Services") or message:find("publish")) then
			useMock("DataStores aren't available in this Studio session.")
		else
			warn(string.format("[DataService] %s failed (attempt %d/%d): %s", label, attempt, D.MaxRetries, message))
		end
		if attempt < D.MaxRetries then
			task.wait(D.RetryBackoff[attempt] or 1)
		end
	end
	return false, lastErr
end

------------------------------------------------------------------------
-- Shape, defaults and migration
------------------------------------------------------------------------

local function keyFor(userId: number): string
	return D.KeyPrefix .. tostring(userId)
end

local function newProfile(): Types.PlayerData
	local genes: { [string]: number } = {}
	for id, count in Balance.StarterGenes :: any do
		genes[id] = count
	end
	return {
		DataVersion = D.DataVersion,
		Biomass = 0,
		LabLevel = 1,
		Genes = genes,
		Creatures = {},
		ActiveCreatureId = nil,
		Discoveries = {},
		Landmarks = {},
		UnlockedBiomes = { jungle = true },
		BiomeStats = {},
		PredictionPoints = 0,
		PredictionDaily = { Day = 0, Earned = 0 },
		Cosmetics = { Owned = {} },
		Stats = { Battles = 0, Wins = 0, WinStreak = 0, BestStreak = 0, HighestBiome = 0 },
		NextSpecimenNumber = 1,
		Settings = {},
		Badge = { Number = "", IssuedAt = 0 },
	}
end

-- Only known keys with valid values survive. Missing keys mean "use the mode's default";
-- a missing Mode means "auto-detect on this device".
local function cleanSettings(raw: any): Types.PlayerSettings
	local clean: any = {}
	if type(raw) ~= "table" then
		return clean
	end
	if type(raw.Mode) == "string" and table.find(Graphics.Modes, raw.Mode) then
		clean.Mode = raw.Mode
	end
	for _, key in { "Shadows", "PostProcessing", "AmbientSound" } do
		if type(raw[key]) == "boolean" then
			clean[key] = raw[key]
		end
	end
	if type(raw.Particles) == "string" and (Graphics.ParticleRate :: any)[raw.Particles] ~= nil then
		clean.Particles = raw.Particles
	end
	return clean
end

-- Bring any older save up to the current DataVersion, and fill in missing fields.
function DataService.migrate(data: any): Types.PlayerData
	local version = tonumber(data.DataVersion) or 0

	if version < 1 then
		-- Pre-versioned saves: nothing to convert yet, defaults are filled in below.
		version = 1
	end
	if version < 2 then
		-- v2 (expansion Stage A): graphics/sound settings.
		data.Settings = {}
		version = 2
	end
	if version < 3 then
		-- v3 (expansion Stage B): Hall of Fame stats.
		if type(data.Stats) == "table" then
			data.Stats.WinStreak = 0
			data.Stats.BestStreak = 0
			data.Stats.HighestBiome = 0
		end
		version = 3
	end
	if version < 4 then
		-- v4 (expansion Stage E): discovered jungle landmarks.
		data.Landmarks = {}
		version = 4
	end

	if version < 5 then
		-- v5 (expansion Stage F): biome unlocks + per-biome stats. Total wins already lives in Stats.Wins.
		data.UnlockedBiomes = { jungle = true }
		data.BiomeStats = {}
		version = 5
	end

	if version < 6 then
		-- v6 (arena expansion): prediction points, daily cap tracker, cosmetics, prediction stats
		data.PredictionPoints = 0
		data.PredictionDaily = { Day = 0, Earned = 0 }
		data.Cosmetics = { Owned = {} }
		if type(data.Stats) == "table" then
			data.Stats.PredCorrect = 0
			data.Stats.PredStreak = 0
			data.Stats.PredBestStreak = 0
		end
		version = 6
	end

	if version < 7 then
		-- v7 (ZETA LABS): staff ID badge, issued by the security guard on the player's first visit
		data.Badge = { Number = "", IssuedAt = 0 }
		version = 7
	end

	data.DataVersion = version

	local defaults = newProfile() :: any
	for key, value in defaults do
		if data[key] == nil then
			data[key] = value
		end
	end
	if type(data.Stats) ~= "table" then
		data.Stats = { Battles = 0, Wins = 0 }
	end
	data.Stats.Battles = tonumber(data.Stats.Battles) or 0
	data.Stats.Wins = tonumber(data.Stats.Wins) or 0
	for _, key in { "WinStreak", "BestStreak", "HighestBiome", "PredCorrect", "PredStreak", "PredBestStreak" } do
		data.Stats[key] = math.max(0, math.floor(tonumber(data.Stats[key]) or 0))
	end
	data.LabLevel = math.clamp(math.floor(tonumber(data.LabLevel) or 1), 1, LabUpgrades.MaxLevel)
	data.Biomass = math.max(0, tonumber(data.Biomass) or 0)
	data.Settings = cleanSettings(data.Settings)
	if type(data.Landmarks) ~= "table" then
		data.Landmarks = {}
	end
	for id, v in data.Landmarks do
		if type(id) ~= "string" or v ~= true then
			data.Landmarks[id] = nil
		end
	end
	if type(data.UnlockedBiomes) ~= "table" then
		data.UnlockedBiomes = {}
	end
	for id, v in data.UnlockedBiomes do
		if type(id) ~= "string" or v ~= true then
			data.UnlockedBiomes[id] = nil
		end
	end
	data.UnlockedBiomes.jungle = true -- the Jungle is always free
	if type(data.BiomeStats) ~= "table" then
		data.BiomeStats = {}
	end
	if type(data.Badge) ~= "table" then
		data.Badge = { Number = "", IssuedAt = 0 }
	end
	data.Badge.Number = if type(data.Badge.Number) == "string" then data.Badge.Number:sub(1, 12) else ""
	data.Badge.IssuedAt = math.max(0, math.floor(tonumber(data.Badge.IssuedAt) or 0))
	data.PredictionPoints = math.clamp(math.floor(tonumber(data.PredictionPoints) or 0), 0, 1000000)
	if type(data.PredictionDaily) ~= "table" then
		data.PredictionDaily = { Day = 0, Earned = 0 }
	end
	data.PredictionDaily.Day = math.floor(tonumber(data.PredictionDaily.Day) or 0)
	data.PredictionDaily.Earned = math.max(0, math.floor(tonumber(data.PredictionDaily.Earned) or 0))
	if type(data.Cosmetics) ~= "table" then
		data.Cosmetics = { Owned = {} }
	end
	if type(data.Cosmetics.Owned) ~= "table" then
		data.Cosmetics.Owned = {}
	end
	for id, v in data.Cosmetics.Owned do
		if type(id) ~= "string" or v ~= true then
			data.Cosmetics.Owned[id] = nil
		end
	end
	if type(data.Cosmetics.Title) ~= "string" then data.Cosmetics.Title = nil end
	if type(data.Cosmetics.NameColor) ~= "string" then data.Cosmetics.NameColor = nil end
	for id, st in data.BiomeStats do
		if type(id) ~= "string" or type(st) ~= "table" then
			data.BiomeStats[id] = nil
		else
			st.Visits = math.max(0, math.floor(tonumber(st.Visits) or 0))
		end
	end
	for _, creature in data.Creatures do
		creature.Wins = tonumber(creature.Wins) or 0
		creature.Losses = tonumber(creature.Losses) or 0
	end
	return data :: Types.PlayerData
end

local function lockIsForeign(old: any): boolean
	local lock = type(old) == "table" and old.SessionLock
	if type(lock) ~= "table" then
		return false
	end
	if lock.JobId == game.JobId then
		return false
	end
	return os.time() - (tonumber(lock.Time) or 0) < D.SessionLockStaleSeconds
end

------------------------------------------------------------------------
-- Load / save
------------------------------------------------------------------------

local function save(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	while saveBusy[player] do
		task.wait()
	end
	saveBusy[player] = true
	local snapshot = deepCopy(profile)
	local blockedByLock = false
	local ok, err = withRetries("Save " .. player.Name, function()
		blockedByLock = false
		store:UpdateAsync(keyFor(player.UserId), function(old: any)
			if lockIsForeign(old) then
				blockedByLock = true
				return nil -- another server owns this player's data; don't overwrite it
			end
			snapshot.SessionLock = if release then nil else { JobId = game.JobId, Time = os.time() }
			return snapshot
		end)
	end)
	saveBusy[player] = nil
	if blockedByLock then
		warn("[DataService] Save for " .. player.Name .. " skipped: another server holds their session lock.")
		return false
	end
	if not ok then
		warn("[DataService] Save for " .. player.Name .. " FAILED after retries (data kept in memory, will retry): " .. tostring(err))
	end
	return ok
end

local function load(player: Player)
	if profiles[player] or loading[player] then
		return
	end
	loading[player] = true
	local locked = false
	local ok, result = withRetries("Load " .. player.Name, function()
		locked = false
		local data = store:UpdateAsync(keyFor(player.UserId), function(old: any)
			if lockIsForeign(old) then
				locked = true
				return nil
			end
			local data = if type(old) == "table" then DataService.migrate(old) else newProfile()
			;(data :: any).SessionLock = { JobId = game.JobId, Time = os.time() }
			return data
		end)
		if locked then
			error("Session locked by another server")
		end
		return data
	end)
	loading[player] = nil

	if not ok or type(result) ~= "table" then
		warn("[DataService] Load FAILED for " .. player.Name .. " - kicking without creating a blank save. " .. tostring(result))
		player:Kick(if locked then D.LockedMessage else D.LoadFailMessage)
		return
	end
	if not player.Parent then
		-- Left while loading: release the lock we just took.
		profiles[player] = result
		save(player, true)
		profiles[player] = nil
		return
	end

	local profile = result :: any
	profile.SessionLock = nil
	profiles[player] = profile
	runtime[player] = { IsIncubating = false }
	loadedEvent:Fire(player)
	DataService:Sync(player)
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function DataService:Init()
	if RunService:IsStudio() and game.PlaceId == 0 then
		useMock("This place isn't published yet.")
	else
		store = DataStoreService:GetDataStore(D.StoreName)
	end

	RemoteService:OnInvoke(RemoteNames.Functions.GetPlayerData, function(player: Player)
		return DataService:GetClientView(player)
	end)

	-- Graphics/sound settings. Purely cosmetic, but still validated and rate-limited.
	RemoteService:OnInvoke(RemoteNames.Functions.UpdateSettings, function(player: Player, raw: any)
		local profile = profiles[player]
		if not profile then
			return false
		end
		profile.Settings = cleanSettings(raw)
		return true
	end)
end

function DataService:Start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		-- Defer so other services finish their own PlayerRemoving changes first (battle results, etc).
		task.defer(function()
			if profiles[player] then
				save(player, true)
			end
			profiles[player] = nil
			runtime[player] = nil
		end)
	end)

	-- Autosave
	task.spawn(function()
		while true do
			task.wait(D.AutosaveSeconds)
			for player in profiles do
				if player.Parent then
					task.spawn(save, player, false)
				end
			end
		end
	end)

	-- Shutdown: save everyone and wait (up to ShutdownTimeout).
	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < D.ShutdownTimeout do
			task.wait(0.1)
		end
	end)
end

------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------

function DataService:Get(player: Player): Types.PlayerData?
	return profiles[player]
end

function DataService:IsUsingTestStore(): boolean
	return usingMock
end

-- Another DataStore by name (falls back to an in-memory test store with the player store).
function DataService:GetStore(name: string): any
	if usingMock then
		mockStores[name] = mockStores[name] or MockStore.new()
		return mockStores[name]
	end
	if not namedStores[name] then
		namedStores[name] = DataStoreService:GetDataStore(name)
	end
	return namedStores[name]
end

-- Run a store call with the standard retries + backoff. fn receives the store to use.
function DataService:WithRetries(label: string, storeName: string, fn: (any) -> any): (boolean, any)
	return withRetries(label, function()
		return fn(DataService:GetStore(storeName))
	end)
end

function DataService:Save(player: Player, release: boolean?): boolean
	return save(player, release == true)
end

-- Debug: what's currently stored for a user (not the in-memory copy).
function DataService:PeekStored(userId: number): any
	local ok, result = withRetries("Peek", function()
		return store:GetAsync(keyFor(userId))
		end)
	return if ok then result else nil
end

-- Debug: simulate leave + rejoin for a player (save & release, forget, load again).
function DataService:Reload(player: Player): boolean
	if not profiles[player] then
		return false
	end
	if not save(player, true) then
		return false
	end
	profiles[player] = nil
	runtime[player] = nil
	load(player)
	return profiles[player] ~= nil
end

-- Debug: forget the in-memory profile and load from the store again (no save first).
function DataService:ForgetAndLoad(player: Player)
	profiles[player] = nil
	runtime[player] = nil
	load(player)
end

function DataService:SetIncubating(player: Player, value: boolean)
	local rt = runtime[player]
	if rt then
		rt.IsIncubating = value
	end
end

function DataService:IsIncubating(player: Player): boolean
	local rt = runtime[player]
	return rt ~= nil and rt.IsIncubating
end

function DataService:FindCreature(player: Player, creatureId: any): Types.CreatureRecord?
	local profile = profiles[player]
	if not profile or type(creatureId) ~= "string" then
		return nil
	end
	for _, creature in profile.Creatures do
		if creature.Id == creatureId then
			return creature
		end
	end
	return nil
end

function DataService:GetActiveCreature(player: Player): Types.CreatureRecord?
	local profile = profiles[player]
	if not profile or not profile.ActiveCreatureId then
		return nil
	end
	return DataService:FindCreature(player, profile.ActiveCreatureId)
end

function DataService:GetLabLevel(player: Player): LabUpgrades.LabLevel
	local profile = profiles[player]
	return LabUpgrades.Get(if profile then profile.LabLevel else 1)
end

-- Only this player's own data. Never includes other players.
function DataService:GetClientView(player: Player): Types.ClientView?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local active = DataService:GetActiveCreature(player)
	local rt = runtime[player]
	return {
		Genes = table.clone(profile.Genes),
		Biomass = profile.Biomass,
		LabLevel = profile.LabLevel,
		Creatures = deepCopy(profile.Creatures),
		ActiveCreatureId = profile.ActiveCreatureId,
		ActiveCreature = if active then deepCopy(active) else nil,
		StorageCapacity = LabUpgrades.Get(profile.LabLevel).Storage,
		IsIncubating = if rt then rt.IsIncubating else false,
		Stats = table.clone(profile.Stats),
		Discoveries = table.clone(profile.Discoveries),
		Landmarks = table.clone(profile.Landmarks),
		UnlockedBiomes = table.clone(profile.UnlockedBiomes),
		PredictionPoints = profile.PredictionPoints,
		Cosmetics = { Owned = table.clone(profile.Cosmetics.Owned), Title = profile.Cosmetics.Title, NameColor = profile.Cosmetics.NameColor },
		Settings = table.clone(profile.Settings),
	}
end

-- Push the latest view to the player's client.
function DataService:Sync(player: Player)
	local view = DataService:GetClientView(player)
	if view then
		RemoteService:FireClient(RemoteNames.Events.PlayerDataChanged, player, view)
	end
end

return DataService
