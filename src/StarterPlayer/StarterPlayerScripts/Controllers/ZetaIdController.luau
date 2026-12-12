--!strict
-- Your ZETA LABS staff ID card. When the checkpoint guard scans you, the server sends the badge details and this
-- draws the card (photo, name, level, clearance, strength rating, ID number) with a scan animation. Display only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Zeta = require(Shared.Config.Zeta)
local RemoteNames = require(Shared.RemoteNames)

local ZetaIdController = {}
local localPlayer = Players.LocalPlayer
local gui: ScreenGui
local current: Frame? = nil

local CYAN = Color3.fromRGB(70, 225, 255)
local NAVY = Color3.fromRGB(12, 22, 42)

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, font: Enum.Font, color: Color3, xAlign: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = font
	l.Text = text
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function buildCard(info: any): (Frame, TextLabel, Frame)
	local card = Instance.new("Frame")
	card.Name = "IdCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Size = UDim2.fromOffset(430, 250)
	card.Position = UDim2.new(0.5, 0, 1.5, 0)
	card.BackgroundColor3 = NAVY
	card.BorderSizePixel = 0
	card.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = CYAN
	stroke.Thickness = 2
	stroke.Parent = card

	-- header band
	local band = Instance.new("Frame")
	band.Size = UDim2.new(1, 0, 0, 46)
	band.BackgroundColor3 = Color3.fromRGB(20, 40, 72)
	band.BorderSizePixel = 0
	band.Parent = card
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 14)
	bc.Parent = band
	-- the Z symbol: a hexagon-ish ring with a Z in it
	local ring = Instance.new("Frame")
	ring.Size = UDim2.fromOffset(34, 34)
	ring.Position = UDim2.fromOffset(12, 6)
	ring.BackgroundTransparency = 1
	ring.Parent = band
	local rs = Instance.new("UIStroke")
	rs.Color = CYAN
	rs.Thickness = 2.5
	rs.Parent = ring
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0.3, 0)
	rc.Parent = ring
	label(ring, "\u{03B6}", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Enum.Font.ArialBold, CYAN, Enum.TextXAlignment.Center)
	label(band, Zeta.Company, UDim2.fromOffset(180, 24), UDim2.fromOffset(54, 5), Enum.Font.GothamBlack, Color3.new(1, 1, 1))
	label(band, "STAFF IDENTIFICATION", UDim2.fromOffset(180, 12), UDim2.fromOffset(54, 28), Enum.Font.GothamMedium, CYAN)
	label(band, if info.First then "NEW ID ISSUED" else "ACTIVE", UDim2.fromOffset(110, 16), UDim2.new(1, -122, 0, 15), Enum.Font.GothamBold, if info.First then Color3.fromRGB(255, 210, 90) else Color3.fromRGB(120, 230, 160), Enum.TextXAlignment.Right)

	-- photo
	local photoFrame = Instance.new("Frame")
	photoFrame.Size = UDim2.fromOffset(112, 112)
	photoFrame.Position = UDim2.fromOffset(16, 62)
	photoFrame.BackgroundColor3 = Color3.fromRGB(30, 48, 80)
	photoFrame.BorderSizePixel = 0
	photoFrame.Parent = card
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0, 8)
	pc.Parent = photoFrame
	local ps = Instance.new("UIStroke")
	ps.Color = CYAN
	ps.Thickness = 1.5
	ps.Parent = photoFrame
	local photo = Instance.new("ImageLabel")
	photo.Size = UDim2.fromScale(1, 1)
	photo.BackgroundTransparency = 1
	photo.Parent = photoFrame
	local pcc = Instance.new("UICorner")
	pcc.CornerRadius = UDim.new(0, 8)
	pcc.Parent = photo
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(info.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		if ok and photo.Parent then
			photo.Image = content
		end
	end)

	-- details
	label(card, string.upper(info.Name), UDim2.fromOffset(270, 30), UDim2.fromOffset(142, 60), Enum.Font.GothamBlack, Color3.new(1, 1, 1))
	label(card, "@" .. info.UserName, UDim2.fromOffset(270, 14), UDim2.fromOffset(142, 91), Enum.Font.GothamMedium, Color3.fromRGB(140, 160, 190))
	local clr = Zeta.ClearanceFor(info.Level)
	label(card, "LEVEL " .. info.Level, UDim2.fromOffset(120, 22), UDim2.fromOffset(142, 112), Enum.Font.GothamBlack, CYAN)
	label(card, info.Clearance, UDim2.fromOffset(160, 18), UDim2.fromOffset(262, 114), Enum.Font.GothamBold, clr.Color)
	label(card, "STRENGTH RATING  " .. tostring(info.Strength), UDim2.fromOffset(270, 16), UDim2.fromOffset(142, 140), Enum.Font.GothamMedium, Color3.fromRGB(200, 215, 235))

	-- barcode + id number
	local bars = Instance.new("Frame")
	bars.Size = UDim2.fromOffset(250, 28)
	bars.Position = UDim2.fromOffset(16, 188)
	bars.BackgroundTransparency = 1
	bars.Parent = card
	local seed = info.UserId
	local x = 0
	for i = 1, 46 do
		seed = (seed * 1103515245 + 12345) % 2147483648
		local w = 2 + seed % 3
		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromOffset(w, 28)
		bar.Position = UDim2.fromOffset(x, 0)
		bar.BackgroundColor3 = Color3.fromRGB(225, 235, 245)
		bar.BorderSizePixel = 0
		bar.Parent = bars
		x += w + 2 + (seed // 7) % 2
		if x > 246 then
			break
		end
	end
	label(card, info.Number, UDim2.fromOffset(150, 16), UDim2.fromOffset(16, 220), Enum.Font.Code, Color3.fromRGB(200, 215, 235))

	-- scan line + status
	local status = label(card, "SCANNING...", UDim2.fromOffset(150, 20), UDim2.new(1, -166, 1, -34), Enum.Font.GothamBlack, Color3.fromRGB(255, 200, 90), Enum.TextXAlignment.Right)
	local line = Instance.new("Frame")
	line.Size = UDim2.new(1, -8, 0, 3)
	line.Position = UDim2.new(0, 4, 0, 50)
	line.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
	line.BorderSizePixel = 0
	line.BackgroundTransparency = 0.1
	line.ZIndex = 5
	line.Parent = card
	return card, status, line
end

local function show(info: any)
	if current then
		current:Destroy()
		current = nil
	end
	local card, status, line = buildCard(info)
	current = card
	local first = info.First == true
	local rest = UDim2.new(0.5, 0, 1, -150)
	TweenService:Create(card, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = rest }):Play()
	task.delay(0.6, function()
		if not card.Parent then
			return
		end
		-- the red line sweeps down the card, twice
		for _ = 1, 2 do
			line.Position = UDim2.new(0, 4, 0, 50)
			local t = TweenService:Create(line, TweenInfo.new((info.ScanSeconds or 1.6) / 2, Enum.EasingStyle.Sine), { Position = UDim2.new(0, 4, 1, -8) })
			t:Play()
			t.Completed:Wait()
			if not card.Parent then
				return
			end
		end
		line:Destroy()
		status.Text = "ACCESS GRANTED \u{2713}"
		status.TextColor3 = Color3.fromRGB(110, 235, 150)
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = Color3.fromRGB(110, 235, 150)
		end
	end)
	task.delay(if first then Zeta.Card.FirstShowSeconds else Zeta.Card.ShowSeconds, function()
		if card.Parent then
			local t = TweenService:Create(card, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 1.5, 0) })
			t:Play()
			t.Completed:Wait()
			card:Destroy()
			if current == card then
				current = nil
			end
		end
	end)
end

function ZetaIdController:Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "ZetaId"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
end

function ZetaIdController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild(RemoteNames.Events.IdScan) :: RemoteEvent).OnClientEvent:Connect(function(info: any)
		if type(info) == "table" and type(info.Name) == "string" then
			show(info)
		end
	end)
end

return ZetaIdController
