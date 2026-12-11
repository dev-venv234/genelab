--!strict
-- Footsteps change with the surface you're standing on (Stage H): snow/ice, dust/sand/ash/basalt,
-- hard floors (concrete, tile, asphalt) and metal. Reuses Roblox's own "Running" sound on your character;
-- unknown surfaces keep the default sound. Mud currently shares the dust sound (no clean free mud loop found).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))

local FootstepController = {}
local localPlayer = Players.LocalPlayer
local F = Balance.Footsteps

local defaultIds: { [Sound]: string } = {}

function FootstepController:Init() end

function FootstepController:Start()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < F.CheckSeconds then
			return
		end
		elapsed = 0
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local running = root and root:FindFirstChild("Running") :: Sound?
		if not humanoid or not running then
			return
		end
		if not defaultIds[running] then
			defaultIds[running] = running.SoundId
		end
		local kind = (F.Surfaces :: any)[humanoid.FloorMaterial.Name]
		local id = if kind then (F :: any)[kind] else defaultIds[running]
		if running.SoundId ~= id then
			running.SoundId = id
			running.Volume = if kind then F.Volume else 0.65
		end
	end)
end

return FootstepController
