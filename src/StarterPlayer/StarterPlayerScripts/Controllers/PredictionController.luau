--!strict
-- Predictions + the Prediction Shop (Arena Expansion, stage 3). Just the screens: the SERVER opens and locks
-- the window, counts the picks, decides the winner and awards the points. Nothing here is staked or bought.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local PredictionController = {}
local localPlayer = Players.LocalPlayer
local P = Balance.Predictions

local pickFn: RemoteFunction, buyFn: RemoteFunction, equipFn: RemoteFunction
local gui: ScreenGui
local card: Frame
local header: TextLabel
local subline: TextLabel
local btnA: TextButton, btnB: TextButton
local pctA: TextLabel, pctB: TextLabel
local note: TextLabel
local shop: Frame
local shopList: ScrollingFrame
local shopPoints: TextLabel
local shopMsg: TextLabel

local state: { [string]: any }? = nil
local hideAt = 0
local CYAN = Color3.fromRGB(70, 220, 255)

local function myPoints(): number
	local d = DataController:Get()
	return if d and d.PredictionPoints then d.PredictionPoints else 0
end

------------------------------------------------------------------------
-- The pick card
------------------------------------------------------------------------

local function drawCard()
	if not state then
		card.Visible = false
		return
	end
	local s = state :: { [string]: any }
	card.Visible = true
	local phase = s.Phase
	local pick = s.Pick
	btnA.Text = string.format("%s\n%s", s.NameA, s.CreatureA)
	btnB.Text = string.format("%s\n%s", s.NameB, s.CreatureB)
	pctA.Text = if (s.CountA + s.CountB) > 0 then string.format("%d%%  (%d)", s.PctA, s.CountA) else "-"
	pctB.Text = if (s.CountA + s.CountB) > 0 then string.format("%d%%  (%d)", s.PctB, s.CountB) else "-"
	btnA.BackgroundColor3 = if pick == 1 then Color3.fromRGB(220, 80, 80) else Color3.fromRGB(70, 46, 52)
	btnB.BackgroundColor3 = if pick == 2 then Color3.fromRGB(80, 130, 230) else Color3.fromRGB(44, 54, 76)
	btnA.Active = phase == "Open"
	btnB.Active = phase == "Open"
	if phase == "Open" then
		header.Text = "PREDICT THE WINNER"
		subline.Text = if pick then "Your pick is in. You can change it until the fight starts." else "Tap a fighter. It costs nothing, and you lose nothing if you're wrong."
		note.Text = ""
	elseif phase == "Locked" then
		header.Text = "PREDICTIONS LOCKED"
		subline.Text = if pick then ("You picked " .. (if pick == 1 then s.NameA else s.NameB)) else "You didn't pick this time."
		note.Text = ""
	else
		header.Text = if s.Correct then "YOU CALLED IT!" else "NOT THIS TIME"
		subline.Text = (if s.WinnerIndex == 1 then s.NameA else s.NameB) .. " won the fight."
		if s.Correct then
			note.Text = string.format("+%d Prediction Points   ·   streak %d   ·   total %d%s", s.Points, s.Streak, s.Total, if s.Capped then "   (daily limit reached)" else "")
			note.TextColor3 = Color3.fromRGB(150, 255, 160)
		else
			note.Text = string.format("Nothing lost. Total %d points.", s.Total)
			note.TextColor3 = Color3.fromRGB(200, 210, 225)
		end
	end
end

local function onState(s: { [string]: any })
	state = s
	if s.Phase == "Result" then
		hideAt = os.clock() + 7
	else
		hideAt = math.huge
	end
	drawCard()
end

local function sendPick(side: number)
	local s = state
	if not s or s.Phase ~= "Open" then
		return
	end
	local ok, success, msg = pcall(function()
		return pickFn:InvokeServer(s.MatchId, side)
	end)
	if not ok or not success then
		note.Text = tostring(if ok then msg else "Couldn't send your pick.")
		note.TextColor3 = Color3.fromRGB(255, 190, 120)
	end
end

