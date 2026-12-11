--!strict
-- Trading in the Trading Hall. Request (ProximityPrompt on a player) -> accept -> two-sided window.
--  * Any offer change resets BOTH Ready checks (and cancels a running countdown).
--  * Both Ready -> CONFIRM SUMMARY (exactly what each side gets) -> both Confirm -> 3s countdown
--    (either side can cancel / change at any point; any change goes back to the start).
--  * Stage D: standing on opposite sides of a trade booth opens a trade straight away;
--    stepping out of your booth side cancels it.
--  * Right before the swap the server re-checks EVERYTHING; the swap is all-or-nothing
--    (no yields in between), then both players are saved immediately and the trade is logged.
--  * Cancels if either player leaves, walks out of the zone, or joins a battle queue.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local LabUpgrades = require(Shared.Config.LabUpgrades)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local BattleService = require(script.Parent.BattleService)
local MarketService = require(script.Parent.MarketService)
local CollectionService = game:GetService("CollectionService")

local TradeService = {}

type Offer = { Genes: { [string]: number }, Creatures: { string } }
type Trade = {
	Id: string,
	A: Player,
	B: Player,
	Offers: { [Player]: Offer },
	Ready: { [Player]: boolean },
	State: string, -- "Open" | "Confirm" | "Countdown" | "Closed"
	Confirmed: { [Player]: boolean },
	Token: number,
	CountdownEndsAt: number?,
	Booth: Model?,
}

