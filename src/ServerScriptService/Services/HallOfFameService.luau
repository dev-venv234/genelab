--!strict
-- Hall of Fame: global leaderboards (OrderedDataStores) shown on the four glowing walls,
-- plus statues of the top 3 on the pedestals. Read-only for clients; the server writes
-- online players' scores every PushSeconds and re-reads the top lists every RefreshSeconds.
-- In an unpublished place (test store) it ranks only the players in this server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local DataService = require(script.Parent.DataService)

local HallOfFameService = {}

local H = Balance.HallOfFame
type Entry = { UserId: number, Value: number }

local tops: { [string]: { Entry } } = {}
local nameCache: { [number]: string } = {}
local statueIds: { number } = {}

local function scoreOf(profile: any, stat: string): number
	if stat == "Discoveries" then
		local n = 0
		for _ in profile.Discoveries or {} do
			n += 1
		end
		return n
	end
	return math.floor(tonumber(profile.Stats and profile.Stats[stat]) or 0)
end

local function orderedStore(key: string): any?
	if DataService:IsUsingTestStore() then
		return nil
	end
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore("HallOfFame_" .. key .. "_" .. H.StoreVersion)
	end)
	return if ok then store else nil
end

local function retry(label: string, fn: () -> any): (boolean, any)
	local attempts = Balance.Data and Balance.Data.MaxRetries or 3
	local ok, result
	for i = 1, attempts do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		task.wait(2 ^ i)
	end
	warn("[HallOfFame] " .. label .. " failed: " .. tostring(result))
	return false, result
end