------------------------------------------------------------------------
-- The shop
------------------------------------------------------------------------

local function shopSay(text: string, good: boolean)
	shopMsg.Text = text
	shopMsg.TextColor3 = if good then Color3.fromRGB(150, 255, 160) else Color3.fromRGB(255, 190, 120)
end

local function renderShop()
	for _, c in shopList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local d = DataController:Get()
	local owned = (d and d.Cosmetics and d.Cosmetics.Owned) or {}
	local equippedTitle = d and d.Cosmetics and d.Cosmetics.Title
	local equippedColor = d and d.Cosmetics and d.Cosmetics.NameColor
	shopPoints.Text = string.format("%d Prediction Points", myPoints())
	local order = 0
	local function section(title: string)
		order += 1
		UIUtil.label({ Text = title, Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = CYAN, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -8, 0, 28), LayoutOrder = order, Parent = shopList })
	end
	local function row(item: any, kind: string, equippedId: string?)
		order += 1
		local f = UIUtil.new("Frame", { BackgroundColor3 = Color3.fromRGB(26, 32, 44), Size = UDim2.new(1, -8, 0, 40), LayoutOrder = order, Parent = shopList }) :: Frame
		UIUtil.corner(f, 8)
		local name = item.Name or item.Text
		UIUtil.label({ Text = name, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = item.Color or Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.5, 0, 1, 0), Parent = f })
		local isOwned = owned[item.Id] == true
		local function button(text: string, color: Color3, onClick: () -> ())
			local b = UIUtil.new("TextButton", { Text = text, Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = color, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(112, 28), Parent = f }) :: TextButton
			UIUtil.corner(b, 6)
			b.Activated:Connect(onClick)
		end
		if not isOwned then
			button(string.format("UNLOCK  %d", item.Cost), Color3.fromRGB(50, 130, 90), function()
				local ok, success, msg = pcall(function()
					return buyFn:InvokeServer(item.Id)
				end)
				shopSay(tostring(if ok then msg else "Couldn't reach the shop."), ok and success == true)
			end)
		elseif kind == "StandEmote" then
			UIUtil.label({ Text = "OWNED  (use in the stands)", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(150, 255, 160), TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(190, 28), Parent = f })
		else
			local on = equippedId == item.Id
			button(if on then "EQUIPPED" else "EQUIP", if on then Color3.fromRGB(70, 110, 190) else Color3.fromRGB(60, 80, 120), function()
				local ok, success, msg = pcall(function()
					return equipFn:InvokeServer(kind, if on then nil else item.Id)
				end)
				shopSay(tostring(if ok then msg else "Couldn't reach the shop."), ok and success == true)
			end)
		end
	end
	section("TITLES")
	for _, item in P.Shop.Titles do row(item, "Title", equippedTitle) end
	section("NAME COLORS")
	for _, item in P.Shop.NameColors do row(item, "NameColor", equippedColor) end
	section("STAND REACTIONS")
	for _, item in P.Shop.StandEmotes do row(item, "StandEmote", nil) end
end

local function openShop()
	shop.Visible = true
	shopMsg.Text = ""
	renderShop()
end

------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------

