--!strict
-- Trading: "Request Trade" prompts on other players (only inside the Trading Hall),
-- the incoming-request popup, and the two-sided trade window. Every change is a request;
-- the server re-validates everything and does the swap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Genes = require(Config:WaitForChild("Genes"))
local Mutations = require(Config:WaitForChild("Mutations"))
local Balance = require(Config:WaitForChild("Balance"))
local CollectionService = game:GetService("CollectionService")
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local TradeController = {}
local localPlayer = Players.LocalPlayer

local remotes: Folder
local state: any = nil
local gui: ScreenGui
local titleLabel: TextLabel
local mineList: ScrollingFrame
local theirsList: ScrollingFrame
local statusLabel: TextLabel
local countdownLabel: TextLabel
local readyButton: TextButton
local requestGui: ScreenGui
local confirmFrame: Frame
local getList: ScrollingFrame
local giveList: ScrollingFrame
local confirmStatus: TextLabel
local confirmButton: TextButton
local requestText: TextLabel
local requestFrom: number? = nil
local requestExpires = 0
local busy = false

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function geneList(): { any }
	local list = {}
	for _, g in Genes do
		table.insert(list, g)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

local function creatureLabel(c: any): string
	local names = {}
	for _, id in c.Genes or {} do
		table.insert(names, if Genes[id] then Genes[id].Name else tostring(id))
	end
	local m = c.MutationId and Mutations[c.MutationId]
	local mut = if m then string.format("  <font color='#%s'>★ %s</font>", m.Color:ToHex(), m.Name) else ""
	return string.format("%s%s  <font color='#aaaaaa'>(%s)</font>", tostring(c.Name), mut, table.concat(names, " + "))
end

local function currentOffer(): { Genes: { [string]: number }, Creatures: { string } }
	local genes: { [string]: number } = {}
	local creatures: { string } = {}
	if state and state.Mine then
		for id, n in state.Mine.Genes or {} do
			genes[id] = n
		end
		for _, c in state.Mine.Creatures or {} do
			table.insert(creatures, c.Id)
		end
	end
	return { Genes = genes, Creatures = creatures }
end

local function send(remoteName: string, ...: any)
	if busy then
		return
	end
	busy = true
	local remote = remotes:WaitForChild(remoteName) :: RemoteFunction
	local ok, message = remote:InvokeServer(...)
	busy = false
	if ok == false and type(message) == "string" then
		ToastController:Show(message, "error")
	end
end

local function row(parent: Instance, order: number, height: number?): Frame
	local r = UIUtil.new("Frame", {
		BackgroundColor3 = UIUtil.Colors.Card,
		Size = UDim2.new(1, -8, 0, height or 36),
		LayoutOrder = order,
		Parent = parent,
	})
	UIUtil.corner(r, 6)
	return r
end

local function smallButton(parent: Instance, text: string, color: Color3, x: number, w: number): TextButton
	local b = UIUtil.new("TextButton", {
		Text = text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, x, 0.5, 0),
		Size = UDim2.fromOffset(w, 26),
		Parent = parent,
	})
	UIUtil.corner(b, 6)
	return b
end

local function clear(list: ScrollingFrame)
	for _, c in list:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
end

------------------------------------------------------------------------
-- Render
------------------------------------------------------------------------

