--!strict
-- ZETA LABS security checkpoint. A guard NPC beside the entrance lane asks every player to show their ID:
--  * a player's FIRST visit: the guard issues them a ZETA LABS staff ID (saved in their data, Badge.*)
--  * every visit: the guard turns, scans the ID with his handheld scanner, and waves them through
-- Nothing is ever blocked: it is a welcome ceremony, not a gate. The server decides what the badge says; the client
-- only draws it (ZetaIdController).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Zeta = require(Shared.Config.Zeta)
local RemoteNames = require(Shared.RemoteNames)
local DataService = require(script.Parent.DataService)
local RemoteService = require(script.Parent.RemoteService)

local CheckpointService = {}

local C = Zeta.Checkpoint
local scanned: { [Player]: boolean } = {}
local busy = false -- the guard serves one player at a time
local queue: { Player } = {}
local restCF: CFrame? = nil

local function guardModel(): Model?
	for _, m in CollectionService:GetTagged("ZetaGuard") do
		if m:IsA("Model") then
			return m
		end
	end
	return nil
end

local function badgeNumber(userId: number): string
	-- deterministic and tied to the account: ZL-123456
	return string.format("ZL-%06d", (userId * 7919) % 900000 + 100000)
end

local function strengthOf(profile: any): number
	local S = Zeta.Strength
	local genes = 0
	for _, n in profile.Genes do
		genes += n
	end
	return profile.LabLevel * S.PerLabLevel + profile.Stats.Wins * S.PerWin + #profile.Creatures * S.PerCreature + genes * S.PerGene
end

local function say(guard: Model, text: string)
	local tag = guard:FindFirstChild("Tag")
	local line = tag and tag:FindFirstChildWhichIsA("TextLabel", false)
	local labels = tag and tag:GetChildren() or {}
	local second: TextLabel? = nil
	for _, l in labels do
		if l:IsA("TextLabel") and l.Text == "ZETA LABS SECURITY" or (l:IsA("TextLabel") and l:GetAttribute("Speech")) then
			second = l
		end
	end
	_ = line
	if second then
		second:SetAttribute("Speech", true)
		second.Text = text
		second.TextWrapped = true
		second.TextScaled = false
		second.TextSize = 14
		second.TextColor3 = Color3.fromRGB(255, 255, 255)
	end
end

local function resetSpeech(guard: Model)
	local tag = guard:FindFirstChild("Tag")
	if not tag then
		return
	end
	for _, l in tag:GetChildren() do
		if l:IsA("TextLabel") and l:GetAttribute("Speech") then
			l.Text = "ZETA LABS SECURITY"
			l.TextScaled = true
			l.TextColor3 = Color3.fromRGB(70, 225, 255)
			l:SetAttribute("Speech", nil)
		end
	end
end

local function turnTo(guard: Model, target: Vector3, seconds: number)
	local start = guard:GetPivot()
	local pos = start.Position
	local flat = Vector3.new(target.X, pos.Y, target.Z)
	if (flat - pos).Magnitude < 0.5 then
		return
	end
	local goal = CFrame.lookAt(pos, flat)
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		local a = math.clamp((os.clock() - t0) / seconds, 0, 1)
		guard:PivotTo(start:Lerp(goal, a * a * (3 - 2 * a)))
		task.wait()
	end
	guard:PivotTo(goal)
end

local function runScan(player: Player)
	local guard = guardModel()
	local profile: any = DataService:Get(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not guard or not profile or not root then
		scanned[player] = nil -- try again shortly
		return
	end
	local first = profile.Badge.IssuedAt == 0
	if first then
		profile.Badge.Number = badgeNumber(player.UserId)
		profile.Badge.IssuedAt = os.time()
	end
	local level = profile.LabLevel
	local clearance = Zeta.ClearanceFor(level)
	local payload = {
		Name = player.DisplayName,
		UserName = player.Name,
		UserId = player.UserId,
		Level = level,
		Strength = strengthOf(profile),
		Clearance = clearance.Name,
		Number = profile.Badge.Number,
		IssuedAt = profile.Badge.IssuedAt,
		First = first,
		ScanSeconds = C.BeamSeconds,
	}
	if not guardModel() then
		return
	end
	if restCF == nil then
		restCF = guard:GetPivot()
	end
	turnTo(guard, root.Position, C.TurnSeconds)
	say(guard, if first then C.IssueLine else C.AskLine)
	RemoteService:FireClient(RemoteNames.Events.IdScan, player, payload)
	task.wait(1.2)
	local beam = guard:FindFirstChild("ScanBeam") :: BasePart?
	local eye = guard:FindFirstChild("ScannerEye") :: BasePart?
	if beam then
		beam.Transparency = 0.15
	end
	task.wait(C.BeamSeconds)
	if beam then
		beam.Transparency = 1
	end
	if eye then
		eye.Color = Color3.fromRGB(90, 255, 140)
	end
	say(guard, string.format(C.GrantedLine, player.DisplayName))
	task.wait(C.SpeechSeconds)
	if eye then
		eye.Color = Color3.fromRGB(255, 80, 80)
	end
	resetSpeech(guard)
end

local function drain()
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		local p = table.remove(queue, 1) :: Player
		if p.Parent then
			local ok, err = pcall(runScan, p)
			if not ok then
				warn("[CheckpointService] " .. tostring(err))
			end
		end
	end
	local guard = guardModel()
	if guard and restCF then
		turnTo(guard, restCF.Position + restCF.LookVector * 10, C.TurnSeconds)
	end
	busy = false
end

function CheckpointService:Init() end

function CheckpointService:Start()
	Players.PlayerRemoving:Connect(function(p)
		scanned[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(C.PollSeconds)
			local guard = guardModel()
			if guard then
				local gp = guard:GetPivot().Position
				for _, p in Players:GetPlayers() do
					local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root and not scanned[p] and DataService:Get(p) then
						local d = Vector3.new(root.Position.X - gp.X, 0, root.Position.Z - gp.Z).Magnitude
						if d <= C.ScanRadius then
							scanned[p] = true
							table.insert(queue, p)
						end
					end
				end
				if #queue > 0 then
					task.spawn(drain)
				end
			end
		end
	end)
end

-- Debug (Studio): make the guard scan this player again; wipe=true also removes their badge (shows the first-visit ID issue).
function CheckpointService:DebugRescan(player: Player, wipe: boolean)
	local profile: any = DataService:Get(player)
	if profile and wipe then
		profile.Badge = { Number = "", IssuedAt = 0 }
	end
	scanned[player] = nil
end

return CheckpointService
