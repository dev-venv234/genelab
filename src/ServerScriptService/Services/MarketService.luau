--!strict
-- The Gene Exchange market screens. Every completed trade is recorded here as GENE NAMES +
-- RARITY ONLY (no player names, no user ids). This server's numbers are merged into one global
-- record every MarketSyncSeconds (UpdateAsync + retries), so every server shows the same market.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local DataService = require(script.Parent.DataService)

local MarketService = {}

local T = Balance.Trade
local RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Breach", "Apex" }

type Side = { Genes: { [string]: number }, Specimens: number }
type Entry = { Time: number, A: Side, B: Side }
type Market = { Counts: { [string]: number }, Rarity: { [string]: number }, Recent: { Entry }, Total: number }

local function emptyMarket(): Market
	return { Counts = {}, Rarity = {}, Recent = {}, Total = 0 }
end

local market: Market = emptyMarket() -- what the screens show (global + this server's unsynced part)
local pending: Market = emptyMarket() -- this server's trades not yet merged into the global record

------------------------------------------------------------------------
-- Recording
------------------------------------------------------------------------

local function cleanSide(genes: { [string]: number }, specimens: number): Side
	local out: { [string]: number } = {}
	for id, n in genes do
		if Genes[id] and n > 0 then
			out[id] = n
		end
	end
	return { Genes = out, Specimens = specimens }
end

local function add(m: Market, entry: Entry)
	m.Total += 1
	for _, side in { entry.A, entry.B } do
		for id, n in side.Genes do
			m.Counts[id] = (m.Counts[id] or 0) + n
			local r = Genes[id].Rarity
			m.Rarity[r] = (m.Rarity[r] or 0) + n
		end
	end
	table.insert(m.Recent, 1, entry)
	while #m.Recent > T.MarketRecentCount do
		table.remove(m.Recent)
	end
end

local render: () -> ()

-- Called by TradeService after a successful swap.
function MarketService:RecordTrade(genesA: { [string]: number }, specimensA: number, genesB: { [string]: number }, specimensB: number)
	local entry: Entry = { Time = os.time(), A = cleanSide(genesA, specimensA), B = cleanSide(genesB, specimensB) }
	add(pending, entry)
	add(market, entry)
	render()
end

------------------------------------------------------------------------
-- Screens
------------------------------------------------------------------------

local function hex(c: Color3): string
	return c:ToHex()
end

local function sideText(side: Side): string
	local ids = {}
	for id in side.Genes do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return (Genes[a].Order or 0) < (Genes[b].Order or 0)
	end)
	local parts = {}
	for _, id in ids do
		local g = Genes[id]
		table.insert(parts, string.format("<font color='#%s'>%dx %s</font>", hex(Balance.Rarities[g.Rarity] or Color3.new(1, 1, 1)), side.Genes[id], g.Name))
	end
	if side.Specimens > 0 then
		table.insert(parts, string.format("<font color='#ffffff'>%d specimen%s</font>", side.Specimens, if side.Specimens == 1 then "" else "s"))
	end
	return if #parts > 0 then table.concat(parts, " + ") else "<font color='#777777'>nothing</font>"
end

local function rows(screen: Instance): Frame?
	local g = screen:FindFirstChild("ScreenGui")
	return g and g:FindFirstChild("Rows") :: Frame?
end

local function clearRows(list: Frame)
	for _, c in list:GetChildren() do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

local function textRow(list: Frame, order: number, text: string, height: number)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, height, 0)
	t.LayoutOrder = order
	t.RichText = true
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Text = text
	t.Parent = list
	return t
end

local function barRow(list: Frame, order: number, name: string, color: Color3, value: number, max: number, height: number)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, height, 0)
	f.LayoutOrder = order
	f.Parent = list
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(0.34, 0, 1, 0)
	l.TextScaled = true
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = name
	l.Parent = f
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
	back.BorderSizePixel = 0
	back.Position = UDim2.new(0.36, 0, 0.2, 0)
	back.Size = UDim2.new(0.5, 0, 0.6, 0)
	back.Parent = f
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new(if max > 0 then math.max(0.02, value / max) else 0.02, 0, 1, 0)
	fill.Parent = back
	local v = Instance.new("TextLabel")
	v.BackgroundTransparency = 1
	v.Position = UDim2.new(0.88, 0, 0, 0)
	v.Size = UDim2.new(0.12, 0, 1, 0)
	v.TextScaled = true
	v.Font = Enum.Font.Code
	v.TextColor3 = Color3.new(1, 1, 1)
	v.TextXAlignment = Enum.TextXAlignment.Right
	v.Text = tostring(value)
	v.Parent = f
end

