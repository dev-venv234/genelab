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
local waveTrack: AnimationTrack? = nil
local idleTrack: AnimationTrack? = nil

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

-- The player pulls out their ID: the right arm comes up and a card appears in their hand (visible to everyone).
local function pullOutId(player: Player, info: any): (() -> ())?
	local char = player.Character
	local hand = char and char:FindFirstChild("RightHand") :: BasePart?
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not char or not hand or not animator then
		return nil
	end
	local H = Zeta.HeldCard
	-- the arm comes up using Roblox's standard "point" emote (the joints are animation-driven, so we can't just rotate them)
	local anim = Instance.new("Animation")
	anim.AnimationId = Zeta.Anim.Point
	local armTrack = animator:LoadAnimation(anim)
	armTrack.Priority = Enum.AnimationPriority.Action
	armTrack.Looped = true
	armTrack:Play(0.2)
	local card = Instance.new("Part")
	card.Name = "ZetaIdCard"
	card.Size = H.Size
	card.Color = Color3.fromRGB(12, 22, 42)
	card.Material = Enum.Material.SmoothPlastic
	card.CanCollide = false
	card.CanQuery = false
	card.CanTouch = false
	card.Massless = true
	card.CFrame = hand.CFrame * H.Offset
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(320, 200)
	gui.Parent = card
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(12, 22, 42)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local band = Instance.new("Frame")
	band.Size = UDim2.fromScale(1, 0.26)
	band.BackgroundColor3 = Color3.fromRGB(70, 225, 255)
	band.BorderSizePixel = 0
	band.Parent = bg
	local function text(t: string, pos: UDim2, size: UDim2, color: Color3, font: Enum.Font, parent: Instance)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = pos
		l.Size = size
		l.Text = t
		l.TextColor3 = color
		l.Font = font
		l.TextScaled = true
		l.Parent = parent
	end
	text("\u{03B6}  ZETA LABS", UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.9, 0.22), Color3.fromRGB(12, 22, 42), Enum.Font.ArialBold, band)
	text(string.upper(info.Name), UDim2.fromScale(0.06, 0.38), UDim2.fromScale(0.88, 0.22), Color3.new(1, 1, 1), Enum.Font.GothamBold, bg)
	text("LEVEL " .. info.Level .. "  " .. info.Clearance, UDim2.fromScale(0.06, 0.64), UDim2.fromScale(0.88, 0.15), Color3.fromRGB(70, 225, 255), Enum.Font.GothamMedium, bg)
	text(info.Number, UDim2.fromScale(0.06, 0.82), UDim2.fromScale(0.5, 0.12), Color3.fromRGB(190, 205, 225), Enum.Font.Code, bg)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = card
	weld.Parent = card
	card.Parent = char
	return function()
		armTrack:Stop(0.25)
		card:Destroy()
	end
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
	if waveTrack then
		waveTrack:Play()
	end
	say(guard, if first then C.IssueLine else C.AskLine)
	local putAway = pullOutId(player, payload)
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
	task.wait(C.SpeechSeconds * 0.6)
	if putAway then
		putAway()
	end
	task.wait(C.SpeechSeconds * 0.4)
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
	task.spawn(function()
		local guard = guardModel()
		while not guard do
			task.wait(1)
			guard = guardModel()
		end
		local hum = (guard :: Model):FindFirstChildOfClass("Humanoid")
		if hum then
			local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
			local function track(id: string, looped: boolean): AnimationTrack
				local a = Instance.new("Animation")
				a.AnimationId = id
				local t = animator:LoadAnimation(a)
				t.Looped = looped
				return t
			end
			idleTrack = track(Zeta.Anim.Idle, true)
			waveTrack = track(Zeta.Anim.Wave, false)
			if idleTrack then
				idleTrack:Play()
			end
		end
	end)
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