local function render()
	if not state or not state.Open then
		gui.Enabled = false
		return
	end
	gui.Enabled = true
	titleLabel.Text = "TRADE WITH " .. string.upper(tostring(state.PartnerName))
	local data = DataController:Get()
	local offer = currentOffer()

	-- My side: every gene I own with -/+ and every stored (non-active) specimen
	clear(mineList)
	local order = 0
	for _, gene in geneList() do
		local owned = if data then (data.Genes[gene.Id] or 0) else 0
		local offering = offer.Genes[gene.Id] or 0
		if owned > 0 or offering > 0 then
			order += 1
			local r = row(mineList, order)
			local sw = UIUtil.new("Frame", { BackgroundColor3 = gene.Color, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(20, 20), Parent = r })
			UIUtil.corner(sw, 4)
			UIUtil.label({
				Text = string.format("%s   <font color='#%s'>%d</font> / %d", gene.Name, if offering > 0 then "5fdc73" else "aaaaaa", offering, owned),
				RichText = true,
				Font = Enum.Font.BuilderSansBold,
				TextSize = 15,
				Position = UDim2.fromOffset(36, 0),
				Size = UDim2.new(1, -120, 1, 0),
				Parent = r,
			})
			local plus = smallButton(r, "+", UIUtil.Colors.Good, -6, 32)
			local minus = smallButton(r, "-", UIUtil.Colors.Bad, -44, 32)
			plus.Activated:Connect(function()
				local o = currentOffer()
				o.Genes[gene.Id] = math.min(owned, (o.Genes[gene.Id] or 0) + 1)
				task.spawn(send, RemoteNames.Functions.TradeSetOffer, o)
			end)
			minus.Activated:Connect(function()
				local o = currentOffer()
				o.Genes[gene.Id] = math.max(0, (o.Genes[gene.Id] or 0) - 1)
				task.spawn(send, RemoteNames.Functions.TradeSetOffer, o)
			end)
		end
	end
	if data then
		for _, c in data.Creatures do
			order += 1
			local r = row(mineList, order, 40)
			local isActive = c.Id == data.ActiveCreatureId
			local offered = table.find(offer.Creatures, c.Id) ~= nil
			UIUtil.label({
				Text = creatureLabel(c),
				RichText = true,
				TextSize = 14,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(10, 0),
				Size = UDim2.new(1, -110, 1, 0),
				Parent = r,
			})
			if isActive then
				local b = smallButton(r, "ACTIVE", UIUtil.Colors.Disabled, -6, 90)
				b.AutoButtonColor = false
			else
				local b = smallButton(r, if offered then "Remove" else "Add", if offered then UIUtil.Colors.Bad else UIUtil.Colors.Accent, -6, 90)
				b.Activated:Connect(function()
					local o = currentOffer()
					local i = table.find(o.Creatures, c.Id)
					if i then
						table.remove(o.Creatures, i)
					else
						table.insert(o.Creatures, c.Id)
					end
					task.spawn(send, RemoteNames.Functions.TradeSetOffer, o)
				end)
			end
		end
	end

	-- Their side (read-only)
	clear(theirsList)
	local tOrder = 0
	for id, n in state.Theirs.Genes or {} do
		local gene = Genes[id]
		if gene then
			tOrder += 1
			local r = row(theirsList, gene.Order)
			local sw = UIUtil.new("Frame", { BackgroundColor3 = gene.Color, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(20, 20), Parent = r })
			UIUtil.corner(sw, 4)
			UIUtil.label({ Text = string.format("%dx  %s", n, gene.Name), Font = Enum.Font.BuilderSansBold, TextSize = 15, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -40, 1, 0), Parent = r })
		end
	end
	for _, c in state.Theirs.Creatures or {} do
		tOrder += 1
		local r = row(theirsList, 100 + tOrder, 40)
		UIUtil.label({ Text = creatureLabel(c), RichText = true, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -16, 1, 0), Parent = r })
	end
	if tOrder == 0 then
		UIUtil.label({ Text = "Nothing yet...", TextColor3 = UIUtil.Colors.Subtle, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = theirsList })
	end

	-- Ready / status
	statusLabel.Text = string.format("You: %s     %s: %s",
		if state.MyReady then "<font color='#5fdc73'>READY</font>" else "not ready",
		tostring(state.PartnerName),
		if state.TheirReady then "<font color='#5fdc73'>READY</font>" else "not ready")
	readyButton.Text = if state.MyReady then "UNREADY" else "READY"
	readyButton.BackgroundColor3 = if state.MyReady then UIUtil.Colors.Disabled else UIUtil.Colors.Good

	-- Final confirmation summary (anti-scam): exactly what each side gets, rarity-colored.
	local showSummary = state.State == "Confirm" or state.State == "Countdown"
	confirmFrame.Visible = showSummary
	if showSummary then
		local function fill(list: ScrollingFrame, side: any)
			clear(list)
			local n = 0
			local ids = {}
			for id in side.Genes or {} do
				if Genes[id] then
					table.insert(ids, id)
				end
			end
			table.sort(ids, function(a, b)
				return Genes[a].Order < Genes[b].Order
			end)
			for _, id in ids do
				local gene = Genes[id]
				local rc = Balance.Rarities[gene.Rarity] or Color3.new(1, 1, 1)
				n += 1
				local r = row(list, n, 34)
				UIUtil.new("UIStroke", { Color = rc, Thickness = 1.5, Parent = r })
				UIUtil.label({
					Text = string.format("<b>%dx</b>  %s   <font color='#%s'>[%s]</font>", side.Genes[id], gene.Name, rc:ToHex(), string.upper(gene.Rarity)),
					RichText = true,
					TextSize = 16,
					Position = UDim2.fromOffset(10, 0),
					Size = UDim2.new(1, -16, 1, 0),
					Parent = r,
				})
			end
			for _, c in side.Creatures or {} do
				n += 1
				local r = row(list, n, 40)
				UIUtil.new("UIStroke", { Color = Color3.fromRGB(230, 180, 40), Thickness = 1.5, Parent = r })
				UIUtil.label({ Text = "SPECIMEN: " .. creatureLabel(c), RichText = true, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -16, 1, 0), Parent = r })
			end
			if n == 0 then
				UIUtil.label({ Text = "NOTHING", Font = Enum.Font.BuilderSansBold, TextColor3 = UIUtil.Colors.Bad, TextSize = 18, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1, Parent = list })
			end
		end
		fill(getList, state.Theirs)
		fill(giveList, state.Mine)
		confirmButton.Visible = not state.MyConfirm
		if state.State == "Countdown" then
			confirmStatus.Text = "<font color='#5fdc73'>Both confirmed.</font> Trading in a moment... press GO BACK to stop."
		elseif state.MyConfirm then
			confirmStatus.Text = "You confirmed. Waiting for " .. tostring(state.PartnerName) .. "..."
		else
			confirmStatus.Text = if state.TheirConfirm then tostring(state.PartnerName) .. " has confirmed. Check carefully, then confirm." else "Check every item carefully. Trades are final."
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