local function nameFor(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local n = if ok and name then name else ("Player " .. userId)
	nameCache[userId] = n
	return n
end

-- Write every online player's scores.
local function push()
	for _, board in H.Boards do
		local store = orderedStore(board.Key)
		if store then
			for _, player in Players:GetPlayers() do
				local profile = DataService:Get(player)
				if profile then
					local value = scoreOf(profile, board.Stat)
					if value > 0 then
						retry("Push " .. board.Key, function()
							store:SetAsync(tostring(player.UserId), value)
						end)
					end
				end
			end
		end
	end
end

-- Re-read the top lists (or rank this server's players on the test store).
local function refresh()
	for _, board in H.Boards do
		local list: { Entry } = {}
		local store = orderedStore(board.Key)
		if store then
			local ok, page = retry("Read " .. board.Key, function()
				return store:GetSortedAsync(false, H.TopCount):GetCurrentPage()
			end)
			if ok then
				for _, item in page do
					table.insert(list, { UserId = tonumber(item.key) :: number, Value = item.value })
				end
			else
				list = tops[board.Key] or {} -- keep the last good list
			end
		else
			for _, player in Players:GetPlayers() do
				local profile = DataService:Get(player)
				if profile then
					table.insert(list, { UserId = player.UserId, Value = scoreOf(profile, board.Stat) })
				end
			end
			table.sort(list, function(a, b)
				return a.Value > b.Value
			end)
			while #list > H.TopCount do
				table.remove(list)
			end
		end
		tops[board.Key] = list
	end
end

------------------------------------------------------------------------
-- Display
------------------------------------------------------------------------

local function boardGui(part: BasePart): (Frame, TextLabel)
	local gui = part:FindFirstChild("BoardGui") :: SurfaceGui?
	if not gui then
		local g = Instance.new("SurfaceGui")
		g.Name = "BoardGui"
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 16
		g.LightInfluence = 0
		g.Brightness = 1.8
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0.16, 0)
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(240, 195, 90)
		title.Parent = g
		local rows = Instance.new("Frame")
		rows.Name = "Rows"
		rows.BackgroundTransparency = 1
		rows.Position = UDim2.new(0.06, 0, 0.19, 0)
		rows.Size = UDim2.new(0.88, 0, 0.78, 0)
		rows.Parent = g
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = rows
		g.Parent = part
		gui = g
	end
	local g = gui :: SurfaceGui
	return g:FindFirstChild("Rows") :: Frame, g:FindFirstChild("Title") :: TextLabel
end

local RANK_COLORS = { Color3.fromRGB(240, 195, 90), Color3.fromRGB(210, 215, 225), Color3.fromRGB(205, 135, 80) }

local function formatValue(board: any, value: number): string
	if board.Stat == "HighestBiome" then
		return (H.BiomeNames :: any)[value] or tostring(value)
	end
	return tostring(value)
end

local function render(boardsFolder: Instance)
	for _, board in H.Boards do
		local part = boardsFolder:FindFirstChild(board.Board) :: BasePart?
		if part then
			local rows, title = boardGui(part)
			title.Text = board.Title
			local list = tops[board.Key] or {}
			for i = 1, H.TopCount do
				local row = rows:FindFirstChild("Row" .. i) :: TextLabel?
				if not row then
					local r = Instance.new("TextLabel")
					r.Name = "Row" .. i
					r.LayoutOrder = i
					r.BackgroundTransparency = 1
					r.Size = UDim2.new(1, 0, 1 / H.TopCount, 0)
					r.Font = Enum.Font.GothamBold
					r.TextScaled = true
					r.TextXAlignment = Enum.TextXAlignment.Left
					r.TextColor3 = RANK_COLORS[i] or Color3.fromRGB(200, 220, 235)
					r.Parent = rows
					row = r
				end
				local e = list[i]
				;(row :: TextLabel).Text = if e
					then string.format("#%d   %s  —  %s", i, nameFor(e.UserId), formatValue(board, e.Value))
					else string.format("#%d   —", i)
			end
		end
	end
end

local function renderStatues(pedestals: Instance)
	local list = tops[H.StatueBoard] or {}
	for rank = 1, 3 do
		local e = list[rank]
		local id = if e then e.UserId else 0
		local ped = pedestals:FindFirstChild("Pedestal" .. rank) :: BasePart?
		local plate = pedestals:FindFirstChild("Nameplate" .. rank, true)
		local text = plate and plate:FindFirstChild("Text", true) :: TextLabel?
		if text then
			text.Text = if e then string.format("#%d  ·  %s  ·  %d WINS", rank, nameFor(id), e.Value) else ("#" .. rank .. "  ·  —")
		end
		if ped and statueIds[rank] ~= id then
			statueIds[rank] = id
			local old = pedestals:FindFirstChild("Statue" .. rank)
			if old then
				old:Destroy()
			end
			if id > 0 then
				local ok, model = pcall(function()
					return Players:CreateHumanoidModelFromUserIdAsync(id)
				end)
				if ok and model then
					model.Name = "Statue" .. rank
					local hum = model:FindFirstChildOfClass("Humanoid")
					if hum then
						hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					end
					for _, d in model:GetDescendants() do
						if d:IsA("BasePart") then
							d.Anchored = true
							d.CanCollide = false
							d.CanTouch = false
							d.CanQuery = false
							d.Material = Enum.Material.Metal -- statue finish
							d.Color = RANK_COLORS[rank]
						elseif d:IsA("Decal") then
							d.Transparency = 0.6
						end
					end
					local top = ped.Position + Vector3.new(0, ped.Size.X / 2, 0)
					local _, size = model:GetBoundingBox()
					model:PivotTo(CFrame.lookAt(top + Vector3.new(0, size.Y / 2, 0), top + Vector3.new(1, size.Y / 2, 0)))
					model.Parent = pedestals
				else
					statueIds[rank] = nil -- try again next refresh
				end
			end
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

-- Biome progress (Stage F/G biomes call this with their depth number).
function HallOfFameService:ReachedBiome(player: Player, depth: number)
	local profile = DataService:Get(player)
	if profile then
		profile.Stats.HighestBiome = math.max(profile.Stats.HighestBiome or 0, depth)
	end
end

function HallOfFameService:GetTop(key: string): { Entry }
	return tops[key] or {}
end

function HallOfFameService:RefreshNow()
	push()
	refresh()
	local hof = workspace:FindFirstChild("Hall") and workspace.Hall:FindFirstChild("HallOfFame")
	if hof then
		render(hof:WaitForChild("Boards"))
		renderStatues(hof:WaitForChild("Pedestals"))
	end
end

function HallOfFameService:Init() end

function HallOfFameService:Start()
	-- Entering the jungle counts as reaching biome 1.
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and player:GetAttribute("InWild") == true then
					HallOfFameService:ReachedBiome(player, 1)
				end
			end
		end
	end)
	task.spawn(function()
		task.wait(8) -- let the first saves load
		local lastPush = 0
		while true do
			if os.clock() - lastPush >= H.PushSeconds then
				lastPush = os.clock()
				push()
			end
			refresh()
			local hof = workspace.Hall:FindFirstChild("HallOfFame")
			if hof then
				render(hof:WaitForChild("Boards"))
				renderStatues(hof:WaitForChild("Pedestals"))
			end
			task.wait(H.RefreshSeconds)
		end
	end)
	-- Final scores on the way out.
	Players.PlayerRemoving:Connect(function(player)
		local profile = DataService:Get(player)
		if not profile then
			return
		end
		for _, board in H.Boards do
			local store = orderedStore(board.Key)
			local value = scoreOf(profile, board.Stat)
			if store and value > 0 then
				task.spawn(retry, "Leave " .. board.Key, function()
					store:SetAsync(tostring(player.UserId), value)
				end)
			end
		end
	end)
end

return HallOfFameService