function PredictionController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	pickFn = remotes:WaitForChild(RemoteNames.Functions.PredictionPick) :: RemoteFunction
	buyFn = remotes:WaitForChild(RemoteNames.Functions.PredictionShopBuy) :: RemoteFunction
	equipFn = remotes:WaitForChild(RemoteNames.Functions.PredictionShopEquip) :: RemoteFunction
	gui = UIUtil.screenGui("PredictionGui", 23)

	card = UIUtil.new("Frame", { Name = "Card", BackgroundColor3 = Color3.fromRGB(14, 18, 26), BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(560, 190), Visible = false, Parent = gui }) :: Frame
	UIUtil.corner(card, 14)
	UIUtil.new("UIStroke", { Color = CYAN, Thickness = 2, Parent = card })
	header = UIUtil.label({ Text = "", Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = CYAN, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 30), Parent = card })
	subline = UIUtil.label({ Text = "", Font = Enum.Font.GothamMedium, TextSize = 15, TextColor3 = Color3.fromRGB(200, 210, 225), Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 20), Parent = card })
	local function pickButton(x: number, color: Color3, side: number): (TextButton, TextLabel)
		local b = UIUtil.new("TextButton", { Text = "", Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = color, Position = UDim2.new(x, 0, 0, 66), Size = UDim2.new(0.46, 0, 0, 64), Parent = card }) :: TextButton
		UIUtil.corner(b, 10)
		b.Activated:Connect(function()
			sendPick(side)
		end)
		local l = UIUtil.label({ Text = "-", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 235, 150), Position = UDim2.new(x, 0, 0, 132), Size = UDim2.new(0.46, 0, 0, 22), Parent = card })
		return b, l
	end
	btnA, pctA = pickButton(0.03, Color3.fromRGB(70, 46, 52), 1)
	btnB, pctB = pickButton(0.51, Color3.fromRGB(44, 54, 76), 2)
	note = UIUtil.label({ Text = "", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.fromRGB(200, 210, 225), Position = UDim2.fromOffset(0, 158), Size = UDim2.new(1, 0, 0, 24), Parent = card })

	shop = UIUtil.new("Frame", { Name = "Shop", BackgroundColor3 = Color3.fromRGB(14, 18, 26), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 470), Visible = false, Parent = gui }) :: Frame
	UIUtil.corner(shop, 14)
	UIUtil.new("UIStroke", { Color = CYAN, Thickness = 2, Parent = shop })
	UIUtil.label({ Text = "PREDICTION SHOP", Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = CYAN, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 8), Size = UDim2.new(1, -80, 0, 34), Parent = shop })
	shopPoints = UIUtil.label({ Text = "", Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = Color3.fromRGB(255, 235, 150), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 44), Size = UDim2.new(1, -36, 0, 22), Parent = shop })
	UIUtil.label({ Text = "Points are earned only by predicting winners correctly. They can't be bought or traded, and they only unlock cosmetics.", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Color3.fromRGB(170, 185, 205), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Position = UDim2.fromOffset(18, 66), Size = UDim2.new(1, -36, 0, 30), Parent = shop })
	local close = UIUtil.new("TextButton", { Text = "X", Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(170, 50, 60), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(40, 36), Parent = shop }) :: TextButton
	UIUtil.corner(close, 8)
	close.Activated:Connect(function()
		shop.Visible = false
	end)
	shopList = UIUtil.new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 102), Size = UDim2.new(1, -28, 1, -146), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = shop }) :: ScrollingFrame
	UIUtil.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = shopList })
	shopMsg = UIUtil.label({ Text = "", Font = Enum.Font.GothamBold, TextSize = 15, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -10), Size = UDim2.new(1, -36, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, Parent = shop })
end

local function bindTerminal(base: Instance)
	local prompt = base:FindFirstChild("ShopPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player)
			if player == localPlayer then
				openShop()
			end
		end)
	end
end

function PredictionController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild(RemoteNames.Events.PredictionState) :: RemoteEvent).OnClientEvent:Connect(onState)
	for _, t in CollectionService:GetTagged("SpectateTerminal") do
		bindTerminal(t)
	end
	CollectionService:GetInstanceAddedSignal("SpectateTerminal"):Connect(function(t)
		task.defer(bindTerminal, t)
	end)
	DataController.Changed:Connect(function()
		if shop.Visible then
			renderShop()
		end
	end)
	-- the card follows the countdown, hides itself after a result, and disappears when you stop spectating
	RunService.Heartbeat:Connect(function()
		if not state then
			return
		end
		local s = state :: { [string]: any }
		if s.Phase == "Open" then
			local left = math.max(0, (s.LocksAt :: number) - workspace:GetServerTimeNow())
			header.Text = string.format("PREDICT THE WINNER  ·  %d", math.ceil(left))
		end
		if os.clock() > hideAt or localPlayer:GetAttribute("SpectateMode") == nil and s.Phase ~= "Result" then
			state = nil
			drawCard()
		end
	end)
end

return PredictionController