local T = Balance.Trade
local trades: { [Player]: Trade } = {}
local requests: { [Player]: { [Player]: number } } = {} -- requests[target][from] = expires (os.clock)
local lastRequest: { [Player]: number } = {}
local zone: BasePart
local boothBusy: { [Model]: Trade } = {}
local boothRearm: { [Model]: { [Player]: boolean } } = {} -- the pair that just traded must step out first
local onBoothClosed: (Trade) -> () = function() end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function inZone(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local rel = zone.CFrame:PointToObjectSpace(root.Position)
	return math.abs(rel.X) <= zone.Size.X / 2 and math.abs(rel.Z) <= zone.Size.Z / 2 and math.abs(rel.Y) <= zone.Size.Y / 2 + 5
end

-- validateOffer speaks about "the player"; turn that into "you" wording for the player's own toast.
local function youText(why: string?): string
	local w = tostring(why):gsub("doesn't", "don't"):gsub("can't trade their", "can't trade your"):gsub("no longer owns", "no longer own")
	return "You " .. w .. "."
end

local function other(t: Trade, p: Player): Player
	return if t.A == p then t.B else t.A
end

local function emptyOffer(): Offer
	return { Genes = {}, Creatures = {} }
end

-- Turn whatever the client sent into a clean Offer (or nil if it's malformed).
local function sanitize(raw: any): Offer?
	if type(raw) ~= "table" then
		return nil
	end
	local offer = emptyOffer()
	if raw.Genes ~= nil then
		if type(raw.Genes) ~= "table" then
			return nil
		end
		for id, count in raw.Genes do
			if type(id) ~= "string" or not Genes[id] or type(count) ~= "number" or count ~= math.floor(count) or count < 0 or count > T.MaxGeneCopies then
				return nil
			end
			if count > 0 then
				offer.Genes[id] = count
			end
		end
	end
	if raw.Creatures ~= nil then
		if type(raw.Creatures) ~= "table" or #raw.Creatures > T.MaxCreatures then
			return nil
		end
		local seen: { [string]: boolean } = {}
		for i, id in raw.Creatures do
			if type(i) ~= "number" or type(id) ~= "string" or seen[id] then
				return nil
			end
			seen[id] = true
			table.insert(offer.Creatures, id)
		end
	end
	return offer
end

-- Does this player still own everything in their offer (and is none of it their active creature)?
local function validateOffer(player: Player, offer: Offer): (boolean, string?)
	local profile = DataService:Get(player)
	if not profile then
		return false, "data isn't loaded"
	end
	for id, count in offer.Genes do
		if (profile.Genes[id] or 0) < count then
			return false, "doesn't have enough " .. Genes[id].Name
		end
	end
	for _, id in offer.Creatures do
		if not DataService:FindCreature(player, id) then
			return false, "no longer owns that specimen"
		end
		if profile.ActiveCreatureId == id then
			return false, "can't trade their active specimen"
		end
	end
	return true, nil
end

local function creatureSummary(r: Types.CreatureRecord): { [string]: any }
	return { Id = r.Id, Name = r.Name, Genes = table.clone(r.Genes), MutationId = r.MutationId, Wins = r.Wins, Losses = r.Losses }
end

local function stateFor(t: Trade, p: Player): { [string]: any }
	local o = other(t, p)
	local function pack(offer: Offer, owner: Player): { [string]: any }
		local creatures = {}
		for _, id in offer.Creatures do
			local r = DataService:FindCreature(owner, id)
			if r then
				table.insert(creatures, creatureSummary(r))
			end
		end
		return { Genes = table.clone(offer.Genes), Creatures = creatures }
	end
	return {
		Open = true,
		Id = t.Id,
		PartnerName = o.DisplayName,
		Mine = pack(t.Offers[p], p),
		Theirs = pack(t.Offers[o], o),
		MyReady = t.Ready[p] == true,
		TheirReady = t.Ready[o] == true,
		MyConfirm = t.Confirmed[p] == true,
		TheirConfirm = t.Confirmed[o] == true,
		BoothId = if t.Booth then t.Booth:GetAttribute("BoothId") else nil,
		State = t.State,
		CountdownEndsAt = t.CountdownEndsAt,
	}
end

local function push(t: Trade)
	for _, p in { t.A, t.B } do
		if p.Parent then
			RemoteService:FireClient(RemoteNames.Events.TradeState, p, stateFor(t, p))
		end
	end
end

local function close(t: Trade, reason: string, success: boolean)
	if t.State == "Closed" then
		return
	end
	t.State = "Closed"
	t.Token += 1
	onBoothClosed(t)
	for _, p in { t.A, t.B } do
		if trades[p] == t then
			trades[p] = nil
		end
		if p.Parent then
			RemoteService:FireClient(RemoteNames.Events.TradeState, p, { Open = false, Reason = reason, Success = success })
			RemoteService:Notify(p, reason, if success then "success" else "error")
		end
	end
end

local function cancelReadies(t: Trade)
	t.Ready[t.A] = false
	t.Ready[t.B] = false
	t.Confirmed = {}
	if t.State == "Countdown" or t.State == "Confirm" then
		t.State = "Open"
		t.Token += 1
		t.CountdownEndsAt = nil
	end
end

local function offerText(offer: Offer, owner: Player): string
	local parts = {}
	for id, n in offer.Genes do
		table.insert(parts, string.format("%dx %s", n, Genes[id].Name))
	end
	for _, id in offer.Creatures do
		local r = DataService:FindCreature(owner, id)
		table.insert(parts, if r then r.Name else id)
	end
	return if #parts > 0 then table.concat(parts, ", ") else "nothing"
end

local function logTrade(t: Trade, record: { [string]: any })
	task.spawn(function()
		local ok = DataService:WithRetries("Trade log", T.LogStoreName, function(store)
			return store:UpdateAsync("Trade_" .. t.Id, function()
				return record
			end)
		end)
		if not ok then
			warn("[TradeService] Could not write trade log for " .. t.Id)
		end
	end)
end

------------------------------------------------------------------------
-- The swap
------------------------------------------------------------------------

local function execute(t: Trade)
	if t.State ~= "Countdown" then
		return
	end
	local a, b = t.A, t.B
	-- 1. Re-check everything right before the swap.
	for _, p in { a, b } do
		if not p.Parent then
			close(t, "Trade cancelled: a player left.", false)
			return
		end
		local ok, why = validateOffer(p, t.Offers[p])
		if not ok then
			close(t, string.format("Trade failed: %s %s.", p.DisplayName, tostring(why)), false)
			return
		end
		if BattleService:IsBusy(p) then
			close(t, "Trade failed: " .. p.DisplayName .. " is in a battle queue.", false)
			return
		end
		if not inZone(p) then
			close(t, "Trade failed: " .. p.DisplayName .. " left the Trading Hall.", false)
			return
		end
		local o = other(t, p)
		local profile = DataService:Get(p) :: Types.PlayerData
		local capacity = LabUpgrades.Get(profile.LabLevel).Storage
		if #profile.Creatures - #t.Offers[p].Creatures + #t.Offers[o].Creatures > capacity then
			close(t, "Trade failed: " .. p.DisplayName .. "'s storage is full.", false)
			return
		end
	end
	local profA = DataService:Get(a) :: Types.PlayerData
	local profB = DataService:Get(b) :: Types.PlayerData
	local textA, textB = offerText(t.Offers[a], a), offerText(t.Offers[b], b)

	-- 2. All-or-nothing swap (no yields from here to the end of the swap).
	local function move(fromP: Player, fromProf: Types.PlayerData, toProf: Types.PlayerData, offer: Offer)
		for id, n in offer.Genes do
			fromProf.Genes[id] -= n
			toProf.Genes[id] = (toProf.Genes[id] or 0) + n
		end
		for _, id in offer.Creatures do
			for i, r in fromProf.Creatures do
				if r.Id == id then
					table.remove(fromProf.Creatures, i)
					local copy = creatureSummary(r) :: any
					table.insert(toProf.Creatures, copy)
					break
				end
			end
		end
	end
	move(a, profA, profB, t.Offers[a])
	move(b, profB, profA, t.Offers[b])
	MarketService:RecordTrade(t.Offers[a].Genes, #t.Offers[a].Creatures, t.Offers[b].Genes, #t.Offers[b].Creatures)

	-- 3. Close, sync, save both immediately, log.
	close(t, "Trade complete!", true)
	for _, p in { a, b } do
		DataService:Sync(p)
		task.spawn(function()
			DataService:Save(p, false)
		end)
	end
	print(string.format("[TradeService] Trade %s: %s gave [%s]  <->  %s gave [%s]", t.Id, a.Name, textA, b.Name, textB))
	logTrade(t, {
		Id = t.Id,
		Time = os.time(),
		A = { UserId = a.UserId, Name = a.Name, Gave = textA },
		B = { UserId = b.UserId, Name = b.Name, Gave = textB },
	})
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function TradeService:Request(from: Player, target: Player)
	if from == target or not target.Parent then
		return
	end
	local now = os.clock()
	if now - (lastRequest[from] or -math.huge) < T.RequestCooldown then
		RemoteService:Notify(from, "Wait a moment before sending another trade request.", "error")
		return
	end
	if trades[from] or trades[target] then
		RemoteService:Notify(from, "One of you is already trading.", "error")
		return
	end
	if not inZone(from) or not inZone(target) then
		RemoteService:Notify(from, "You both need to be inside the Trading Hall.", "error")
		return
	end
	if BattleService:IsBusy(from) or BattleService:IsBusy(target) then
		RemoteService:Notify(from, "Can't trade while queued for a battle.", "error")
		return
	end
	lastRequest[from] = now
	requests[target] = requests[target] or {}
	requests[target][from] = now + T.RequestTimeout
	RemoteService:FireClient(RemoteNames.Events.TradeRequest, target, from.UserId, from.DisplayName, workspace:GetServerTimeNow() + T.RequestTimeout)
	RemoteService:Notify(from, "Trade request sent to " .. target.DisplayName .. ".", "info")
end

local function respond(target: Player, fromUserId: any, accept: any): (boolean, string)
	local from = if type(fromUserId) == "number" then Players:GetPlayerByUserId(fromUserId) else nil
	local pending = requests[target]
	if not from or not pending or not pending[from] or os.clock() > pending[from] then
		return false, "That trade request expired."
	end
	pending[from] = nil
	if accept ~= true then
		RemoteService:Notify(from, target.DisplayName .. " declined your trade.", "info")
		return true, "Declined."
	end
	if trades[from] or trades[target] then
		return false, "One of you is already trading."
	end
	if not inZone(from) or not inZone(target) then
		return false, "You both need to be inside the Trading Hall."
	end
	if BattleService:IsBusy(from) or BattleService:IsBusy(target) then
		return false, "Can't trade while queued for a battle."
	end
	local t: Trade = {
		Id = HttpService:GenerateGUID(false),
		A = from,
		B = target,
		Offers = { [from] = emptyOffer(), [target] = emptyOffer() },
		Ready = { [from] = false, [target] = false },
		Confirmed = {},
		State = "Open",
		Token = 0,
		CountdownEndsAt = nil,
	}
	trades[from] = t
	trades[target] = t
	push(t)
	return true, "Trade opened."
end

-- Opens a trade between the two players standing at a booth (no request needed).
local function openBoothTrade(booth: Model, a: Player, b: Player): Trade?
	if trades[a] or trades[b] or BattleService:IsBusy(a) or BattleService:IsBusy(b) then
		return nil
	end
	if not DataService:Get(a) or not DataService:Get(b) then
		return nil
	end
	local t: Trade = {
		Id = HttpService:GenerateGUID(false),
		A = a,
		B = b,
		Offers = { [a] = emptyOffer(), [b] = emptyOffer() },
		Ready = { [a] = false, [b] = false },
		Confirmed = {},
		State = "Open",
		Token = 0,
		CountdownEndsAt = nil,
		Booth = booth,
	}
	trades[a] = t
	trades[b] = t
	boothBusy[booth] = t
	push(t)
	for _, p in { a, b } do
		RemoteService:Notify(p, string.format("Booth %d: trading with %s.", booth:GetAttribute("BoothId") :: number, other(t, p).DisplayName), "info")
	end
	return t
end

local function setOffer(player: Player, raw: any): (boolean, string?)
	local t = trades[player]
	if not t or t.State == "Closed" then
		return false, "You're not in a trade."
	end
	local offer = sanitize(raw)
	if not offer then
		return false, "Invalid offer."
	end
	local ok, why = validateOffer(player, offer)
	if not ok then
		return false, youText(why)
	end
	t.Offers[player] = offer
	cancelReadies(t) -- ANY change resets both Ready checks
	push(t)
	return true, nil
end

local function setReady(player: Player, ready: any): (boolean, string?)
	local t = trades[player]
	if not t or t.State == "Closed" then
		return false, "You're not in a trade."
	end
	if ready == true then
		local ok, why = validateOffer(player, t.Offers[player])
		if not ok then
			return false, youText(why)
		end
		t.Ready[player] = true
		if t.State == "Open" and t.Ready[t.A] and t.Ready[t.B] then
			-- both ready -> the final summary screen; nothing swaps until both confirm it
			t.State = "Confirm"
			t.Token += 1
			t.Confirmed = {}
		end
	else
		t.Ready[player] = false
		if t.State == "Countdown" or t.State == "Confirm" then
			t.State = "Open"
			t.Token += 1
			t.CountdownEndsAt = nil
			t.Confirmed = {}
		end
	end
	push(t)
	return true, nil
end

-- The anti-scam step: both players see exactly what each side gets and must confirm it.
local function setConfirm(player: Player, yes: any): (boolean, string?)
	local t = trades[player]
	if not t or t.State == "Closed" then
		return false, "You're not in a trade."
	end
	if yes ~= true then
		-- "Go back" from the summary: back to editing, both Ready checks reset
		cancelReadies(t)
		push(t)
		return true, nil
	end
	if t.State ~= "Confirm" then
		return false, "Both players need to press Ready first."
	end
	local ok, why = validateOffer(player, t.Offers[player])
	if not ok then
		return false, youText(why)
	end
	t.Confirmed[player] = true
	if t.Confirmed[t.A] and t.Confirmed[t.B] then
		t.State = "Countdown"
		t.Token += 1
		local token = t.Token
		t.CountdownEndsAt = workspace:GetServerTimeNow() + T.CountdownSeconds
		task.delay(T.CountdownSeconds, function()
			if t.State == "Countdown" and t.Token == token then
				execute(t)
			end
		end)
	end
	push(t)
	return true, nil
end

------------------------------------------------------------------------
-- Booths
------------------------------------------------------------------------

-- Which player (if any) is standing on this side pad? Returns nil if 0 or 2+.
local function playerOn(pad: BasePart, tolerance: number): (Player?, number)
	local found: Player? = nil
	local count = 0
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local rel = pad.CFrame:PointToObjectSpace(root.Position)
			if math.abs(rel.X) <= pad.Size.X / 2 + tolerance and math.abs(rel.Z) <= pad.Size.Z / 2 + tolerance and math.abs(rel.Y) <= pad.Size.Y / 2 + tolerance then
				found = p
				count += 1
			end
		end
	end
	return if count == 1 then found else nil, count
end

local function boothLook(booth: Model, t: Trade?)
	local active = t ~= nil
	booth:SetAttribute("Active", active)
	local holo = booth:FindFirstChild("HoloDisplay") :: BasePart?
	if holo then
		holo.Color = if active then Color3.fromRGB(255, 200, 80) else Color3.fromRGB(60, 220, 255)
		holo.Size = if active then Vector3.new(4, 4, 0.1) else Vector3.new(3, 3, 0.1)
	end
	local glow = booth:FindFirstChild("CounterGlow") :: BasePart?
	if glow then
		glow.Color = if active then Color3.fromRGB(255, 200, 80) else Color3.fromRGB(60, 220, 255)
	end
	local sign = booth:FindFirstChild("BoothSign")
	if sign then
		for _, g in sign:GetChildren() do
			local title = g:FindFirstChild("Title") :: TextLabel?
			if title then
				title.Text = string.format("BOOTH %d  ·  %s", booth:GetAttribute("BoothId") :: number, if active then "TRADING" else "OPEN")
			end
		end
	end
end

onBoothClosed = function(t: Trade)
	local booth = t.Booth
	if booth and boothBusy[booth] == t then
		boothBusy[booth] = nil
		boothRearm[booth] = { [t.A] = true, [t.B] = true }
		boothLook(booth, nil)
	end
end

local function checkBooths()
	for _, booth in CollectionService:GetTagged("TradeBooth") do
		if not booth:IsA("Model") or not booth:IsDescendantOf(workspace) then
			continue
		end
		local padA = booth:FindFirstChild("SideA") :: BasePart?
		local padB = booth:FindFirstChild("SideB") :: BasePart?
		if not padA or not padB then
			continue
		end
		local t = boothBusy[booth]
		if t then
			-- running trade: both must stay at their own side
			if t.State ~= "Closed" then
				local function stillThere(p: Player): boolean
					local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not root then
						return false
					end
					for _, pad in { padA, padB } do
						local rel = pad.CFrame:PointToObjectSpace(root.Position)
						local tol = T.BoothLeaveTolerance
						if math.abs(rel.X) <= pad.Size.X / 2 + tol and math.abs(rel.Z) <= pad.Size.Z / 2 + tol and math.abs(rel.Y) <= pad.Size.Y / 2 + tol then
							return true
						end
					end
					return false
				end
				for _, p in { t.A, t.B } do
					if t.State ~= "Closed" and not stillThere(p) then
						close(t, "Trade cancelled: " .. p.DisplayName .. " stepped away from the booth.", false)
					end
				end
			end
			continue
		end
		local a, countA = playerOn(padA, 0)
		local b, countB = playerOn(padB, 0)
		-- the pair that just finished has to step off before this booth opens for them again
		local rearm = boothRearm[booth]
		if rearm then
			for p in rearm do
				if p ~= a and p ~= b then
					rearm[p] = nil
				end
			end
			if next(rearm) == nil then
				boothRearm[booth] = nil
			end
		end
		if a and b and a ~= b and countA == 1 and countB == 1 then
			local blocked = rearm and rearm[a] and rearm[b]
			if not blocked then
				local opened = openBoothTrade(booth, a, b)
				if opened then
					boothLook(booth, opened)
				end
			end
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

local function addPrompt(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TradePrompt"
	prompt.ActionText = "Request Trade"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = Balance.Prompts.HoldDuration
	prompt.MaxActivationDistance = T.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.T
	prompt:SetAttribute("OwnerUserId", player.UserId)
	prompt.Triggered:Connect(function(from: Player)
		TradeService:Request(from, player)
	end)
	prompt.Parent = root
end

function TradeService:Init()
	zone = workspace:WaitForChild("Hall"):WaitForChild("TradingHall"):FindFirstChild("TradingZone", true) :: BasePart
	RemoteService:OnInvoke(RemoteNames.Functions.TradeRespond, function(player: Player, fromUserId: any, accept: any)
		return respond(player, fromUserId, accept)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.TradeSetOffer, function(player: Player, raw: any)
		return setOffer(player, raw)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.TradeSetReady, function(player: Player, ready: any)
		return setReady(player, ready)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.TradeConfirm, function(player: Player, yes: any)
		return setConfirm(player, yes)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.TradeCancel, function(player: Player)
		local t = trades[player]
		if t then
			close(t, player.DisplayName .. " cancelled the trade.", false)
		end
		return true
	end)
end

function TradeService:Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			addPrompt(player, character)
		end)
		if player.Character then
			task.spawn(addPrompt, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local t = trades[player]
		if t then
			close(t, "Trade cancelled: " .. player.DisplayName .. " left the game.", false)
		end
		requests[player] = nil
		for _, pending in requests do
			pending[player] = nil
		end
		lastRequest[player] = nil
	end)
	BattleService.PlayerQueued:Connect(function(player: Player)
		local t = trades[player]
		if t then
			close(t, "Trade cancelled: " .. player.DisplayName .. " joined a battle queue.", false)
		end
	end)
	for _, booth in CollectionService:GetTagged("TradeBooth") do
		if booth:IsA("Model") then
			boothLook(booth, nil)
		end
	end
	-- VIP lift (cosmetic flex): the server checks Lab Level, then moves you up or down.
	local vip = workspace.Hall.TradingHall:FindFirstChild("VipBalcony")
	if vip then
		local floorPad = vip:FindFirstChild("LiftFloor") :: BasePart?
		local topPad = vip:FindFirstChild("LiftTop") :: BasePart?
		if floorPad and topPad then
			local up = floorPad:FindFirstChild("VipPrompt") :: ProximityPrompt?
			local down = topPad:FindFirstChild("VipPrompt") :: ProximityPrompt?
			if up then
				up.Triggered:Connect(function(player: Player)
					local profile = DataService:Get(player)
					local character = player.Character
					if not profile or not character then
						return
					end
					if profile.LabLevel < T.VipLabLevel then
						RemoteService:Notify(player, string.format("The VIP Lounge opens at Lab Level %d (you're level %d).", T.VipLabLevel, profile.LabLevel), "error")
						return
					end
					if trades[player] then
						return
					end
					character:PivotTo(CFrame.new(topPad.Position + Vector3.new(0, 3.5, 6)))
					RemoteService:Notify(player, "Welcome to the VIP Lounge.", "success")
				end)
			end
			if down then
				down.Triggered:Connect(function(player: Player)
					local character = player.Character
					if character then
						character:PivotTo(CFrame.new(floorPad.Position + Vector3.new(0, 3.5, 6)))
					end
				end)
			end
		end
	end
	task.spawn(function()
		while true do
			task.wait(T.BoothCheckSeconds)
			checkBooths()
		end
	end)
	-- Walking out of the Trading Hall cancels.
	task.spawn(function()
		while true do
			task.wait(T.ZoneCheckSeconds)
			local checked: { [Trade]: boolean } = {}
			for _, t in trades do
				if not checked[t] then
					checked[t] = true
					for _, p in { t.A, t.B } do
						if t.State ~= "Closed" and not inZone(p) then
							close(t, "Trade cancelled: " .. p.DisplayName .. " left the Trading Hall.", false)
						end
					end
				end
			end
		end
	end)
end

-- DEBUG/test hook helpers (used by DebugService in Studio only).
function TradeService:DebugOpen(a: Player, b: Player): (boolean, string)
	lastRequest[a] = nil
	requests[b] = requests[b] or {}
	requests[b][a] = os.clock() + T.RequestTimeout
	return respond(b, a.UserId, true)
end
function TradeService:DebugSetOffer(p: Player, raw: any)
	return setOffer(p, raw)
end
function TradeService:DebugSetReady(p: Player, ready: boolean)
	return setReady(p, ready)
end
function TradeService:DebugConfirm(p: Player, yes: boolean)
	return setConfirm(p, yes)
end
function TradeService:DebugState(p: Player): string
	local t = trades[p]
	return if t then t.State .. (if t.Booth then " booth " .. tostring(t.Booth:GetAttribute("BoothId")) else "") else "none"
end

return TradeService