render = function()
	for _, screen in CollectionService:GetTagged("MarketScreen") do
		local list = rows(screen)
		if not list then
			continue
		end
		clearRows(list)
		local kind = screen:GetAttribute("Kind")
		if kind == "RecentTrades" then
			if #market.Recent == 0 then
				textRow(list, 1, "<font color='#777777'>No trades yet. Be the first!</font>", 0.09)
			end
			for i, e in market.Recent do
				textRow(list, i, sideText(e.A) .. "  <font color='#e1b450'>⇄</font>  " .. sideText(e.B), 0.09)
			end
		elseif kind == "MostTraded" then
			local ids = {}
			for id, n in market.Counts do
				if n > 0 and Genes[id] then
					table.insert(ids, id)
				end
			end
			table.sort(ids, function(a, b)
				return market.Counts[a] > market.Counts[b]
			end)
			local max = if ids[1] then market.Counts[ids[1]] else 0
			if #ids == 0 then
				textRow(list, 1, "<font color='#777777'>Waiting for trades...</font>", 0.12)
			end
			for i = 1, math.min(#ids, T.MarketTopCount) do
				local g = Genes[ids[i]]
				barRow(list, i, string.format("%d. %s", i, g.Name), Balance.Rarities[g.Rarity] or Color3.new(1, 1, 1), market.Counts[ids[i]], max, 0.14)
			end
		elseif kind == "RarityIndex" then
			local max = 0
			for _, r in RARITY_ORDER do
				max = math.max(max, market.Rarity[r] or 0)
			end
			for i, r in RARITY_ORDER do
				barRow(list, i, string.upper(r), Balance.Rarities[r], market.Rarity[r] or 0, max, 0.16)
			end
			textRow(list, 10, string.format("<font color='#aaaaaa'>TOTAL TRADES: %d</font>", market.Total), 0.1)
		end
	end
	-- ticker: one line, scrolled on each client
	local bits = {}
	local ids = {}
	for id in Genes do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return (Genes[a].Order or 0) < (Genes[b].Order or 0)
	end)
	for _, id in ids do
		local g = Genes[id]
		table.insert(bits, string.format("%s [%s] %d", string.upper(g.Name), string.upper(g.Rarity), market.Counts[id] or 0))
	end
	local tickerText = "GENE EXCHANGE  ·  " .. table.concat(bits, "   ·   ") .. "   ·   "
	for _, t in CollectionService:GetTagged("MarketTicker") do
		local g = t:FindFirstChild("ScreenGui")
		local label = g and g:FindFirstChild("Text") :: TextLabel?
		if label then
			label.Text = tickerText
		end
	end
end

------------------------------------------------------------------------
-- Global sync
------------------------------------------------------------------------

local function sanitizeMarket(raw: any): Market
	local m = emptyMarket()
	if type(raw) ~= "table" then
		return m
	end
	if type(raw.Counts) == "table" then
		for id, n in raw.Counts do
			if Genes[id] and type(n) == "number" then
				m.Counts[id] = n
			end
		end
	end
	if type(raw.Rarity) == "table" then
		for r, n in raw.Rarity do
			if type(r) == "string" and type(n) == "number" then
				m.Rarity[r] = n
			end
		end
	end
	if type(raw.Recent) == "table" then
		for _, e in raw.Recent do
			if type(e) == "table" and type(e.A) == "table" and type(e.B) == "table" then
				table.insert(m.Recent, {
					Time = tonumber(e.Time) or 0,
					A = cleanSide(type(e.A.Genes) == "table" and e.A.Genes or {}, tonumber(e.A.Specimens) or 0),
					B = cleanSide(type(e.B.Genes) == "table" and e.B.Genes or {}, tonumber(e.B.Specimens) or 0),
				})
			end
		end
	end
	m.Total = tonumber(raw.Total) or 0
	return m
end

local function sync()
	local sending = pending
	pending = emptyMarket()
	local merged: Market? = nil
	local ok = DataService:WithRetries("Market sync", T.MarketStoreName, function(store)
		return store:UpdateAsync(T.MarketKey, function(old)
			local m = sanitizeMarket(old)
			for id, n in sending.Counts do
				m.Counts[id] = (m.Counts[id] or 0) + n
			end
			for r, n in sending.Rarity do
				m.Rarity[r] = (m.Rarity[r] or 0) + n
			end
			m.Total += sending.Total
			for i = #sending.Recent, 1, -1 do
				table.insert(m.Recent, 1, sending.Recent[i])
			end
			table.sort(m.Recent, function(a, b)
				return a.Time > b.Time
			end)
			while #m.Recent > T.MarketRecentCount do
				table.remove(m.Recent)
			end
			merged = m
			return m
		end)
	end)
	if ok and merged then
		-- global record + anything traded here while we were syncing
		local view = merged :: Market
		for i = #pending.Recent, 1, -1 do
			table.insert(view.Recent, 1, pending.Recent[i])
		end
		for id, n in pending.Counts do
			view.Counts[id] = (view.Counts[id] or 0) + n
		end
		for r, n in pending.Rarity do
			view.Rarity[r] = (view.Rarity[r] or 0) + n
		end
		view.Total += pending.Total
		market = view
		render()
	else
		-- put it back so it's sent next time
		for id, n in sending.Counts do
			pending.Counts[id] = (pending.Counts[id] or 0) + n
		end
		for r, n in sending.Rarity do
			pending.Rarity[r] = (pending.Rarity[r] or 0) + n
		end
		pending.Total += sending.Total
		for _, e in sending.Recent do
			table.insert(pending.Recent, e)
		end
		warn("[MarketService] Market sync failed; will retry.")
	end
end

function MarketService:SyncNow()
	sync()
end

function MarketService:Init() end

function MarketService:Start()
	render()
	task.spawn(function()
		sync() -- load the global market at startup
		while true do
			task.wait(T.MarketSyncSeconds)
			sync()
		end
	end)
	game:BindToClose(function()
		if pending.Total > 0 then
			sync()
		end
	end)
end

return MarketService
