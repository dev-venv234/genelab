--!strict
-- Arena predictions (Arena Expansion, stage 3). NOT gambling: see Balance.Predictions for the hard rules.
--   * Spectators watching a fight can pick a winner during a short window BEFORE the fight. Nothing is staked.
--   * The server locks the picks when the fight begins and pays only after ITS OWN battle result.
--   * A correct pick earns a fixed number of Prediction Points; a wrong pick costs nothing.
--   * Points can only be spent on cosmetics (titles, nameplate colors, stand emotes). They cannot be bought,
--     traded, or used for anything that touches battles. This file has no Marketplace / purchase code, on purpose.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local BattleService = require(script.Parent.BattleService)

local PredictionService = {}

local P = Balance.Predictions

type Window = {
	MatchId: number,
	InStadium: boolean,
	Names: { string },
	Creatures: { string },
	UserIds: { number },
	LocksAt: number, -- os.clock()
	Locked: boolean,
	Votes: { [number]: number }, -- [userId] = 1 | 2
}

local windows: { [number]: Window } = {}
local delayGiven: { [number]: number } = {} -- matchId -> seconds of window granted (set by PreFightDelay)
local liveFolder: Instance? = nil

local function today(): number
	return os.time() // 86400
end

local function serverTime(t: number): number
	return workspace:GetServerTimeNow() + (t - os.clock())
end

local function isFighter(window: Window, userId: number): boolean
	return table.find(window.UserIds, userId) ~= nil
end

local function spectatorsOf(matchId: number): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("SpectateMode") ~= nil and p:GetAttribute("Spectating") == matchId then
			table.insert(out, p)
		end
	end
	return out
end

local function split(window: Window): (number, number, number, number)
	local a, b = 0, 0
	for _, side in window.Votes do
		if side == 1 then
			a += 1
		else
			b += 1
		end
	end
	local total = a + b
	if total == 0 then
		return 0, 0, 0, 0
	end
	local pctA = math.floor(100 * a / total + 0.5)
	return a, b, pctA, 100 - pctA
end

local function stateFor(window: Window, player: Player): { [string]: any }
	local a, b, pctA, pctB = split(window)
	return {
		MatchId = window.MatchId,
		Phase = if window.Locked then "Locked" else "Open",
		LocksAt = serverTime(window.LocksAt),
		NameA = window.Names[1],
		NameB = window.Names[2],
		CreatureA = window.Creatures[1],
		CreatureB = window.Creatures[2],
		CountA = a,
		CountB = b,
		PctA = pctA,
		PctB = pctB,
		Pick = window.Votes[player.UserId],
	}
end

local function publishSplit(window: Window?)
	local live = liveFolder
	if not live then
		return
	end
	if window and window.InStadium then
		local _, _, pctA, pctB = split(window)
		live:SetAttribute("Stadium_PredA", pctA)
		live:SetAttribute("Stadium_PredB", pctB)
	else
		live:SetAttribute("Stadium_PredA", 0)
		live:SetAttribute("Stadium_PredB", 0)
	end
end

local function broadcast(window: Window)
	for _, p in spectatorsOf(window.MatchId) do
		RemoteService:FireClient(RemoteNames.Events.PredictionState, p, stateFor(window, p))
	end
	publishSplit(window)
end

------------------------------------------------------------------------
-- Picking
------------------------------------------------------------------------

local function pick(player: Player, matchId: any, side: any): (boolean, string)
	if type(matchId) ~= "number" or (side ~= 1 and side ~= 2) then
		return false, "Bad request."
	end
	local window = windows[matchId]
	if not window then
		return false, "Predictions aren't open for that fight."
	end
	if window.Locked or os.clock() >= window.LocksAt then
		return false, "Predictions are locked. The fight has started."
	end
	if isFighter(window, player.UserId) then
		return false, "Fighters can't predict their own fight."
	end
	if player:GetAttribute("SpectateMode") == nil or player:GetAttribute("Spectating") ~= matchId then
		return false, "Watch the fight first (stands or camera) to predict it."
	end
	if not DataService:Get(player) then
		return false, "Your data isn't loaded yet."
	end
	window.Votes[player.UserId] = side :: number
	broadcast(window)
	return true, string.format("You picked %s.", window.Names[side :: number])
