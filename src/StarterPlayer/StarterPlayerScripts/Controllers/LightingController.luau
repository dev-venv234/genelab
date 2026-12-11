--!strict
-- Smoothly blends lighting presets (Balance.Lighting) as you move between areas:
-- Hub (the hall + stadium), Lab (your private lab), Wild (the jungle), and Breach (alarm,
-- overrides Hub while a containment breach is active or the alarm is still sounding).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))
local Biomes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Biomes"))
local GraphicsController = require(script.Parent:WaitForChild("GraphicsController"))

local LightingController = {}
local localPlayer = Players.LocalPlayer
local L = Balance.Lighting

local current = ""
local atmosphere: Atmosphere
local color: ColorCorrectionEffect
local bloom: BloomEffect
local sunRays: SunRaysEffect

local function ensure(className: string, name: string): any
	local e = Lighting:FindFirstChild(name)
	if not e then
		e = Instance.new(className)
		e.Name = name
		e.Parent = Lighting
	end
	return e
end

local function areaFor(p: Vector3): string
	if p.X > 4000 then
		return "Lab"
	end
	if Biomes.Contains(Biomes.Toxic, p) then
		return if workspace:GetAttribute("ToxicWeather") == "Smog" then "ToxicSmog" else "Toxic"
	end
	if Biomes.Contains(Biomes.Ocean, p) then
		return if p.Z < 2750 then "OceanDeep" else "Ocean"
	end
	if Biomes.Contains(Biomes.Volcanic, p) then
		return if workspace:GetAttribute("VolcanicWeather") == "Ashstorm" then "VolcanicAsh" else "Volcanic"
	end
	local tundra = Biomes.Tundra
	if Biomes.Contains(tundra, p) then
		return if workspace:GetAttribute("TundraWeather") == "Blizzard" then "TundraBlizzard" else "Tundra"
	end
	local jungle = Biomes.Jungle
	if Biomes.Contains(jungle, p) then
		if workspace:GetAttribute("JungleWeather") == "Rain" then
			return "WildRain"
		end
		return if p.Z < jungle.Cliff.Z then "WildDeep" else "Wild"
	end
	return "Hub"
end

local function apply(name: string)
	local preset = (L.Presets :: any)[name]
	if not preset then
		return
	end
	current = name
	local info = TweenInfo.new(L.BlendSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(Lighting, info, {
		Ambient = preset.Ambient,
		OutdoorAmbient = preset.OutdoorAmbient,
		Brightness = preset.Brightness,
		ExposureCompensation = preset.ExposureCompensation,
	}):Play()
	-- Phone mode thins the haze and softens bloom (Config/Graphics).
	local densityScale, hazeScale = GraphicsController:AtmosphereScale()
	local atmo = table.clone(preset.Atmosphere)
	atmo.Density *= densityScale
	atmo.Haze *= hazeScale
	local bloomGoal = table.clone(preset.Bloom)
	bloomGoal.Intensity *= GraphicsController:BloomScale()
	TweenService:Create(atmosphere, info, atmo):Play()
	TweenService:Create(color, info, preset.Color):Play()
	TweenService:Create(bloom, info, bloomGoal):Play()
	TweenService:Create(sunRays, info, preset.SunRays):Play()
end

function LightingController:Init()
	atmosphere = ensure("Atmosphere", "Atmosphere")
	color = ensure("ColorCorrectionEffect", "ColorCorrection")
	bloom = ensure("BloomEffect", "Bloom")
	sunRays = ensure("SunRaysEffect", "SunRays")
end

function LightingController:Start()
	GraphicsController.Changed:Connect(function()
		if current ~= "" then
			apply(current)
		end
	end)
	local elapsed = 1
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.3 then
			elapsed = 0
			local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local area = areaFor(root.Position)
				local breach = workspace:GetAttribute("BreachState")
				if area == "Hub" and (breach == "Active" or breach == "Alarm") then
					area = "Breach"
				end
				if area ~= current then
					apply(area)
				end
			end
		end
		-- Breach alarm: pulse the red tint like rotating warning lights.
		if current == "Breach" then
			local wave = (math.sin(os.clock() * 5) + 1) / 2
			color.TintColor = Color3.new(1, 0.55 + 0.3 * wave, 0.55 + 0.3 * wave)
		end
	end)
end

return LightingController
