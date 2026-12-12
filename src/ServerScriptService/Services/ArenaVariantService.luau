--!strict
-- Arena floor variants (Arena Expansion, stage 4). The hall stadium's floor rotates through the layouts in
-- Balance.Arena.Variants, one per match:  Classic, Pillar Pit, Vent Floor, and four biome floors (a biome floor is only
-- offered if one of the fighters has unlocked that biome). Only the Vent Floor affects the fight: its vents erupt on
-- a timer, after a visible warning, and hurt BOTH fighters equally. Everything else is cosmetic.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local DataService = require(script.Parent.DataService)
local BattleService = require(script.Parent.BattleService)

local ArenaVariantService = {}

local V = Balance.Arena.Variants
local rng = Random.new()

type Active = {
	MatchId: number,
	Variant: string,
	Folder: Folder,
	FightOn: boolean,
	Original: { [string]: { Color: Color3, Material: Enum.Material } },
}

local active: Active? = nil
local nextIndex = 1
local forced: string? = nil

local function liveFolder(): Instance?
	return workspace:FindFirstChild("ArenaLive")
end

local function arenaModel(): Model?
	local hall = workspace:FindFirstChild("Hall")
	local stadium = hall and hall:FindFirstChild("Stadium")
	return stadium and stadium:FindFirstChild("Arena") :: Model?
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, props: { [string]: any }?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

------------------------------------------------------------------------
-- Choosing a variant
------------------------------------------------------------------------

local function eligible(id: string, snapshot: any): boolean
	local def = (V.Defs :: any)[id]
	if not def then
		return false
	end
	if not def.Biome then
		return true
	end
	for _, f in snapshot.Fighters do
		local player = if f.UserId ~= 0 then Players:GetPlayerByUserId(f.UserId) else nil
		local profile = if player then DataService:Get(player) else nil
		if profile and profile.UnlockedBiomes[def.Biome] == true then
			return true
		end
	end
	return false
end

local function choose(snapshot: any): string
	if forced and (V.Defs :: any)[forced] then
		local id = forced :: string
		forced = nil
		return id
	end
	local order = V.Order
	for _ = 1, #order do
		local id = order[nextIndex]
		nextIndex = nextIndex % #order + 1
		if eligible(id, snapshot) then
			return id
		end
	end
	return "flat"
end

------------------------------------------------------------------------
-- Building / clearing
------------------------------------------------------------------------

local function clear()
	local a = active
	if not a then
		return
	end
	active = nil
	local arena = arenaModel()
	if arena then
		for name, o in a.Original do
			local p = arena:FindFirstChild(name) :: BasePart?
			if p then
				p.Color = o.Color
				p.Material = o.Material
			end
		end
	end
	a.Folder:Destroy()
	local live = liveFolder()
	if live then
		live:SetAttribute("Stadium_Variant", "")
	end
end

local function recolor(a: Active, def: any)
	local arena = arenaModel()
	if not arena or not def.FloorColor then
		return
	end
	for _, name in { "Floor", "CenterDisc", "CenterRing" } do
		local p = arena:FindFirstChild(name) :: BasePart?
		if p then
			a.Original[name] = { Color = p.Color, Material = p.Material }
			if name == "Floor" then
				p.Color = def.FloorColor
				p.Material = def.Material
			else
				p.Color = def.Accent
			end
		end
	end
end

local function origin(snapshot: any): Vector3
	return snapshot.Origin
end

