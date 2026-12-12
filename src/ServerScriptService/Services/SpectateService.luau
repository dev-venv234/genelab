--!strict
-- Arena spectating (Arena Expansion, stage 2).
--  * Publishes the live stadium / featured match to workspace.ArenaLive (attributes) for the jumbotrons.
--  * Spectate terminals: list the live fights, then sit in the stands or watch by camera.
--  * Emote reactions over the stands (rate-limited, server-validated).
-- Spectators never lose anything and nothing here touches battles: it only READS match snapshots.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local BattleService = require(script.Parent.BattleService)
local PredictionService = require(script.Parent.PredictionService)

local SpectateService = {}

local A = Balance.Arena
local liveFolder: Folder
local lastEmoteAt: { [Player]: number } = {}
local lastHp: { [number]: { number } } = {} -- [matchId] = { hpA, hpB } for spotting big hits
local pulseCount = 0
local celebrateCount = 0

------------------------------------------------------------------------
-- Live data for the screens
------------------------------------------------------------------------

local function maxTier(snap: any): number
	local t = 0
	for _, f in snap.Fighters do
		t = math.max(t, f.Tier)
	end
	return t
end

local function publish(prefix: string, snap: any?)
	local f = liveFolder
	if not snap then
		f:SetAttribute(prefix .. "Active", false)
		return
	end
	f:SetAttribute(prefix .. "Active", true)
	f:SetAttribute(prefix .. "MatchId", snap.Id)
	f:SetAttribute(prefix .. "Phase", snap.Phase)
	f:SetAttribute(prefix .. "EndsAt", snap.EndsAt or 0)
	for i, side in { "A", "B" } do
		local fighter = snap.Fighters[i]
		f:SetAttribute(prefix .. "Name" .. side, fighter.Name)
		f:SetAttribute(prefix .. "Creature" .. side, fighter.CreatureName)
		f:SetAttribute(prefix .. "Hp" .. side, math.floor(fighter.Hp + 0.5))
		f:SetAttribute(prefix .. "MaxHp" .. side, math.floor(fighter.MaxHp + 0.5))
		f:SetAttribute(prefix .. "Tier" .. side, fighter.Tier)
		f:SetAttribute(prefix .. "Streak" .. side, fighter.Streak)
		f:SetAttribute(prefix .. "Lab" .. side, fighter.LabLevel)
		f:SetAttribute(prefix .. "Ability" .. side, fighter.LastAbility or "")
		f:SetAttribute(prefix .. "AbilityAt" .. side, fighter.LastAbilityAt or 0)
	end
end

-- A big hit (a chunk of max HP in one tick) makes the crowd react: bump a counter the clients watch.
local function detectPulses(list: { any })
	local seen: { [number]: boolean } = {}
	for _, snap in list do
		seen[snap.Id] = true
		if snap.InStadium and snap.Phase == "Fight" then
			local prev = lastHp[snap.Id]
			if prev then
				for i, f in snap.Fighters do
					local drop = (prev[i] or f.Hp) - f.Hp
					if drop >= f.MaxHp * A.Crowd.BigHitFraction then
						pulseCount += 1
						liveFolder:SetAttribute("Stadium_Pulse", pulseCount)
						liveFolder:SetAttribute("Stadium_PulseSide", i)
					end
				end
			end
			lastHp[snap.Id] = { snap.Fighters[1].Hp, snap.Fighters[2].Hp }
		end
	end
	for id in lastHp do
		if not seen[id] then
			lastHp[id] = nil
		end
	end
end