local function buildWindow()
	gui = UIUtil.screenGui("TradeGui", 25)
	gui.Enabled = false
	local panel, close = UIUtil.panel(gui, "TRADE", UDim2.fromOffset(860, 540))
	titleLabel = panel:FindFirstChild("Title") :: TextLabel
	close.Activated:Connect(function()
		task.spawn(send, RemoteNames.Functions.TradeCancel)
	end)
	local function column(x: number, title: string): ScrollingFrame
		UIUtil.label({ Text = title, Font = Enum.Font.BuilderSansBold, TextSize = 16, TextColor3 = UIUtil.Colors.Subtle, Position = UDim2.fromOffset(x, 52), Size = UDim2.fromOffset(400, 22), Parent = panel })
		local list = UIUtil.new("ScrollingFrame", {
			BackgroundColor3 = Color3.fromRGB(24, 26, 30),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(x, 78),
			Size = UDim2.fromOffset(400, 340),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 6,
			Parent = panel,
		})
		UIUtil.corner(list, 8)
		UIUtil.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = list })
		UIUtil.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), Parent = list })
		return list
	end
	mineList = column(20, "YOU OFFER   (any change resets both Ready checks)")
	theirsList = column(440, "THEY OFFER")
	statusLabel = UIUtil.label({ Text = "", RichText = true, Font = Enum.Font.BuilderSansBold, TextSize = 17, Position = UDim2.fromOffset(20, 430), Size = UDim2.fromOffset(500, 24), Parent = panel })
	countdownLabel = UIUtil.label({ Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 22, TextColor3 = UIUtil.Colors.Good, Position = UDim2.fromOffset(20, 458), Size = UDim2.fromOffset(500, 28), Parent = panel })
	readyButton = UIUtil.new("TextButton", {
		Name = "ReadyButton",
		Text = "READY",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Good,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -150, 1, -18),
		Size = UDim2.fromOffset(170, 50),
		Parent = panel,
	})
	UIUtil.corner(readyButton, 10)
	readyButton.Activated:Connect(function()
		if state then
			task.spawn(send, RemoteNames.Functions.TradeSetReady, not state.MyReady)
		end
	end)
	local cancel = UIUtil.new("TextButton", {
		Name = "CancelButton",
		Text = "CANCEL",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Bad,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -18),
		Size = UDim2.fromOffset(120, 50),
		Parent = panel,
	})
	UIUtil.corner(cancel, 10)
	cancel.Activated:Connect(function()
		task.spawn(send, RemoteNames.Functions.TradeCancel)
	end)

	-- Confirmation summary overlay (covers the whole trade window)
	confirmFrame = UIUtil.new("Frame", {
		Name = "ConfirmSummary",
		BackgroundColor3 = Color3.fromRGB(16, 18, 24),
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 5,
		Parent = panel,
	}) :: Frame
	UIUtil.corner(confirmFrame, 12)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(230, 180, 40), Thickness = 2, Parent = confirmFrame })
	UIUtil.label({ Text = "CONFIRM TRADE", Font = Enum.Font.BuilderSansBold, TextSize = 28, TextColor3 = Color3.fromRGB(230, 180, 40), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 34), Parent = confirmFrame })
	local function sumColumn(x: number, title: string, color: Color3): ScrollingFrame
		UIUtil.label({ Text = title, Font = Enum.Font.BuilderSansBold, TextSize = 20, TextColor3 = color, Position = UDim2.fromOffset(x, 56), Size = UDim2.fromOffset(400, 26), Parent = confirmFrame })
		local list = UIUtil.new("ScrollingFrame", {
			BackgroundColor3 = Color3.fromRGB(24, 26, 30),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(x, 86),
			Size = UDim2.fromOffset(400, 320),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 6,
			Parent = confirmFrame,
		})
		UIUtil.corner(list, 8)
		UIUtil.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = list })
		UIUtil.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), Parent = list })
		return list
	end
	getList = sumColumn(20, "YOU GET", UIUtil.Colors.Good)
	giveList = sumColumn(440, "YOU GIVE", UIUtil.Colors.Bad)
	confirmStatus = UIUtil.label({ Text = "", RichText = true, Font = Enum.Font.BuilderSansBold, TextSize = 17, Position = UDim2.fromOffset(20, 416), Size = UDim2.new(1, -40, 0, 28), Parent = confirmFrame })
	confirmButton = UIUtil.new("TextButton", {
		Name = "ConfirmButton",
		Text = "CONFIRM TRADE",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Good,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -190, 1, -18),
		Size = UDim2.fromOffset(220, 50),
		Parent = confirmFrame,
	}) :: TextButton
	UIUtil.corner(confirmButton, 10)
	confirmButton.Activated:Connect(function()
		task.spawn(send, RemoteNames.Functions.TradeConfirm, true)
	end)
	local back = UIUtil.new("TextButton", {
		Name = "BackButton",
		Text = "GO BACK",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Bad,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -18),
		Size = UDim2.fromOffset(150, 50),
		Parent = confirmFrame,
	})
	UIUtil.corner(back, 10)
	back.Activated:Connect(function()
		task.spawn(send, RemoteNames.Functions.TradeConfirm, false)
	end)