end

------------------------------------------------------------------------
-- Locking + paying out (after the server's own result)
------------------------------------------------------------------------

local function lock(window: Window)
	if window.Locked then
		return
	end
	window.Locked = true
	broadcast(window)
end

local function award(player: Player, correct: boolean): (number, boolean, number)
	local profile = DataService:Get(player)
	if not profile then
		return 0, false, 0
	end
	local stats = profile.Stats :: any
	if not correct then
		stats.PredStreak = 0 -- a miss only resets the streak. It costs nothing.
		return 0, false, 0
	end
	stats.PredCorrect = (stats.PredCorrect or 0) + 1
	stats.PredStreak = (stats.PredStreak or 0) + 1
	stats.PredBestStreak = math.max(stats.PredBestStreak or 0, stats.PredStreak)
	local want = P.PointsPerCorrect + ((P.StreakBonus :: any)[stats.PredStreak] or 0)
	local daily = profile.PredictionDaily
	if daily.Day ~= today() then
		daily.Day = today()
		daily.Earned = 0
	end
	local room = math.max(0, P.DailyPointCap - daily.Earned)
	local give = math.min(want, room, math.max(0, P.MaxPoints - profile.PredictionPoints))
	daily.Earned += give
	profile.PredictionPoints += give
	return give, give < want, stats.PredStreak
end

local function settle(window: Window, winnerIndex: number)
	for userId, side in window.Votes do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			local correct = side == winnerIndex
			local give, capped, streak = award(player, correct)
			DataService:Sync(player)
			local state = stateFor(window, player)
			state.Phase = "Result"
			state.WinnerIndex = winnerIndex
			state.Correct = correct
			state.Points = give
			state.Capped = capped
			state.Streak = streak
			local profile = DataService:Get(player)
			state.Total = if profile then profile.PredictionPoints else 0
			RemoteService:FireClient(RemoteNames.Events.PredictionState, player, state)
		end
	end
end

------------------------------------------------------------------------
-- Cosmetics shop (the ONLY place points are spent)
------------------------------------------------------------------------

local function findItem(itemId: any): (any?, string?)
	if type(itemId) ~= "string" then
		return nil, nil
	end
	for kind, list in { Title = P.Shop.Titles, NameColor = P.Shop.NameColors, StandEmote = P.Shop.StandEmotes } do
		for _, item in list do
			if item.Id == itemId then
				return item, kind
			end
		end
	end
	return nil, nil
end

local function applyCosmetics(player: Player)
	local profile = DataService:Get(player)
	if not profile then
		return
	end
	local title = if profile.Cosmetics.Title then findItem(profile.Cosmetics.Title) else nil
	local color = if profile.Cosmetics.NameColor then findItem(profile.Cosmetics.NameColor) else nil
	player:SetAttribute("PredTitle", if title then title.Name else nil)
	player:SetAttribute("PredNameColor", if color then color.Color else nil)
end

local function buy(player: Player, itemId: any): (boolean, string)
	local item, kind = findItem(itemId)
	local profile = DataService:Get(player)
	if not item or not profile then
		return false, "That item doesn't exist."
	end
	if profile.Cosmetics.Owned[item.Id] then
		return false, "You already own that."
	end
	if profile.PredictionPoints < item.Cost then
		return false, string.format("Not enough Prediction Points (%d needed).", item.Cost)
	end
	profile.PredictionPoints -= item.Cost
	profile.Cosmetics.Owned[item.Id] = true
	DataService:Sync(player)
	task.spawn(function()
		DataService:Save(player, false)
	end)
	return true, string.format("Unlocked %s!", item.Name or item.Text)
end

local function equip(player: Player, kind: any, itemId: any): (boolean, string)
	local profile = DataService:Get(player)
	if not profile or (kind ~= "Title" and kind ~= "NameColor") then
		return false, "Bad request."
	end
	if itemId == nil then
		profile.Cosmetics[kind] = nil
	else
		local item, itemKind = findItem(itemId)
		if not item or itemKind ~= kind then
			return false, "That item doesn't exist."
		end
		if not profile.Cosmetics.Owned[item.Id] then
			return false, "You don't own that yet."
		end
		profile.Cosmetics[kind] = item.Id
	end
	applyCosmetics(player)
	DataService:Sync(player)
	return true, "Equipped."
end

-- Which stand emotes can this player use? (the SpectateService asks)
function PredictionService:OwnsEmote(player: Player, emoteId: string): boolean
	local profile = DataService:Get(player)
	return profile ~= nil and profile.Cosmetics.Owned[emoteId] == true
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function PredictionService:Init()
	RemoteService:OnInvoke(RemoteNames.Functions.PredictionPick, function(player: Player, matchId: any, side: any)
		return pick(player, matchId, side)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.PredictionShopBuy, function(player: Player, itemId: any)
		return buy(player, itemId)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.PredictionShopEquip, function(player: Player, kind: any, itemId: any)
		return equip(player, kind, itemId)
	end)
end

function PredictionService:Start()
	liveFolder = workspace:FindFirstChild("ArenaLive")

	-- 1. Ask for a window when someone other than the two fighters is online.
	BattleService.PreFightDelay = function(snapshot: any): number
		local bystanders = 0
		for _, p in Players:GetPlayers() do
			local fighter = false
			for _, f in snapshot.Fighters do
				if f.UserId == p.UserId then
					fighter = true
				end
			end
			if not fighter then
				bystanders += 1
			end
		end
		local seconds = if bystanders >= P.MinBystanders then P.WindowSeconds else 0
		delayGiven[snapshot.Id] = seconds
		return seconds
	end

	-- 2. Open the window when the match is made.
	BattleService.MatchStarted:Connect(function(snapshot: any)
		local seconds = delayGiven[snapshot.Id]
		delayGiven[snapshot.Id] = nil
		if not seconds or seconds <= 0 then
			return
		end
		local window: Window = {
			MatchId = snapshot.Id,
			InStadium = snapshot.InStadium,
			Names = { snapshot.Fighters[1].Name, snapshot.Fighters[2].Name },
			Creatures = { snapshot.Fighters[1].CreatureName, snapshot.Fighters[2].CreatureName },
			UserIds = { snapshot.Fighters[1].UserId, snapshot.Fighters[2].UserId },
			LocksAt = os.clock() + seconds,
			Locked = false,
			Votes = {},
		}
		windows[snapshot.Id] = window
		broadcast(window)
		task.delay(seconds, function()
			if windows[window.MatchId] == window then
				lock(window) -- backstop: lock even if the fight-began signal is late
			end
		end)
	end)

	-- 3. The fight begins: lock. 4. The server decides the winner: pay.
	BattleService.MatchFightBegan:Connect(function(snapshot: any)
		local window = windows[snapshot.Id]
		if window then
			lock(window)
		end
	end)
	BattleService.MatchEnded:Connect(function(snapshot: any, winnerIndex: number, _reason: string)
		local window = windows[snapshot.Id]
		if not window then
			return
		end
		windows[snapshot.Id] = nil
		if window.Locked then -- only locked picks are ever paid; a fight that never started pays nothing and costs nothing
			settle(window, winnerIndex)
		end
		publishSplit(nil)
	end)

	-- spectators who join mid-window get the current state; everyone gets a refresh each second
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Spectating"):Connect(function()
			local id = player:GetAttribute("Spectating")
			local window = if type(id) == "number" then windows[id] else nil
			if window then
				RemoteService:FireClient(RemoteNames.Events.PredictionState, player, stateFor(window, player))
			end
		end)
	end
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerAdded:Connect(watch)
	DataService.PlayerLoaded:Connect(applyCosmetics)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, window in windows do
				broadcast(window)
			end
		end
	end)
end

return PredictionService
