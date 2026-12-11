--!strict
-- The Discovery Board: one card per mutation. Undiscovered = "???" + a hint.
-- Discovered = name, secret ability, and the FIRST PLAYER EVER (across all servers) to find it.
-- First-discoverers live in one key of a separate DataStore, claimed with UpdateAsync so two
-- players can never both be "first". Refreshes every Balance.Discovery.RefreshSeconds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Mutations = require(Shared.Config.Mutations)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)

local DiscoveryService = {}

type FirstRecord = { UserId: number, Name: string, Time: number }
type Card = { Bar: Frame, Title: TextLabel, Sub: TextLabel, First: TextLabel }

local D = Balance.Discovery
local firsts: { [string]: FirstRecord } = {}
local cards: { [string]: Card } = {}

local function sortedMutations(): { any }
	local list = {}
	for _, m in Mutations do
		table.insert(list, m)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

local function label(parent: Instance, name: string, text: string, y: number, h: number, size: number, bold: boolean): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(0, 16, 0, y)
	l.Size = UDim2.new(1, -32, 0, h)
	l.Font = if bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSans
	l.TextSize = size
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Text = text
	l.Parent = parent
	return l
end

local function buildBoard()
	local hall = workspace:WaitForChild("Hall")
	local board = hall:WaitForChild("DiscoveryBoard"):WaitForChild("Board") :: BasePart
	local old = board:FindFirstChild("BoardGui")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BoardGui"
	gui.Face = Enum.NormalId.Back -- faces down the hall toward the spawn
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(1680, 1100)
	gui.LightInfluence = 0
	gui.MaxDistance = 400

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 90)
	title.Font = Enum.Font.BuilderSansBold
	title.TextSize = 72
	title.TextColor3 = Color3.fromRGB(200, 160, 255)
	title.Text = "DISCOVERY BOARD"
	title.Parent = gui

	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromOffset(30, 100)
	grid.Size = UDim2.new(1, -60, 1, -120)
	grid.Parent = gui
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(395, 310)
	layout.CellPadding = UDim2.fromOffset(18, 18)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	for _, m in sortedMutations() do
		local card = Instance.new("Frame")
		card.Name = "Card_" .. m.Id
		card.LayoutOrder = m.Order
		card.BackgroundColor3 = Color3.fromRGB(32, 34, 42)
		card.Parent = grid
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = card
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.Size = UDim2.new(1, 0, 0, 14)
		bar.BorderSizePixel = 0
		bar.Parent = card
		cards[m.Id] = {
			Bar = bar,
			Title = label(card, "Title", "???", 26, 56, 46, true),
			Sub = label(card, "Sub", "", 90, 120, 26, false),
			First = label(card, "First", "", 220, 70, 26, true),
		}
	end
	gui.Parent = board
end

local function render()
	for id, card in cards do
		local m = Mutations[id]
		local first = firsts[id]
		if first then
			card.Bar.BackgroundColor3 = m.Color
			card.Title.Text = "★ " .. m.Name
			card.Title.TextColor3 = m.Color
			card.Sub.Text = string.format("%s\nSecret: %s", m.Description, m.Secret.Name)
			card.First.Text = "First discovered by " .. tostring(first.Name)
			card.First.TextColor3 = Color3.fromRGB(255, 215, 80)
		else
			card.Bar.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
			card.Title.Text = "???"
			card.Title.TextColor3 = Color3.fromRGB(150, 150, 160)
			card.Sub.Text = '"' .. m.Hint .. '"'
			card.First.Text = if m.Kind == "Combo" then "Undiscovered  ·  needs a special gene combo" else "Undiscovered"
			card.First.TextColor3 = Color3.fromRGB(150, 150, 160)
		end
	end
end

local function refresh()
	local ok, result = DataService:WithRetries("Discovery refresh", D.StoreName, function(store)
		return store:GetAsync(D.Key)
	end)
	if ok then
		firsts = if type(result) == "table" then result else {}
		render()
	end
end

-- Called when a player hatches a mutation. Claims "first ever" if nobody has it yet.
function DiscoveryService:Report(player: Player, mutationId: string)
	local mutation = Mutations[mutationId]
	if not mutation then
		return
	end
	local claimed = false
	local latest: { [string]: FirstRecord }? = nil
	local ok = DataService:WithRetries("Discovery claim", D.StoreName, function(store)
		return store:UpdateAsync(D.Key, function(old: any)
			local data = if type(old) == "table" then old else {}
			claimed = false
			latest = data
			if data[mutationId] then
				return nil -- someone already has it: don't write
			end
			data[mutationId] = { UserId = player.UserId, Name = player.Name, Time = os.time() }
			claimed = true
			return data
		end)
	end)
	if ok and latest then
		firsts = latest
		render()
	end
	if ok and claimed then
		print(string.format("[DiscoveryService] %s is the FIRST EVER to discover %s", player.Name, mutation.Name))
		RemoteService:FireAllClients(RemoteNames.Events.DiscoveryAnnounced, player.Name, mutation.Name, mutation.Color)
	end
end

function DiscoveryService:GetFirsts(): { [string]: FirstRecord }
	return firsts
end

function DiscoveryService:Init() end

function DiscoveryService:Start()
	buildBoard()
	render()
	task.spawn(function()
		while true do
			refresh()
			task.wait(D.RefreshSeconds)
		end
	end)
end

return DiscoveryService
