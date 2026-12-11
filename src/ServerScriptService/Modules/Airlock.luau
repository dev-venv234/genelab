--!strict
-- Private lab decontamination airlock (expansion Stage C).
-- Going in:  outer door opens -> step into the chamber -> outer door seals, mist jets fire,
--             scan light sweeps, lab suit goes on -> inner door opens.
-- Going out: the same in reverse (inner seals, mist + scan, suit comes off, outer opens).
-- Only the lab's owner can run it. All of it runs on the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))
local Ppe = require(script.Parent:WaitForChild("Ppe"))

local Airlock = {}

type Door = { Model: Model, Halves: { { Part: BasePart, Closed: CFrame, Side: number } }, Open: boolean, Token: number }

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

local function makeDoor(model: Model): Door
	local halves = {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			-- each half carries its window + stripe along with it
			local side = math.sign((p.Position - model:GetPivot().Position):Dot(model:GetPivot().RightVector))
			if side == 0 then
				side = 1
			end
			table.insert(halves, { Part = p, Closed = p.CFrame, Side = side })
		end
	end
	return { Model = model, Halves = halves, Open = false, Token = 0 }
end

local function setDoor(door: Door, open: boolean)
	door.Open = open
	door.Model:SetAttribute("Open", open)
	local info = TweenInfo.new(Balance.Airlock.DoorSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	for _, h in door.Halves do
		local goal = if open then h.Closed * CFrame.new(h.Side * 4.8, 0, 0) else h.Closed
		TweenService:Create(h.Part, info, { CFrame = goal }):Play()
	end
end

-- Wire one lab's airlock. notify(player, text) shows a toast.
function Airlock.Wire(lab: Model, ownerId: number, notify: (Player, string) -> ())
	local model = lab:WaitForChild("Airlock", 5) :: Model?
	if not model then
		return
	end
	local outer = makeDoor(model:WaitForChild("OuterDoor") :: Model)
	local inner = makeDoor(model:WaitForChild("InnerDoor") :: Model)
	local chamber = model:WaitForChild("Trigger") :: BasePart
	local outerCall = model:WaitForChild("OuterCall") :: BasePart
	local innerCall = model:WaitForChild("InnerCall") :: BasePart
	local scan = model:FindFirstChild("ScanBeam") :: BasePart?
	local lamp = model:FindFirstChild("DeconLight") :: BasePart?
	local hiss = lamp and lamp:FindFirstChild("Hiss") :: Sound?
	local light = lamp and lamp:FindFirstChild("Light") :: SurfaceLight?
	local sign = model:FindFirstChild("DeconSign")
	local signText = sign and sign:FindFirstChild("Text", true) :: TextLabel?
	local mists = {}
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") and d.Name == "Mist" then
			table.insert(mists, d)
		end
	end
	local busy = false
	local waitLeave = false

	local function setSign(text: string, color: Color3)
		if signText then
			signText.Text = text
			signText.TextColor3 = color
		end
		if light then
			light.Color = color
		end
	end

	local function inChamber(player: Player): boolean
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return false
		end
		local rel = chamber.CFrame:PointToObjectSpace(root.Position)
		return math.abs(rel.X) < 12 and math.abs(rel.Z) < 10 -- chamber + both doorways
	end

	-- Open a door, then close it again once nobody is standing in the doorway.
	local function openFor(door: Door)
		door.Token += 1
		local token = door.Token
		if not door.Open then
			setDoor(door, true)
		end
		task.spawn(function()
			task.wait(Balance.Airlock.AutoCloseSeconds)
			while door.Token == token and door.Open and lab.Parent do
				local owner = Players:GetPlayerByUserId(ownerId)
				if not busy and not (owner and inChamber(owner)) then
					setDoor(door, false)
					return
				end
				task.wait(1)
			end
		end)
	end

	local function run(player: Player)
		busy = true
		local goingIn = not Ppe.IsSuited(player)
		local behind = if goingIn then outer else inner
		local ahead = if goingIn then inner else outer
		behind.Token += 1
		ahead.Token += 1
		setDoor(behind, false)
		setDoor(ahead, false)
		setSign("SEALED · DECONTAMINATING", Color3.fromRGB(255, 190, 60))
		task.wait(Balance.Airlock.DoorSeconds)
		if hiss then
			hiss:Play()
		end
		for _, m in mists do
			m.Enabled = true
		end
		task.wait(Balance.Airlock.MistSeconds)
		for _, m in mists do
			m.Enabled = false
		end
		if scan then
			local top = scan.CFrame
			scan.Transparency = 0.1
			setSign("SCANNING...", Color3.fromRGB(110, 255, 160))
			local half = Balance.Airlock.ScanSeconds / 2
			TweenService:Create(scan, TweenInfo.new(half, Enum.EasingStyle.Sine), { CFrame = top - Vector3.new(0, 11, 0) }):Play()
			task.wait(half)
			TweenService:Create(scan, TweenInfo.new(half, Enum.EasingStyle.Sine), { CFrame = top }):Play()
			task.wait(half)
			scan.Transparency = 1
		end
		if player.Parent then
			if goingIn then
				Ppe.Equip(player)
				notify(player, "Decontaminated. Lab suit on.")
			else
				Ppe.Unequip(player)
				notify(player, "Decontaminated. Lab suit off.")
			end
		end
		setSign("CLEAR · PROCEED", Color3.fromRGB(60, 220, 255))
		-- the chamber stays quiet until the player has stepped out of it
		waitLeave = true
		task.spawn(function()
			while waitLeave and player.Parent and inChamber(player) do
				task.wait(0.3)
			end
			waitLeave = false
		end)
		busy = false
		openFor(ahead)
		task.wait(2)
		setSign("DECONTAMINATION", Color3.fromRGB(60, 220, 255))
	end

	local lastRun = 0
	chamber.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if not player or player.UserId ~= ownerId or busy or waitLeave then
			return
		end
		-- Only run when you came through the door you're "behind" (open), not just standing around after a run.
		local suited = Ppe.IsSuited(player)
		local cameIn = if suited then inner.Open else outer.Open
		if not cameIn or os.clock() - lastRun < 3 then
			return
		end
		lastRun = os.clock()
		task.spawn(run, player)
	end)
	outerCall.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		-- (no suit check on the call pads, so nobody can ever get stuck on either side)
		if player and player.UserId == ownerId and not busy then
			openFor(outer)
		end
	end)
	innerCall.Touched:Connect(function(hit)
		local player = playerFromHit(hit)
		if player and player.UserId == ownerId and not busy then
			openFor(inner)
		end
	end)
end

-- Debug/tests: is a door open?
function Airlock.IsOpen(lab: Model, which: string): boolean
	local model = lab:FindFirstChild("Airlock")
	local door = model and model:FindFirstChild(which)
	return door ~= nil and door:GetAttribute("Open") == true
end

return Airlock