end

local function buildRequestPopup()
	requestGui = UIUtil.screenGui("TradeRequestGui", 26)
	requestGui.Enabled = false
	local frame = UIUtil.new("Frame", {
		Name = "Popup",
		BackgroundColor3 = UIUtil.Colors.Panel,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -130),
		Size = UDim2.fromOffset(340, 110),
		Parent = requestGui,
	})
	UIUtil.corner(frame, 10)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(230, 180, 40), Thickness = 2, Parent = frame })
	requestText = UIUtil.label({ Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 17, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 44), Parent = frame })
	local function button(name: string, text: string, color: Color3, x: number, accept: boolean)
		local b = UIUtil.new("TextButton", {
			Name = name,
			Text = text,
			Font = Enum.Font.BuilderSansBold,
			TextSize = 18,
			TextColor3 = Color3.new(1, 1, 1),
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(x, 0, 1, -10),
			Size = UDim2.fromOffset(130, 38),
			Parent = frame,
		})
		UIUtil.corner(b, 8)
		b.Activated:Connect(function()
			local from = requestFrom
			requestGui.Enabled = false
			requestFrom = nil
			if from then
				task.spawn(send, RemoteNames.Functions.TradeRespond, from, accept)
			end
		end)
	end
	button("AcceptButton", "Accept", UIUtil.Colors.Good, 0.27, true)
	button("DeclineButton", "Decline", UIUtil.Colors.Bad, 0.73, false)
