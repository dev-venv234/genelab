--!strict
-- Small always-on readout: Biomass, lab level, specimens stored.
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local LabHudController = {}
local label: TextLabel

function LabHudController:Init()
	local gui = UIUtil.screenGui("LabHud", 5)
	local frame = UIUtil.new("Frame", {
		Name = "Readout",
		BackgroundColor3 = UIUtil.Colors.Panel,
		BackgroundTransparency = 0.15,
		Position = UDim2.fromOffset(16, 64),
		Size = UDim2.fromOffset(330, 34),
		Parent = gui,
	})
	UIUtil.corner(frame, 8)
	label = UIUtil.label({
		Name = "Text",
		Text = "Loading...",
		RichText = true,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, 0),
		Parent = frame,
	})
	DataController.Changed:Connect(function(view: any)
		label.Text = string.format("<font color='#5fdc73'>BIOMASS %d</font>   ·   LAB LV %d   ·   SPECIMENS %d/%d",
			view.Biomass or 0, view.LabLevel or 1, #(view.Creatures or {}), view.StorageCapacity or 0)
	end)
end

function LabHudController:Start() end

return LabHudController
