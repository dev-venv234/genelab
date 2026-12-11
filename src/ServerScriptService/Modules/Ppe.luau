--!strict
-- Lab suit (PPE), gray-box: white suit body colors, a cyan visor and an air tank.
-- The player's own shirt/pants are stored while suited and restored on exit.
local ServerStorage = game:GetService("ServerStorage")

local Ppe = {}

local SUIT_COLOR = Color3.fromRGB(240, 242, 246)
local BODY_PROPS = { "TorsoColor3", "LeftArmColor3", "RightArmColor3", "LeftLegColor3", "RightLegColor3" }

local function storeFolder(player: Player, create: boolean): Folder?
	local root = ServerStorage:FindFirstChild("PpeStore")
	if not root then
		if not create then
			return nil
		end
		local f = Instance.new("Folder")
		f.Name = "PpeStore"
		f.Parent = ServerStorage
		root = f
	end
	local existing = (root :: Folder):FindFirstChild(tostring(player.UserId)) :: Folder?
	if existing or not create then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = tostring(player.UserId)
	f.Parent = root
	return f
end

local function attach(name: string, size: Vector3, color: Color3, to: BasePart, offset: CFrame, parent: Instance, material: Enum.Material, transparency: number)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = p
	weld.Parent = p
	p.Parent = parent
end

function Ppe.IsSuited(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("SuitOn") == true
end

function Ppe.Equip(player: Player): boolean
	local character = player.Character
	if not character or character:GetAttribute("SuitOn") then
		return false
	end
	local store = storeFolder(player, true) :: Folder
	store:ClearAllChildren()
	for _, c in character:GetChildren() do
		if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") then
			c.Parent = store
		end
	end
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		for _, prop in BODY_PROPS do
			store:SetAttribute(prop, (bodyColors :: any)[prop])
			;(bodyColors :: any)[prop] = SUIT_COLOR
		end
	end
	local suit = Instance.new("Folder")
	suit.Name = "LabSuit"
	suit.Parent = character
	local head = character:FindFirstChild("Head") :: BasePart?
	if head then
		attach("Visor", Vector3.new(1.3, 0.55, 0.35), Color3.fromRGB(80, 230, 255), head, CFrame.new(0, 0.15, -0.6), suit, Enum.Material.Glass, 0.25)
		attach("Respirator", Vector3.new(0.7, 0.45, 0.35), Color3.fromRGB(60, 64, 72), head, CFrame.new(0, -0.35, -0.6), suit, Enum.Material.SmoothPlastic, 0)
		attach("Filter", Vector3.new(0.35, 0.35, 0.3), Color3.fromRGB(0, 210, 230), head, CFrame.new(0, -0.35, -0.85), suit, Enum.Material.Neon, 0)
	end
	-- gloves (R15 hands, or the bottom of R6 arms)
	for _, n in { "LeftHand", "RightHand" } do
		local hand = character:FindFirstChild(n) :: BasePart?
		if hand then
			attach("Glove", hand.Size + Vector3.new(0.12, 0.12, 0.12), Color3.fromRGB(70, 140, 230), hand, CFrame.new(), suit, Enum.Material.Rubber, 0)
		end
	end
	for _, n in { "Left Arm", "Right Arm" } do
		local arm = character:FindFirstChild(n) :: BasePart?
		if arm then
			attach("Glove", Vector3.new(1.1, 0.6, 1.1), Color3.fromRGB(70, 140, 230), arm, CFrame.new(0, -0.75, 0), suit, Enum.Material.Rubber, 0)
		end
	end
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if torso then
		attach("AirTank", Vector3.new(1.1, 1.6, 0.6), SUIT_COLOR, torso, CFrame.new(0, 0.1, 0.75), suit, Enum.Material.SmoothPlastic, 0)
		attach("TankStripe", Vector3.new(1.15, 0.25, 0.65), Color3.fromRGB(0, 210, 230), torso, CFrame.new(0, 0.5, 0.75), suit, Enum.Material.Neon, 0)
	end
	character:SetAttribute("SuitOn", true)
	return true
end

function Ppe.Unequip(player: Player)
	local character = player.Character
	if not character or not character:GetAttribute("SuitOn") then
		return
	end
	local store = storeFolder(player, false)
	if store then
		for _, c in store:GetChildren() do
			c.Parent = character
		end
		local bodyColors = character:FindFirstChildOfClass("BodyColors")
		if bodyColors then
			for _, prop in BODY_PROPS do
				local saved = store:GetAttribute(prop)
				if typeof(saved) == "Color3" then
					(bodyColors :: any)[prop] = saved
				end
			end
		end
		store:Destroy()
	end
	local suit = character:FindFirstChild("LabSuit")
	if suit then
		suit:Destroy()
	end
	character:SetAttribute("SuitOn", false)
end

function Ppe.Forget(player: Player)
	local store = storeFolder(player, false)
	if store then
		store:Destroy()
	end
end

return Ppe
