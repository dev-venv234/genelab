--!strict
-- The main hall: lab door assignment, name signs, status lights, door / transit pad /
-- airlock / exit triggers, PPE, and moving players (and their creature) between hall and lab.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)
local BattleService = require(script.Parent.BattleService)
local LabService = require(script.Parent.LabService)
local Ppe = require(ServerScriptService:WaitForChild("Modules"):WaitForChild("Ppe"))
local Airlock = require(ServerScriptService:WaitForChild("Modules"):WaitForChild("Airlock"))

local HallService = {}

type Door = {
	Index: number,
	Model: Model,
	Owner: Player?,
	Light: BasePart,
	Sign: TextLabel,
	Trigger: BasePart,
	Usable: boolean, -- false when Index > LabDoorCount (shows SEALED)
}

local hall: Model
local doors: { Door } = {}
local doorOf: { [Player]: Door } = {}
local lastTouch: { [Player]: number } = {}
local mutationUntil: { [Player]: number } = {}

local LIGHTS = {
	Idle = Color3.fromRGB(60, 230, 100),
	Incubating = Color3.fromRGB(240, 50, 50),
	Mutation = Color3.fromRGB(175, 80, 255),
	Off = Color3.fromRGB(40, 40, 45),
}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

-- Per-player debounce for all touch triggers.
local function ready(player: Player): boolean
	local now = os.clock()
	if now - (lastTouch[player] or -math.huge) < Balance.Hall.TouchCooldown then
		return false
	end
	lastTouch[player] = now
	return true
end

local function moveCharacter(player: Player, cf: CFrame)
	local character = player.Character
	if character then
		character:PivotTo(cf + Vector3.new(0, 3, 0))
	end
end

local function updateDoor(door: Door)
	local status: string
	local owner = door.Owner
	if not door.Usable then
		status = "Sealed"
		door.Sign.Text = "SEALED"
	elseif not owner then
		status = "Vacant"
		door.Sign.Text = "VACANT"
	else
		local profile = DataService:Get(owner)
		local level = if profile then profile.LabLevel else 1
		door.Sign.Text = string.upper(owner.DisplayName) .. "'S LAB · LVL " .. tostring(level)
		if os.clock() < (mutationUntil[owner] or 0) then
			status = "Mutation"
		elseif LabService:IsIncubating(owner) then
			status = "Incubating"
		else
			status = "Idle"
		end
	end
	local color = (LIGHTS :: any)[status] or LIGHTS.Off
	door.Light.Color = color
	door.Light.Material = if color == LIGHTS.Off then Enum.Material.SmoothPlastic else Enum.Material.Neon
	door.Sign.TextColor3 = if owner then Color3.new(1, 1, 1) else Color3.fromRGB(150, 150, 160)
	door.Model:SetAttribute("Status", status) -- clients pulse "Mutation"
	door.Model:SetAttribute("OwnerUserId", if owner then owner.UserId else 0)
end

local function assignDoor(player: Player)
	if doorOf[player] then
		return
	end
	for _, door in doors do
		if door.Usable and not door.Owner then
			door.Owner = player
			doorOf[player] = door
			updateDoor(door)
			return
		end
	end
	-- No door left: this player uses the LAB TRANSIT pads.
end

local function freeDoor(player: Player)
	local door = doorOf[player]
	if door then
		doorOf[player] = nil
		door.Owner = nil
		updateDoor(door)
	end
end

-- Where a player lands in the hall when leaving their lab: outside their door, or at the pads.
local function hallReturnCFrame(player: Player): CFrame
	local door = doorOf[player]
	if door then
		local t = door.Trigger.Position
		local inward = if t.X < 0 then Vector3.new(1, 0, 0) else Vector3.new(-1, 0, 0)
		-- Doors sit on the ground floor or a catwalk (levels every Balance.Hall.LevelHeight studs).
		local step = Balance.Hall.LevelHeight or 30
		local floorY = math.floor((t.Y - door.Trigger.Size.Y / 2 + 1) / step) * step
		local spot = Vector3.new(t.X, floorY, t.Z) + inward * 10
		return CFrame.lookAt(spot, spot + inward)
	end
	local pads = hall:FindFirstChild("TransitPads")
	local pad = pads and pads:FindFirstChild("Pad1") :: BasePart?
	local base = if pad then Vector3.new(pad.Position.X, 0, pad.Position.Z + 10) else Vector3.new(0, 0, 110)
	return CFrame.lookAt(base, base + Vector3.new(0, 0, -1))
end

------------------------------------------------------------------------
-- Moving between hall and lab
------------------------------------------------------------------------

