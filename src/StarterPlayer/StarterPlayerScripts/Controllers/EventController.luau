--!strict
-- Containment breach (client): siren, pulsing red alarm lighting while you're in the hall,
-- the CONTAINMENT BREACH banner, boss HP bar + timer + your damage %, and the result banner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local EventController = {}
local localPlayer = Players.LocalPlayer

local gui: ScreenGui
local bar: Frame
local fill: Frame
local hpText: TextLabel
local infoText: TextLabel
local siren: Sound

local function inHall(): boolean
	local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local p = root.Position
	local b = Balance.Hall.Bounds
	return p.X > b.MinX and p.X < b.MaxX and p.Z > b.MinZ and p.Z < b.MaxZ and p.Y < b.MaxY
end

local function banner(title: string, lines: { string }, color: Color3, seconds: number)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("BreachBanner")
	if old then
		old:Destroy()
	end
	local g = Instance.new("ScreenGui")
	g.Name = "BreachBanner"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 85
	g.Parent = playerGui
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.32)
	frame.Size = UDim2.fromOffset(660, 90 + #lines * 30)
	frame.BackgroundColor3 = Color3.fromRGB(18, 12, 14)
	frame.BackgroundTransparency = 0.08
	frame.Parent = g
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Scale = 0.5
	scale.Parent = frame
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(0, 12)
	t.Size = UDim2.new(1, 0, 0, 52)
	t.Font = Enum.Font.BuilderSansBold
	t.TextSize = 46
	t.TextColor3 = color
	t.Text = title
	t.Parent = frame
	for i, line in lines do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(0, 64 + (i - 1) * 30)
		l.Size = UDim2.new(1, 0, 0, 28)
		l.Font = Enum.Font.BuilderSansBold
		l.TextSize = 22
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Text = line
		l.Parent = frame
	end
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(seconds, function()
		TweenService:Create(scale, TweenInfo.new(0.3), { Scale = 0 }):Play()
		task.wait(0.32)
		g:Destroy()
	end)
end

local function onState()
	local s = workspace:GetAttribute("BreachState")
	gui.Enabled = s == "Active"
	if s == "Active" then
		if not siren.IsPlaying then
			siren:Play()
		end
		banner("⚠ CONTAINMENT BREACH ⚠", { "The Breach Creature has escaped the central tank!", "Bring your specimen to the hall and fight it!" }, Color3.fromRGB(255, 60, 60), 4)
	else
		siren:Stop()
	end
end

function EventController:Init()
	gui = UIUtil.screenGui("BreachHud", 14)
	gui.Enabled = false
	bar = UIUtil.new("Frame", {
		Name = "BossBar",
		BackgroundColor3 = Color3.fromRGB(30, 18, 22),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 100),
		Size = UDim2.fromOffset(560, 26),
		Parent = gui,
	})
	UIUtil.corner(bar, 6)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(255, 60, 60), Thickness = 2, Parent = bar })
	fill = UIUtil.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(220, 40, 50), Size = UDim2.fromScale(1, 1), Parent = bar })
	UIUtil.corner(fill, 6)
	hpText = UIUtil.label({
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = bar,
	})
	infoText = UIUtil.label({
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		TextColor3 = Color3.fromRGB(255, 200, 200),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 130),
		Size = UDim2.fromOffset(560, 22),
		Parent = gui,
	})

	siren = Instance.new("Sound")
	siren.Name = "BreachSiren"
	siren.SoundId = Balance.Assets.SirenSoundId
	siren.Looped = true
	siren.Volume = 0.5
	siren.Parent = SoundService


	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Events.BreachResult) :: RemoteEvent
	remote.OnClientEvent:Connect(function(result: any)
		if type(result) ~= "table" then
			return
		end
		local lines = {}
		for i, entry in result.Top or {} do
			table.insert(lines, string.format("#%d  %s  -  %d damage (%.1f%%)", i, tostring(entry.Name), tonumber(entry.Damage) or 0, tonumber(entry.Percent) or 0))
		end
		if result.Contained then
			if #lines == 0 then
				table.insert(lines, "Contained!")
			end
			banner("BREACH CONTAINED", lines, Color3.fromRGB(95, 220, 115), 7)
		else
			banner("THE CREATURE ESCAPED", { "No rewards this time. Alarm lighting for 30 seconds." }, Color3.fromRGB(255, 90, 60), 6)
		end
	end)
end

function EventController:Start()
	workspace:GetAttributeChangedSignal("BreachState"):Connect(onState)
	onState()
	RunService.RenderStepped:Connect(function()
		-- (alarm lighting is handled by LightingController's Breach preset)
		local s = workspace:GetAttribute("BreachState")
		if s == "Active" then
			local hp = tonumber(workspace:GetAttribute("BreachBossHP")) or 0
			local maxHp = math.max(1, tonumber(workspace:GetAttribute("BreachBossMaxHP")) or 1)
			fill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
			hpText.Text = string.format("BREACH CREATURE  %d / %d", hp, maxHp)
			local left = math.max(0, (tonumber(workspace:GetAttribute("BreachEndsAt")) or 0) - workspace:GetServerTimeNow())
			local mine = tonumber(localPlayer:GetAttribute("BreachDamage")) or 0
			infoText.Text = string.format("Escapes in %d:%02d   ·   Your damage: %d (%.1f%%)  ·  need %d%% for a reward",
				math.floor(left / 60), math.floor(left) % 60, mine, mine / maxHp * 100, math.floor(Balance.Breach.MinContribution * 100))
		end
	end)
end

return EventController