local function publishAll()
	local list = BattleService:GetSpectateData()
	detectPulses(list)
	local stadium, featured = nil, nil
	for _, snap in list do
		if snap.InStadium then
			stadium = snap
		end
		if not featured or maxTier(snap) > maxTier(featured) then
			featured = snap
		end
	end
	publish("Stadium_", stadium)
	publish("Featured_", featured)
	liveFolder:SetAttribute("LiveCount", #list)
end

------------------------------------------------------------------------
-- Spectating
------------------------------------------------------------------------

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function freeSeat(near: Vector3): Seat?
	local best: Seat? = nil
	local bestD = math.huge
	for _, inst in CollectionService:GetTagged("SpectatorSeat") do
		if inst:IsA("Seat") and inst.Occupant == nil and inst:GetAttribute("Reserved") ~= true then
			local d = (inst.Position - near).Magnitude
			if d < bestD then
				best, bestD = inst, d
			end
		end
	end
	return best
end

local function countRemote(): number
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("SpectateMode") == "Remote" then
			n += 1
		end
	end
	return n
end

local function leave(player: Player, returnToHall: boolean)
	local mode = player:GetAttribute("SpectateMode")
	if mode == nil then
		return
	end
	player:SetAttribute("Spectating", nil)
	player:SetAttribute("SpectateMode", nil)
	if mode == "Stands" then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Sit = false
		end
		if returnToHall and character and A.Spectate.LeaveReturnSeat then
			local spot = workspace:FindFirstChild("Hall") and workspace.Hall:FindFirstChild("ArenaGate") and workspace.Hall.ArenaGate:FindFirstChild("ArenaReturn")
			if spot and spot:IsA("BasePart") then
				character:PivotTo(spot.CFrame + Vector3.new(0, 4, 0))
			end
		end
	end
end

local function listFor(player: Player): { any }
	local out = {}
	for _, snap in BattleService:GetSpectateData() do
		local fighters = {}
		for i, f in snap.Fighters do
			fighters[i] = { Name = f.Name, CreatureName = f.CreatureName, Hp = f.Hp, MaxHp = f.MaxHp, Tier = f.Tier, Streak = f.Streak, LabLevel = f.LabLevel, Model = f.Model }
		end
		table.insert(out, { Id = snap.Id, Slot = snap.Slot, Phase = snap.Phase, InStadium = snap.InStadium, Origin = snap.Origin, EndsAt = snap.EndsAt, Fighters = fighters })
	end
	return out
end

local function canSpectate(player: Player): (boolean, string?)
	if BattleService:IsBusy(player) then
		return false, "You're in the battle queue or a match."
	end
	if player:GetAttribute("InWild") == true then
		return false, "Head back to the hall first."
	end
	if player:GetAttribute("Traveling") == true or player:GetAttribute("ControllingCreature") == true then
		return false, "Finish what you're doing first."
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "You can't spectate right now."
	end
	return true, nil
end

local function join(player: Player, matchId: any, mode: any): (boolean, string)
	if type(matchId) ~= "number" or (mode ~= "Stands" and mode ~= "Remote") then
		return false, "Bad request."
	end
	local ok, why = canSpectate(player)
	if not ok then
		return false, why or "Not now."
	end
	local target: any = nil
	for _, snap in BattleService:GetSpectateData() do
		if snap.Id == matchId then
			target = snap
		end
	end
	if not target then
		return false, "That fight just ended."
	end
	local fighterNames = {}
	for _, f in target.Fighters do
		if f.UserId == player.UserId then
			return false, "You can't spectate your own fight."
		end
		table.insert(fighterNames, f.Name)
	end
	leave(player, false) -- switching from one view to another
	if mode == "Stands" then
		if not target.InStadium then
			return false, "That fight is in an overflow arena with no stands. Watch it on screen instead."
		end
		local root = rootOf(player)
		local seat = freeSeat(if root then root.Position else Vector3.zero)
		if not seat then
			return false, "The stands are full. Try watching on screen."
		end
		local character = player.Character :: Model
		local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		seat:SetAttribute("Reserved", true)
		character:PivotTo(seat.CFrame + Vector3.new(0, 3, 0))
		seat:Sit(humanoid)
		task.delay(1.5, function()
			if seat.Parent then
				seat:SetAttribute("Reserved", nil)
			end
		end)
	else
		if countRemote() >= A.Spectate.MaxRemote then
			return false, "Too many people are watching by camera. Try the stands."
		end
		pcall(function()
			player:RequestStreamAroundAsync(target.Origin, 4) -- far arenas aren't streamed in by default
		end)
	end
	player:SetAttribute("Spectating", matchId)
	player:SetAttribute("SpectateMode", mode)
	player:SetAttribute("SpectateAt", os.clock())
	return true, string.format("Watching %s", table.concat(fighterNames, " vs "))
end

local function emote(player: Player, id: any): (boolean, string)
	local def = if type(id) == "string" then (A.Spectate.Emotes :: any)[id] else nil
	if not def and type(id) == "string" then
		-- an unlockable stand emote from the Prediction Shop: you must own it (checked here, on the server)
		for _, e in Balance.Predictions.Shop.StandEmotes do
			if e.Id == id then
				if not PredictionService:OwnsEmote(player, id) then
					return false, "Unlock that reaction in the Prediction Shop first."
				end
				def = e
			end
		end
	end
	if not def then
		return false, "Unknown reaction."
	end
	if player:GetAttribute("SpectateMode") == nil then
		return false, "Reactions are for spectators."
	end
	local t = os.clock()
	if t - (lastEmoteAt[player] or -math.huge) < A.Spectate.EmoteCooldown then
		return false, "Easy there!"
	end
	lastEmoteAt[player] = t
	-- where the bubble pops up: above you if you're in the stands, otherwise above a random seat
	local pos: Vector3? = nil
	if player:GetAttribute("SpectateMode") == "Stands" then
		local root = rootOf(player)
		pos = if root then root.Position + Vector3.new(0, 5, 0) else nil
	end
	if not pos then
		local seats = CollectionService:GetTagged("SpectatorSeat")
		if #seats > 0 then
			pos = (seats[math.random(1, #seats)] :: BasePart).Position + Vector3.new(0, 5, 0)
		end
	end
	if pos then
		RemoteService:FireAllClients(RemoteNames.Events.SpectatorEmote, player.DisplayName, id, pos)
	end
	return true, ""
end

function SpectateService:Init()
	local old = workspace:FindFirstChild("ArenaLive")
	if old then
		old:Destroy()
	end
	liveFolder = Instance.new("Folder")
	liveFolder.Name = "ArenaLive"
	liveFolder:SetAttribute("Stadium_Active", false)
	liveFolder:SetAttribute("Featured_Active", false)
	liveFolder.Parent = workspace

	RemoteService:OnInvoke(RemoteNames.Functions.SpectateList, function(player: Player)
		return true, listFor(player)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.SpectateJoin, function(player: Player, matchId: any, mode: any)
		return join(player, matchId, mode)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.SpectateLeave, function(player: Player)
		leave(player, true)
		return true
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.SpectateEmote, function(player: Player, id: any)
		return emote(player, id)
	end)
end

function SpectateService:Start()
	-- the stadium winner: names, where the winning creature stands, and a counter the clients watch for the celebration
	BattleService.MatchStarted:Connect(function(snap: any)
		if snap.InStadium then
			liveFolder:SetAttribute("Stadium_WinnerName", "")
			liveFolder:SetAttribute("Stadium_WinnerIndex", 0)
		end
	end)
	BattleService.MatchEnded:Connect(function(snap: any, winnerIndex: number, _reason: string)
		if not snap.InStadium then
			return
		end
		local winner = snap.Fighters[winnerIndex]
		local model = winner and winner.Model
		local root = if model then model:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		celebrateCount += 1
		liveFolder:SetAttribute("Stadium_WinnerName", if winner then winner.Name else "")
		liveFolder:SetAttribute("Stadium_WinnerIndex", winnerIndex)
		liveFolder:SetAttribute("Stadium_WinnerPos", if root then root.Position else snap.Origin)
		liveFolder:SetAttribute("Stadium_Celebrate", celebrateCount)
	end)
	BattleService.PlayerQueued:Connect(function(player: Player)
		leave(player, false)
		player:SetAttribute("Spectating", nil)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastEmoteAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1 / A.Display.UpdateHz)
			local ok, err = pcall(publishAll)
			if not ok then
				warn("[SpectateService] " .. tostring(err))
			end
		end
	end)
	-- housekeeping: a spectator who gets pulled into a match, dies, or stands up from the stands stops spectating
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local mode = player:GetAttribute("SpectateMode")
				if mode then
					local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if BattleService:IsBusy(player) or not humanoid or humanoid.Health <= 0 then
						leave(player, false)
					elseif mode == "Stands" and not humanoid.SeatPart and os.clock() - ((player:GetAttribute("SpectateAt") :: number?) or 0) > 4 then
						leave(player, false) -- they hopped out of the seat
					end
				end
			end
		end
	end)
end

return SpectateService