function HallService:SendToLab(player: Player): boolean
	if BattleService:IsInMatch(player) then
		return false -- watching your own fight from the balcony
	end
	local arrival, creatureArrival = LabService:GetArrival(player)
	if not arrival or not creatureArrival then
		RemoteService:Notify(player, "Your lab is still being prepared...", "info")
		return false
	end
	moveCharacter(player, arrival)
	CreatureService:TeleportTo(player, creatureArrival)
	return true
end

function HallService:SendToHall(player: Player)
	local cf = hallReturnCFrame(player)
	moveCharacter(player, cf)
	local creatureSpot = cf.Position + cf.RightVector * 7
	CreatureService:TeleportTo(player, CFrame.lookAt(creatureSpot, creatureSpot + cf.LookVector))
	Ppe.Unequip(player)
end

function HallService:GetDoorIndex(player: Player): number?
	local door = doorOf[player]
	return if door then door.Index else nil
end

------------------------------------------------------------------------
-- Triggers
------------------------------------------------------------------------

local function onDoorTouched(door: Door, hit: BasePart)
	local player = playerFromHit(hit)
	if not player or not ready(player) then
		return
	end
	if door.Owner == player then
		door.Model:SetAttribute("OpenPulse", ((door.Model:GetAttribute("OpenPulse") :: number?) or 0) + 1) -- clients slide + hiss
		task.wait(Balance.Hall.DoorOpenDelay or 0.35)
		HallService:SendToLab(player)
	elseif door.Owner then
		RemoteService:Notify(player, "This lab belongs to " .. door.Owner.DisplayName .. ".", "info")
	elseif not door.Usable then
		RemoteService:Notify(player, "This lab is sealed.", "info")
	else
		RemoteService:Notify(player, "This lab is vacant.", "info")
	end
end

local function onPadTouched(hit: BasePart)
	local player = playerFromHit(hit)
	if player and ready(player) then
		HallService:SendToLab(player)
	end
end

-- Wire the airlock + exit of a freshly created private lab.
local function wireLab(lab: Instance)
	local ownerId = lab:GetAttribute("OwnerUserId")
	local exit = lab:WaitForChild("Exit", 5)
	-- Two-door decontamination airlock (suit on going in, off coming out).
	Airlock.Wire(lab :: Model, ownerId :: number, function(player: Player, text: string)
		RemoteService:Notify(player, text, "info")
	end)
	if exit then
		local trigger = exit:FindFirstChild("Trigger") :: BasePart?
		if trigger then
			trigger.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player and player.UserId == ownerId and ready(player) then
					HallService:SendToHall(player)
				end
			end)
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function HallService:Init()
	hall = workspace:WaitForChild("Hall") :: Model
	local list = {}
	for _, m in hall:WaitForChild("Doors"):GetChildren() do
		if m:IsA("Model") then
			table.insert(list, m)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("DoorIndex") :: number) < (b:GetAttribute("DoorIndex") :: number)
	end)
	for _, m in list do
		local index = m:GetAttribute("DoorIndex") :: number
		local sign = m:FindFirstChild("Sign") :: BasePart
		local door: Door = {
			Index = index,
			Model = m,
			Owner = nil,
			Light = m:FindFirstChild("StatusLight") :: BasePart,
			Sign = (sign:FindFirstChild("NameSign") :: SurfaceGui):FindFirstChild("Text") :: TextLabel,
			Trigger = m:FindFirstChild("Trigger") :: BasePart,
			Usable = index <= Balance.Hall.LabDoorCount,
		}
		table.insert(doors, door)
		updateDoor(door)
	end
end