end

function TradeController:Init()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	buildWindow()
	buildRequestPopup()

	local stateRemote = remotes:WaitForChild(RemoteNames.Events.TradeState) :: RemoteEvent
	stateRemote.OnClientEvent:Connect(function(s: any)
		if type(s) ~= "table" then
			return
		end
		state = if s.Open then s else nil
		render()
	end)
	local requestRemote = remotes:WaitForChild(RemoteNames.Events.TradeRequest) :: RemoteEvent
	requestRemote.OnClientEvent:Connect(function(fromUserId: any, fromName: any, expiresAt: any)
		if type(fromUserId) ~= "number" then
			return
		end
		requestFrom = fromUserId
		requestExpires = tonumber(expiresAt) or (workspace:GetServerTimeNow() + 20)
		requestText.Text = tostring(fromName) .. " wants to trade with you!"
		requestGui.Enabled = true
	end)
	DataController.Changed:Connect(function()
		if state then
			render()
		end
	end)
end

function TradeController:Start()
	local zone = workspace:WaitForChild("Hall"):WaitForChild("TradingHall"):WaitForChild("TradingZoneHolder"):WaitForChild("TradingZone") :: BasePart
	local elapsed = 0
	local tickerX = 0
	local spin = 0
	RunService.Heartbeat:Connect(function(dt)
		-- Gene Exchange decor: scrolling ticker + spinning showcase replicas (only while nearby)
		local me = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if me and (me.Position - zone.Position).Magnitude < 260 then
			tickerX -= dt * 0.04
			if tickerX < -2 then
				tickerX = 1
			end
			for _, t in CollectionService:GetTagged("MarketTicker") do
				local g = t:FindFirstChild("ScreenGui")
				local label = g and g:FindFirstChild("Text") :: TextLabel?
				if label then
					label.Position = UDim2.new(tickerX, 0, 0.1, 0)
				end
			end
			spin += dt
			for _, p in CollectionService:GetTagged("ShowcaseSpin") do
				if p:IsA("BasePart") then
					local base = p:GetAttribute("BaseCFrame") :: CFrame?
					if not base then
						base = p.CFrame
						p:SetAttribute("BaseCFrame", base)
					end
					p.CFrame = CFrame.new(0, math.sin(spin * 1.5) * 0.25, 0) * CFrame.new(base.Position) * CFrame.Angles(0, spin * 0.8, 0) * base.Rotation
				end
			end
		end
		-- countdown + request expiry
		if state and state.State == "Countdown" and state.CountdownEndsAt then
			countdownLabel.Text = string.format("Trading in %d...  (change anything or press UNREADY to stop)", math.max(1, math.ceil(state.CountdownEndsAt - workspace:GetServerTimeNow())))
		elseif countdownLabel then
			countdownLabel.Text = ""
		end
		if requestGui.Enabled and workspace:GetServerTimeNow() > requestExpires then
			requestGui.Enabled = false
			requestFrom = nil
		end
		-- Trade prompts: only on OTHER players, only while I'm in the Trading Hall and not trading.
		elapsed += dt
		if elapsed < 0.3 then
			return
		end
		elapsed = 0
		local myRoot = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local inZone = false
		if myRoot then
			local rel = zone.CFrame:PointToObjectSpace(myRoot.Position)
			inZone = math.abs(rel.X) <= zone.Size.X / 2 and math.abs(rel.Z) <= zone.Size.Z / 2 and math.abs(rel.Y) <= zone.Size.Y / 2 + 5
		end
		for _, p in Players:GetPlayers() do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local prompt = root and root:FindFirstChild("TradePrompt") :: ProximityPrompt?
			if prompt then
				prompt.Enabled = p ~= localPlayer and inZone and state == nil
			end
		end
	end)
end

return TradeController
