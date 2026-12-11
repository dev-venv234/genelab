--!strict
-- Music per area (Stage H): the Grand Hall, your lab, the arena, and one track per biome. Tracks crossfade;
-- they ride the Ambient sound group, so the Settings "ambient sound" toggle mutes them too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Balance = require(Config:WaitForChild("Balance"))
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))

local MusicController = {}
local localPlayer = Players.LocalPlayer
local M = Balance.Music

local sounds: { [string]: Sound } = {}
local current = ""

local function areaFor(p: Vector3): string
	if p.X > 4000 then
		return "lab"
	end
	local biome = Biomes.BiomeAt(p)
	if biome then
		return biome.Id
	end
	local a = M.ArenaBox
	if p.X > a.Min.X and p.X < a.Max.X and p.Y > a.Min.Y and p.Y < a.Max.Y and p.Z > a.Min.Z and p.Z < a.Max.Z then
		return "arena"
	end
	return "hub"
end

local function soundFor(area: string): Sound?
	local id = (M.Tracks :: any)[area]
	if not id then
		return nil
	end
	local s = sounds[area]
	if not s then
		s = Instance.new("Sound")
		s.Name = "Music_" .. area
		s.SoundId = id
		s.Looped = true
		s.Volume = 0
		s.SoundGroup = SoundService:FindFirstChild(Graphics.AmbientSoundGroup) :: SoundGroup?
		s.Parent = SoundService
		sounds[area] = s
	end
	return s
end

local function fadeTo(s: Sound, volume: number)
	if volume > 0 and not s.IsPlaying then
		s:Play()
	end
	local t = TweenService:Create(s, TweenInfo.new(M.FadeSeconds), { Volume = volume })
	t:Play()
	if volume == 0 then
		t.Completed:Once(function()
			if s.Volume == 0 then
				s:Pause()
			end
		end)
	end
end

function MusicController:Init() end

function MusicController:Start()
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < M.CheckSeconds then
			return
		end
		elapsed = 0
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local area = areaFor(root.Position)
		if area ~= current then
			local old = sounds[current]
			if old then
				fadeTo(old, 0)
			end
			current = area
			local s = soundFor(area)
			if s then
				fadeTo(s, M.Volume)
			end
		end
	end)
end

return MusicController
