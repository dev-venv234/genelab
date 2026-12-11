--!strict
-- Win/lose screen: fight summary, Biomass earned, and (for the winner) pick 1 gene
-- from the loser's recipe. The server validates the pick.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Genes = require(Shared:WaitForChild("Config"):WaitForChild("Genes"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local ResultsController = {}

local gui: ScreenGui
local panel: Frame
local title: TextLabel
local subtitle: TextLabel
local statsFrame: Frame
local rewardTitle: TextLabel
local rewardRow: Frame
local footer: TextLabel
local chooseRemote: RemoteFunction
local deadline: number? = nil
local returnAt: number? = nil
local choosing = false

local REASONS = {
	Knockout = { Won = "Opponent knocked out!", Lost = "Your specimen was knocked out." },
	Time = { Won = "Time's up - you had more HP left.", Lost = "Time's up - they had more HP left." },
	Disconnect = { Won = "Your opponent left the fight.", Lost = "You left the fight." },
}

local function abilitiesText(used: any): string
	local parts = {}
	if type(used) == "table" then
		for name, count in used do
			table.insert(parts, string.format("%s x%d", tostring(name), tonumber(count) or 0))
		end
	end
	table.sort(parts)
	return if #parts > 0 then table.concat(parts, ", ") else "none"
end

local function fillStats(you: any, opp: any)
	for _, child in statsFrame:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local rows = {
		{ "", "YOU", "OPPONENT" },
		{ "Damage dealt", string.format("%g", you.DamageDealt), string.format("%g", opp.DamageDealt) },
		{ "Hits landed", tostring(you.Hits), tostring(opp.Hits) },
		{ "Dodges used", tostring(you.Dodges), tostring(opp.Dodges) },
		{ "Attacks dodged", tostring(you.AttacksDodged), tostring(opp.AttacksDodged) },
		{ "Rends dodged", tostring(you.RendsDodged), tostring(opp.RendsDodged) },
		{ "Abilities used", abilitiesText(you.AbilitiesUsed), abilitiesText(opp.AbilitiesUsed) },
	}
	for i, row in rows do
		local y = (i - 1) * 24
		local header = i == 1
		for col, text in row do
			UIUtil.label({
				Text = text,
				Font = if header or col == 1 then Enum.Font.BuilderSansBold else Enum.Font.BuilderSans,
				TextSize = if header then 14 else 16,
				TextColor3 = if header then UIUtil.Colors.Subtle else UIUtil.Colors.Text,
				TextXAlignment = if col == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new((col - 1) * 0.3333, if col == 1 then 0 else 0, 0, y),
				Size = UDim2.new(0.3333, 0, 0, 22),
				Parent = statsFrame,
			})
		end
	end
end

local function close()
	gui.Enabled = false
	deadline = nil
	returnAt = nil
end

local function show(result: any)
	local won = result.Won == true
	title.Text = if won then "VICTORY" else "DEFEAT"
	title.TextColor3 = if won then UIUtil.Colors.Good else UIUtil.Colors.Bad
	local reason = (REASONS :: any)[result.Reason]
	subtitle.Text = string.format("vs %s  ·  %s  ·  +%d Biomass", tostring(result.OpponentName),
		if reason then (if won then reason.Won else reason.Lost) else tostring(result.Reason), tonumber(result.Biomass) or 0)
	fillStats(result.You or {}, result.Opponent or {})

	for _, child in rewardRow:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local options = result.RewardOptions
	if won and type(options) == "table" and #options > 0 then
		rewardTitle.Text = "CHOOSE 1 GENE FROM THEIR RECIPE"
		rewardTitle.Visible = true
		for _, geneId in options do
			local gene = Genes[geneId]
			if gene then
				local card = UIUtil.geneCard(gene, 1)
				card.Size = UDim2.fromOffset(200, 104)
				local count = card:FindFirstChild("Count") :: TextLabel?
				if count then
					count.Text = "+1"
					count.TextColor3 = UIUtil.Colors.Good
				end
				card.Activated:Connect(function()
					if choosing then
						return
					end
					choosing = true
					local ok, message = chooseRemote:InvokeServer(geneId)
					choosing = false
					if ok then
						close()
					else
						ToastController:Show(if type(message) == "string" then message else "Couldn't pick that gene.", "error")
					end
				end)
				card.Parent = rewardRow
			end
		end
		deadline = tonumber(result.RewardDeadline)
		returnAt = nil
	else
		rewardTitle.Text = "Your specimen survived. Train up and try again!"
		rewardTitle.Visible = true
		deadline = nil
		returnAt = tonumber(result.ReturnAt)
	end
	gui.Enabled = true
end

function ResultsController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	chooseRemote = remotes:WaitForChild(RemoteNames.Functions.ChooseReward) :: RemoteFunction

	gui = UIUtil.screenGui("ResultsGui", 30)
	gui.Enabled = false
	panel = UIUtil.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(660, 470),
		BackgroundColor3 = UIUtil.Colors.Panel,
		Parent = gui,
	})
	UIUtil.corner(panel, 14)
	title = UIUtil.label({
		Name = "Title",
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 48,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 52),
		Parent = panel,
	})
	subtitle = UIUtil.label({
		Name = "Subtitle",
		Text = "",
		TextColor3 = UIUtil.Colors.Subtle,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(20, 66),
		Size = UDim2.new(1, -40, 0, 22),
		Parent = panel,
	})
	statsFrame = UIUtil.new("Frame", {
		Name = "Stats",
		BackgroundColor3 = UIUtil.Colors.Card,
		Position = UDim2.fromOffset(30, 100),
		Size = UDim2.new(1, -60, 0, 176),
		Parent = panel,
	})
	UIUtil.corner(statsFrame, 10)
	UIUtil.new("UIPadding", {
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 8),
		Parent = statsFrame,
	})
	rewardTitle = UIUtil.label({
		Name = "RewardTitle",
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(20, 288),
		Size = UDim2.new(1, -40, 0, 22),
		Parent = panel,
	})
	rewardRow = UIUtil.new("Frame", {
		Name = "RewardRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 316),
		Size = UDim2.new(1, -40, 0, 104),
		Parent = panel,
	})
	UIUtil.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
		Parent = rewardRow,
	})
	footer = UIUtil.label({
		Name = "Footer",
		Text = "",
		TextColor3 = UIUtil.Colors.Subtle,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 20, 1, -38),
		Size = UDim2.new(1, -40, 0, 22),
		Parent = panel,
	})

	local resultRemote = remotes:WaitForChild(RemoteNames.Events.BattleResult) :: RemoteEvent
	resultRemote.OnClientEvent:Connect(function(result: any)
		if type(result) == "table" then
			show(result)
		end
	end)
	local stateRemote = remotes:WaitForChild(RemoteNames.Events.BattleState) :: RemoteEvent
	stateRemote.OnClientEvent:Connect(function(state: any)
		if type(state) == "table" and state.Phase == "None" then
			close()
		end
	end)
end

function ResultsController:Start()
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		local now = workspace:GetServerTimeNow()
		if deadline then
			footer.Text = string.format("Pick within %ds or the first gene is chosen for you.", math.max(0, math.ceil(deadline - now)))
		elseif returnAt then
			footer.Text = string.format("Returning to your lab in %ds...", math.max(0, math.ceil(returnAt - now)))
		else
			footer.Text = ""
		end
	end)
end

return ResultsController
