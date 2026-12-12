--!strict
-- ZETA scooters. Walk up to a scooter dock and press the prompt to take one; the server sets your speed, puts the scooter
-- under your feet and plays a standing pose. You get off with the on-screen button / X, by returning it at a dock, or
-- automatically when you do something a scooter doesn't belong in (queue, fight, spectate, leave the lab, die).
-- Pure transport: it never touches creatures, genes or battles, and the speed is set by the server.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Zeta = require(Shared.Config.Zeta)
local ScooterModel = require(Shared.ScooterModel)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local BattleService = require(script.Parent.BattleService)

local ScooterService = {}

local S = Zeta.Scooter

type Ride = {
	Model: Model,
	Speed: number,
	Hip: number,
	JumpPower: number,
	JumpHeight: number,
	Track: AnimationTrack?,
	Humanoid: Humanoid,
}

local rides: { [Player]: Ride } = {}
local lastTake: { [Player]: number } = {}

local function blockedReason(player: Player): string?
	if BattleService:IsBusy(player) or BattleService:IsInMatch(player) then
		return S.Blocked.Busy
	end
	local wild = player:GetAttribute("WildBiome")
	if (type(wild) == "string" and wild ~= "") or player:GetAttribute("WildZone") ~= nil and player:GetAttribute("WildZone") ~= "" then
		return S.Blocked.Wild
	end
	if player:GetAttribute("Spectating") ~= nil and player:GetAttribute("Spectating") ~= false then
		return S.Blocked.Spectating
	end
	if player:GetAttribute("ControllingCreature") == true then
		return S.Blocked.Controlling
	end
	return nil
end

local function dismount(player: Player, message: string?)
	local ride = rides[player]
	if not ride then
		return
	end
	rides[player] = nil
	player:SetAttribute("OnScooter", nil)
	if ride.Track then
		ride.Track:Stop(0.2)
	end
	if ride.Model.Parent then
		ride.Model:Destroy()
	end
	local hum = ride.Humanoid
	if hum.Parent then
		hum.WalkSpeed = ride.Speed
		hum.HipHeight = ride.Hip
		if hum.UseJumpPower then
			hum.JumpPower = ride.JumpPower
		else
			hum.JumpHeight = ride.JumpHeight
		end
	end
	if message and player.Parent then
		RemoteService:Notify(player, message, "info")
	end
end

local function mount(player: Player)
	if rides[player] then
		return
	end
	if os.clock() - (lastTake[player] or -10) < S.TakeCooldown then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or hum.Health <= 0 then
		return
	end
	local reason = blockedReason(player)
	if reason then
		RemoteService:Notify(player, reason, "info")
		return
	end
	lastTake[player] = os.clock()
	local ride: Ride = {
		Model = nil :: any,
		Speed = hum.WalkSpeed,
		Hip = hum.HipHeight,
		JumpPower = hum.JumpPower,
		JumpHeight = hum.JumpHeight,
		Track = nil,
		Humanoid = hum,
	}
	-- the scooter sits under the feet, lifted by HipBoost so the character stands ON the deck
	hum.HipHeight = ride.Hip + S.HipBoost
	local toFloor = hum.HipHeight + root.Size.Y / 2
	local cf = root.CFrame * CFrame.new(0, -toFloor + ScooterModel.DeckThickness / 2 + 0.02, 0)
	local model = ScooterModel.new(cf)
	local deck = model.PrimaryPart :: BasePart
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = deck
	weld.Parent = deck
	model.Parent = char
	ride.Model = model
	hum.WalkSpeed = S.Speed
	if hum.UseJumpPower then
		hum.JumpPower = 20
	else
		hum.JumpHeight = S.JumpHeight
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		local anim = Instance.new("Animation")
		anim.AnimationId = S.RideAnimation
		local track = animator:LoadAnimation(anim)
		track.Priority = Enum.AnimationPriority.Action4
		track.Looped = true
		track:Play(0.2)
		ride.Track = track
	end
	rides[player] = ride
	player:SetAttribute("OnScooter", true)
	hum.Died:Once(function()
		dismount(player, nil)
	end)
end

local function watchDock(pad: Instance)
	local prompt = pad:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt and not prompt:GetAttribute("ScooterHooked") then
		prompt:SetAttribute("ScooterHooked", true)
		prompt.Triggered:Connect(function(player: Player)
			if rides[player] then
				dismount(player, "Scooter returned.")
			else
				mount(player)
			end
		end)
	end
end

function ScooterService:Init()
	RemoteService:OnInvoke(RemoteNames.Functions.ScooterDismount, function(player: Player)
		if not rides[player] then
			return false, "Not riding."
		end
		dismount(player, nil)
		return true, "Parked."
	end)
end

function ScooterService:Start()
	for _, pad in CollectionService:GetTagged("ScooterDock") do
		watchDock(pad)
	end
	CollectionService:GetInstanceAddedSignal("ScooterDock"):Connect(watchDock)
	Players.PlayerRemoving:Connect(function(p)
		dismount(p, nil)
		lastTake[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(S.CheckSeconds)
			for player, ride in rides do
				if not player.Parent or not ride.Humanoid.Parent or not ride.Model.Parent then
					dismount(player, nil)
				else
					local reason = blockedReason(player)
					if reason then
						dismount(player, reason)
					end
				end
			end
		end
	end)
end

function ScooterService:DebugReason(player: Player): string
	return tostring(blockedReason(player)) .. " | busy=" .. tostring(BattleService:IsBusy(player)) .. " inMatch=" .. tostring(BattleService:IsInMatch(player)) .. " riding=" .. tostring(rides[player] ~= nil)
end

-- Debug (Studio): /gl scooter  -- give / take a scooter without walking to a dock
function ScooterService:DebugToggle(player: Player): string
	if rides[player] then
		dismount(player, nil)
		return "Scooter parked"
	end
	lastTake[player] = nil
	mount(player)
	return if rides[player] then "Riding" else "Could not mount (see notification)"
end

return ScooterService