function HallService:Start()
	for _, door in doors do
		door.Trigger.Touched:Connect(function(hit)
			onDoorTouched(door, hit)
		end)
	end
	for _, d in hall:WaitForChild("TransitPads"):GetChildren() do
		if d:IsA("BasePart") and d:GetAttribute("TransitPad") then
			d.Touched:Connect(onPadTouched)
		end
	end

	local labsFolder = workspace:WaitForChild("Labs")
	labsFolder.ChildAdded:Connect(function(lab)
		task.spawn(wireLab, lab)
	end)
	for _, lab in labsFolder:GetChildren() do
		task.spawn(wireLab, lab)
	end

	Players.PlayerAdded:Connect(assignDoor)
	for _, player in Players:GetPlayers() do
		assignDoor(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		freeDoor(player)
		lastTouch[player] = nil
		mutationUntil[player] = nil
		Ppe.Forget(player)
	end)

	-- Saved active creature comes out next to the hall spawn.
	DataService.PlayerLoaded:Connect(function(player: Player)
		local record = DataService:GetActiveCreature(player)
		if record and record.RestUntil and record.RestUntil > os.time() then
			-- Still resting from a knockout: finish the rest in the lab incubator.
			task.spawn(function()
				LabService:StartRecovery(player, record.RestUntil - os.time())
			end)
		elseif record then
			record.RestUntil = nil
			local point = hall:FindFirstChild("CreatureSpawnPoint") :: BasePart?
			local pos = if point then Vector3.new(point.Position.X, 0, point.Position.Z) else Vector3.new(10, 0, 222)
			CreatureService:Spawn(player, record, CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1)))
		else
			CreatureService:Despawn(player)
		end
	end)

	-- Door lights follow each lab's incubator / mutation reveal.
	LabService.StatusChanged:Connect(function(player: Player, status: string)
		if status == "Mutation" then
			mutationUntil[player] = os.clock() + Balance.Hall.MutationLightSeconds
			task.delay(Balance.Hall.MutationLightSeconds + 0.05, function()
				local door = doorOf[player]
				if door then
					updateDoor(door)
				end
			end)
		end
		local door = doorOf[player]
		if door then
			updateDoor(door)
		end
	end)

	-- Lab level shows on the door sign once the save is loaded (and after upgrades).
	DataService.PlayerLoaded:Connect(function(player: Player)
		local door = doorOf[player]
		if door then
			updateDoor(door)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, door in doors do
				if door.Owner then
					updateDoor(door)
				end
			end
		end
	end)

	-- Plaza screens show the arena matches in progress.
	task.spawn(function()
		while true do
			local live = BattleService:GetLiveMatches()
			for _, screen in CollectionService:GetTagged("ArenaScreen") do
				local gui = screen:FindFirstChildOfClass("SurfaceGui")
				local match = gui and gui:FindFirstChild("Match") :: TextLabel?
				local info = gui and gui:FindFirstChild("Info") :: TextLabel?
				if match and info then
					if #live == 0 then
						match.Text = "Waiting for challengers..."
						info.Text = "Queue at any Battle Terminal"
					else
						match.Text = "FEATURED: " .. live[1].Title
						info.Text = if #live > 1 then string.format("+%d more fights in progress", #live - 1) else (if live[1].Phase == "Countdown" then "Starting..." else "FIGHT!")
					end
				end
			end
			task.wait(2)
		end
	end)

	-- Moving walkways: anchored belts that carry whoever stands on them.
	for _, belt in CollectionService:GetTagged("Walkway") do
		if belt:IsA("BasePart") and belt:IsDescendantOf(hall) then
			local dir = (belt:GetAttribute("Direction") :: number?) or 1
			belt.AssemblyLinearVelocity = Vector3.new(0, 0, dir * Balance.Hall.WalkwaySpeed)
		end
	end

	-- Glass elevators: platforms ride between their floors, pausing at each.
	for _, plat in CollectionService:GetTagged("Elevator") do
		if plat:IsA("BasePart") and plat:IsDescendantOf(hall) then
			local model = plat:FindFirstAncestorOfClass("Model") :: Model
			local floors = {}
			for s in string.gmatch((plat:GetAttribute("Floors") :: string?) or "0", "[^,]+") do
				table.insert(floors, tonumber(s) :: number)
			end
			local offset = plat.Position.Y - floors[1] -- platform top sits flush with the floor
			task.spawn(function()
				local i, step = 1, 1
				while model.Parent do
					task.wait(Balance.Hall.ElevatorWait)
					if i + step < 1 or i + step > #floors then
						step = -step
					end
					i += step
					local targetY = floors[i] + offset
					while model.Parent and math.abs(plat.Position.Y - targetY) > 0.05 do
						local dt = RunService.Heartbeat:Wait()
						local dy = math.clamp(targetY - plat.Position.Y, -Balance.Hall.ElevatorSpeed * dt, Balance.Hall.ElevatorSpeed * dt)
						model:PivotTo(model:GetPivot() + Vector3.new(0, dy, 0))
						plat.AssemblyLinearVelocity = Vector3.new(0, math.sign(dy) * Balance.Hall.ElevatorSpeed, 0)
					end
					plat.AssemblyLinearVelocity = Vector3.zero
				end
			end)
		end
	end

	-- Back from a battle: suit off.
	BattleService.PlayerReturned:Connect(function(player: Player)
		Ppe.Unequip(player)
	end)
end

-- DEBUG/test: door state for every door.
function HallService:DebugDoors(): { string }
	local out = {}
	for _, door in doors do
		table.insert(out, string.format("%d:%s:%s", door.Index, door.Sign.Text, tostring(door.Model:GetAttribute("Status"))))
	end
	return out
end

return HallService
