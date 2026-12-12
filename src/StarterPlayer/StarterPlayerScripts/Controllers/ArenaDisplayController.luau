--!strict
-- Draws the live stadium match on the four jumbotrons (Arena Expansion, stage 2). The server publishes the
-- numbers as attributes on workspace.ArenaLive; this only redraws them, and only when you're near the stadium.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))

local ArenaDisplayController = {}
local localPlayer = Players.LocalPlayer
local D = Balance.Arena.Display

local live: Folder

local function fmtTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function drawOne(model: Instance)
	local screen = model:FindFirstChild("Screen")
	local gui = screen and screen:FindFirstChild("Display")
	if not gui then
		return
	end
	local function lbl(name: string): TextLabel?
		return gui:FindFirstChild(name) :: TextLabel?
	end
	local function fill(name: string): Frame?
		local back = gui:FindFirstChild(name .. "Back")
		return if back then back:FindFirstChild(name) :: Frame? else nil
	end
	local active = live:GetAttribute("Stadium_Active") == true
	local nameA, nameB = lbl("NameA"), lbl("NameB")
	local infoA, infoB = lbl("InfoA"), lbl("InfoB")
	local timer, ticker = lbl("Timer"), lbl("Ticker")
	local barA, barB = fill("HpBarA"), fill("HpBarB")
	local predictions = lbl("Predictions")
	if not active then
		if nameA then nameA.Text = "—" end
		if nameB then nameB.Text = "—" end
		if infoA then infoA.Text = "" end
		if infoB then infoB.Text = "" end
		if timer then timer.Text = "" end
		if barA then barA.Size = UDim2.fromScale(1, 1) end
		if barB then barB.Size = UDim2.fromScale(1, 1) end
		if ticker then ticker.Text = "NEXT MATCH SOON  ·  QUEUE AT ANY BATTLE TERMINAL" end
		if predictions then predictions.Text = "" end
		return
	end
	local function attr(key: string): any
		return live:GetAttribute("Stadium_" .. key)
	end
	local now = workspace:GetServerTimeNow()
	for i, side in { "A", "B" } do
		local name, info, bar = if i == 1 then nameA else nameB, if i == 1 then infoA else infoB, if i == 1 then barA else barB
		if name then
			name.Text = string.format("%s\n%s", tostring(attr("Name" .. side)), tostring(attr("Creature" .. side)))
		end
		if info then
			info.Text = string.format("Tier %d  ·  Lab %d  ·  Streak %d", attr("Tier" .. side) or 0, attr("Lab" .. side) or 1, attr("Streak" .. side) or 0)
		end
		if bar then
			local hp, maxHp = (attr("Hp" .. side) :: number?) or 0, (attr("MaxHp" .. side) :: number?) or 1
			bar.Size = UDim2.fromScale(math.clamp(hp / math.max(1, maxHp), 0, 1), 1)
		end
	end
	local title = lbl("Title")
	if title then
		local variant = attr("Variant")
		title.Text = if type(variant) == "string" and variant ~= "" then "ZETA LABS ARENA  \u{00B7}  " .. string.upper(variant) else "ZETA LABS ARENA"
	end
	local phase = attr("Phase")
	if timer then
		if phase == "Fight" then
			timer.Text = fmtTime(((attr("EndsAt") :: number?) or now) - now)
		elseif phase == "Countdown" then
			timer.Text = "READY"
		else
			timer.Text = "—"
		end
	end
	if ticker then
		local text = if phase == "Countdown" then "FIGHTERS TAKE THEIR PLACES" elseif phase == "Results" then (if tostring(attr("WinnerName") or "") ~= "" then "WINNER: " .. string.upper(tostring(attr("WinnerName"))) .. "!" else "MATCH OVER") else "FIGHT!"
		for _, side in { "A", "B" } do
			local at = (attr("AbilityAt" .. side) :: number?) or 0
			local ability = attr("Ability" .. side)
			if phase == "Fight" and ability and ability ~= "" and now - at >= 0 and now - at < D.AbilityBannerSeconds then
				text = string.format("%s uses %s!", tostring(attr("Name" .. side)), string.upper(tostring(ability)))
			end
		end
		ticker.Text = text
	end
	if predictions then
		local a, b = attr("PredA"), attr("PredB")
		if type(a) == "number" and type(b) == "number" and a + b > 0 then
			predictions.Text = string.format("SPECTATORS PREDICT:  %s %d%%   ·   %s %d%%", tostring(attr("NameA")), a, tostring(attr("NameB")), b)
		else
			predictions.Text = ""
		end
	end
end

function ArenaDisplayController:Init() end

function ArenaDisplayController:Start()
	live = workspace:WaitForChild("ArenaLive") :: Folder
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / D.UpdateHz then
			return
		end
		acc = 0
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local near = false
		local boards = CollectionService:GetTagged("Jumbotron")
		for _, m in boards do
			local screen = m:FindFirstChild("Screen") :: BasePart?
			if screen and (screen.Position - root.Position).Magnitude < D.NearDistance then
				near = true
				break
			end
		end
		-- spectating by camera counts as "near": the player's avatar is elsewhere but the screens matter less then
		if not near then
			return
		end
		for _, m in boards do
			drawOne(m)
		end
	end)
end

return ArenaDisplayController
