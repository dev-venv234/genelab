--!strict
-- Toast messages (top of screen) and a Yes/No confirm dialog.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local ToastController = {}

local gui: ScreenGui
local stack: Frame

local KIND_COLORS = {
	info = UIUtil.Colors.Accent,
	success = UIUtil.Colors.Good,
	error = UIUtil.Colors.Bad,
}

function ToastController:Init()
	gui = UIUtil.screenGui("ToastGui", 50)
	stack = UIUtil.new("Frame", {
		Name = "Stack",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(460, 300),
		Parent = gui,
	})
	UIUtil.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 6),
		Parent = stack,
	})

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local notifyRemote = remotes:WaitForChild(RemoteNames.Events.Notify) :: RemoteEvent
	notifyRemote.OnClientEvent:Connect(function(message: any, kind: any)
		if type(message) == "string" then
			ToastController:Show(message, if type(kind) == "string" then kind else "info")
		end
	end)
end

function ToastController:Start() end

local order = 0
function ToastController:Show(message: string, kind: string?)
	order += 1
	local color = (KIND_COLORS :: any)[kind or "info"] or UIUtil.Colors.Accent
	local toast = UIUtil.new("Frame", {
		Name = "Toast",
		BackgroundColor3 = UIUtil.Colors.Panel,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromOffset(440, 40),
		LayoutOrder = order,
		Parent = stack,
	})
	UIUtil.corner(toast, 8)
	UIUtil.new("UIStroke", { Color = color, Thickness = 2, Parent = toast })
	local text = UIUtil.label({
		Name = "Message",
		Text = message,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = color,
		Parent = toast,
	})
	task.delay(Balance.UI.ToastSeconds, function()
		local info = TweenInfo.new(0.3)
		TweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(text, info, { TextTransparency = 1 }):Play()
		task.wait(0.3)
		toast:Destroy()
	end)
end

-- Shows a Yes/No dialog. Yields until answered. Returns true for Yes.
function ToastController:Confirm(question: string): boolean
	local backdrop = UIUtil.new("TextButton", {
		Name = "ConfirmBackdrop",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = UIUtil.Colors.Backdrop,
		BackgroundTransparency = 0.5,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = gui,
	})
	local box = UIUtil.new("Frame", {
		Name = "ConfirmBox",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 170),
		BackgroundColor3 = UIUtil.Colors.Panel,
		ZIndex = 11,
		Parent = backdrop,
	})
	UIUtil.corner(box, 12)
	UIUtil.label({
		Name = "Question",
		Text = question,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 20,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -40, 0, 80),
		ZIndex = 12,
		Parent = box,
	})
	local function button(name: string, text: string, color: Color3, x: number): TextButton
		local b = UIUtil.new("TextButton", {
			Name = name,
			Text = text,
			Font = Enum.Font.BuilderSansBold,
			TextSize = 20,
			TextColor3 = Color3.new(1, 1, 1),
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(x, 0, 1, -16),
			Size = UDim2.fromOffset(140, 44),
			ZIndex = 12,
			Parent = box,
		})
		UIUtil.corner(b, 8)
		return b
	end
	local yes = button("YesButton", "Yes", UIUtil.Colors.Good, 0.28)
	local no = button("NoButton", "No", UIUtil.Colors.Disabled, 0.72)

	local answered = Instance.new("BindableEvent")
	yes.Activated:Connect(function()
		answered:Fire(true)
	end)
	no.Activated:Connect(function()
		answered:Fire(false)
	end)
	local result = answered.Event:Wait()
	answered:Destroy()
	backdrop:Destroy()
	return result == true
end

return ToastController
