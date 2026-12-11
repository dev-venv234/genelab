--!strict
-- Graphics quality settings (Stage A). GraphicsController (client only) applies these.
-- Phone = the best look that still holds 30+ FPS on a mid-range phone. PC = highest quality.
-- NOTHING here may affect gameplay: it only touches lighting effects, decoration tagged with
-- the tags below, decorative lights, particles and reflections.
--
-- Engine limit: Lighting.Technology is one setting for the whole place and scripts can't change it.
-- The place uses Future for everyone; Phone mode saves performance through everything else.
local Graphics = {}

Graphics.Modes = { "Phone", "PC" }

-- How the default is picked on join (the player can switch in Settings; the choice is saved).
Graphics.AutoDetect = {
	PhoneIfTouchWithoutKeyboard = true,
	PhoneIfQualityLevelAtOrBelow = 4, -- the player's Roblox graphics slider (1-10). "Automatic" doesn't count.
}

-- Each mode's defaults. The four toggles (Shadows, Particles, PostProcessing, AmbientSound)
-- can be overridden per player; switching mode resets them to that mode's defaults.
Graphics.Profiles = {
	Phone = {
		Shadows = true, -- sun shadows
		Particles = "Low",
		PostProcessing = true,
		AmbientSound = true,
		LightShadows = false, -- point/spot/surface lights cast shadows
		Bloom = true,
		SunRays = false,
		DepthOfField = false,
		BloomScale = 0.6, -- multiplies each area preset's bloom intensity
		AtmosphereDensityScale = 0.7,
		AtmosphereHazeScale = 0.5,
		DetailHighDistance = 60, -- DetailHigh-tagged decoration hides beyond this many studs
		DetailMedDistance = 150,
		FoliageFraction = 0.4, -- share of FoliageExtra-tagged plants shown
		MaxActiveLights = 12, -- only the nearest decorative lights stay on
		Reflections = false,
	},
	PC = {
		Shadows = true,
		Particles = "High",
		PostProcessing = true,
		AmbientSound = true,
		LightShadows = true,
		Bloom = true,
		SunRays = true,
		DepthOfField = true,
		BloomScale = 1,
		AtmosphereDensityScale = 1,
		AtmosphereHazeScale = 1,
		DetailHighDistance = math.huge,
		DetailMedDistance = math.huge,
		FoliageFraction = 1,
		MaxActiveLights = math.huge,
		Reflections = true,
	},
}

Graphics.ParticleRate = { Low = 0.35, High = 1 } -- multiplies every emitter's rate and burst size

Graphics.DepthOfField = { FarIntensity = 0.12, FocusDistance = 45, InFocusRadius = 70, NearIntensity = 0 }

Graphics.Reflections = {
	WaterReflectance = 1, -- terrain water
	GlassReflectance = 0.2, -- parts tagged Reflective
}

-- CollectionService tags. Only decoration gets these (never doors, stations, pads or anything
-- you touch). The controller also refuses to hide anything collidable or with a prompt.
Graphics.Tags = {
	DetailHigh = "DetailHigh", -- small detail (seams, moss, cracks)
	DetailMed = "DetailMed", -- medium decoration (canopy, light shafts)
	FoliageExtra = "FoliageExtra", -- extra plants thinned on Phone
	LightDecor = "LightDecor", -- decorative lights (culled to the nearest N on Phone)
	Reflective = "Reflective", -- glass / polished surfaces that reflect on PC
}

Graphics.CullIntervalSeconds = 0.4 -- how often distance culling re-checks
Graphics.CullBatchSize = 400 -- tagged items processed per frame (spreads the work out)

-- Place-level streaming (set in Studio, recorded here so the numbers live in config).
Graphics.Streaming = {
	TargetRadius = 512,
	MinRadius = 96,
}

Graphics.AmbientSoundGroup = "Ambient" -- SoundService group every ambient loop plays through
Graphics.SettingsSendDelay = 0.6 -- seconds of no changes before the client saves settings

return Graphics