local function buildPillars(a: Active, o: Vector3)
	local cfg = V.Pillars
	for i = 0, cfg.Count - 1 do
		local ang = i / cfg.Count * math.pi * 2
		local pos = o + Vector3.new(math.cos(ang) * cfg.Ring, cfg.Height / 2, math.sin(ang) * cfg.Ring)
		local pillar = part(a.Folder, "Pillar", Vector3.new(cfg.Height, cfg.Radius * 2, cfg.Radius * 2), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(96, 104, 120), Enum.Material.Concrete, { CanCollide = true, CanQuery = true, Shape = Enum.PartType.Cylinder })
		part(a.Folder, "PillarGlow", Vector3.new(0.6, cfg.Radius * 2 + 0.6, cfg.Radius * 2 + 0.6), CFrame.new(o + Vector3.new(math.cos(ang) * cfg.Ring, 0.5, math.sin(ang) * cfg.Ring)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(70, 220, 255), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
		local top = part(a.Folder, "PillarCap", Vector3.new(0.6, cfg.Radius * 2 + 1, cfg.Radius * 2 + 1), CFrame.new(pos + Vector3.new(0, cfg.Height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(70, 220, 255), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
		_ = pillar
		_ = top
	end
end

local function ventPositions(o: Vector3): { Vector3 }
	local out = {}
	for i = 0, V.Vents.Count - 1 do
		local ang = (i + 0.5) / V.Vents.Count * math.pi * 2
		table.insert(out, o + Vector3.new(math.cos(ang) * V.Vents.Ring, 0, math.sin(ang) * V.Vents.Ring))
	end
	return out
end

local function runVent(a: Active, pos: Vector3)
	local cfg = V.Vents
	local grate = part(a.Folder, "VentGrate", Vector3.new(0.4, cfg.Radius * 1.6, cfg.Radius * 1.6), CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(40, 30, 30), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	local glow = part(a.Folder, "VentGlow", Vector3.new(0.3, cfg.Radius * 1.3, cfg.Radius * 1.3), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(255, 130, 50), Enum.Material.Neon, { Transparency = 0.85, Shape = Enum.PartType.Cylinder })
	local flame = Instance.new("ParticleEmitter")
	flame.Enabled = false
	flame.Rate = 80
	flame.Lifetime = NumberRange.new(0.5, 0.9)
	flame.Speed = NumberRange.new(26, 38)
	flame.EmissionDirection = Enum.NormalId.Right
	flame.SpreadAngle = Vector2.new(10, 10)
	flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 0.5) })
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 70, 30))
	flame.LightEmission = 1
	flame.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	flame.Parent = glow
	task.spawn(function()
		task.wait(rng:NextNumber(0, cfg.CycleMax)) -- stagger the vents
		while active == a and grate.Parent do
			task.wait(rng:NextNumber(cfg.CycleMin, cfg.CycleMax))
			if active ~= a then
				break
			end
			if a.FightOn then
				-- warning: the vent glows and flickers before it erupts
				for k = 1, 4 do
					glow.Transparency = if k % 2 == 1 then 0.2 else 0.6
					task.wait(cfg.WarnSeconds / 4)
				end
				if active ~= a then
					break
				end
				glow.Transparency = 0
				flame.Enabled = true
				if a.FightOn then
					local hurt = BattleService:HazardDamage(a.MatchId, pos, cfg.Radius, cfg.Damage)
					a.Folder:SetAttribute("Bursts", ((a.Folder:GetAttribute("Bursts") :: number?) or 0) + 1)
					a.Folder:SetAttribute("FightersHurt", ((a.Folder:GetAttribute("FightersHurt") :: number?) or 0) + hurt)
				end
				task.wait(cfg.BurstSeconds)
				flame.Enabled = false
				glow.Transparency = 0.85
			end
		end
	end)
end

local function buildAccents(a: Active, o: Vector3, id: string, def: any)
	local accent: Color3 = def.Accent
	for i = 1, V.AccentParts do
		local ang = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(6, 54)
		local pos = o + Vector3.new(math.cos(ang) * r, 0.12, math.sin(ang) * r)
		if math.abs(pos.X - o.X) < 6 and math.abs(math.abs(pos.Z - o.Z) - 25) < 6 then
			continue -- keep the creature spawn spots clear
		end
		if id == "tundra" then
			part(a.Folder, "IceShard", Vector3.new(rng:NextNumber(2, 5), 0.2, rng:NextNumber(2, 5)), CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), accent, Enum.Material.Glass, { Transparency = 0.35 })
		elseif id == "volcanic" then
			part(a.Folder, "LavaCrack", Vector3.new(rng:NextNumber(0.4, 0.8), 0.15, rng:NextNumber(6, 14)), CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), accent, Enum.Material.Neon)
		elseif id == "ocean" then
			local ring = part(a.Folder, "Ripple", Vector3.new(0.12, rng:NextNumber(4, 9), rng:NextNumber(4, 9)), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), accent, Enum.Material.Neon, { Transparency = 0.7, Shape = Enum.PartType.Cylinder })
			_ = ring
		else
			part(a.Folder, "ToxicPuddle", Vector3.new(0.12, rng:NextNumber(3, 6), rng:NextNumber(3, 6)), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), accent, Enum.Material.Neon, { Transparency = 0.45, Shape = Enum.PartType.Cylinder })
		end
	end
end

local function apply(snapshot: any, id: string)
	clear()
	local stadium = workspace.Hall.Stadium
	local folder = Instance.new("Folder")
	folder.Name = "ArenaVariant"
	folder.Parent = stadium
	local a: Active = { MatchId = snapshot.Id, Variant = id, Folder = folder, FightOn = false, Original = {} }
	active = a
	local def = (V.Defs :: any)[id]
	local o = origin(snapshot)
	if id == "pillars" then
		buildPillars(a, o)
	elseif id == "hazard" then
		for _, pos in ventPositions(o) do
			runVent(a, pos)
		end
	elseif def.Biome then
		recolor(a, def)
		buildAccents(a, o, id, def)
	end
	local live = liveFolder()
	if live then
		live:SetAttribute("Stadium_Variant", def.Name)
	end
end

-- Debug (Studio): /gl arenavariant <id> forces the next stadium match's layout.
function ArenaVariantService:DebugForce(id: string): boolean
	if (V.Defs :: any)[id] then
		forced = id
		return true
	end
	return false
end

function ArenaVariantService:Init() end

function ArenaVariantService:Start()
	BattleService.MatchStarted:Connect(function(snapshot: any)
		if not snapshot.InStadium then
			return
		end
		local ok, err = pcall(apply, snapshot, choose(snapshot))
		if not ok then
			warn("[ArenaVariantService] " .. tostring(err))
		end
	end)
	BattleService.MatchFightBegan:Connect(function(snapshot: any)
		if active and active.MatchId == snapshot.Id then
			active.FightOn = true
		end
	end)
	BattleService.MatchEnded:Connect(function(snapshot: any)
		local a = active
		if a and a.MatchId == snapshot.Id then
			a.FightOn = false -- vents stop immediately
			task.delay(V.CleanupSeconds, function()
				if active == a then
					clear()
				end
			end)
		end
	end)
end

return ArenaVariantService
