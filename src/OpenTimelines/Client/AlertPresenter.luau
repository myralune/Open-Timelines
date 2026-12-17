--!strict

--[[
	AlertPresenter.show(message, color, length) displays an alert with the default stacked banner UI.
	AlertPresenter.setHandler(handler) replaces the UI; pass nil to restore the default.
]]

--< IMPORTS / SERVICES >--
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

--< TYPES / INTERFACES >--
export type AlertHandler = (message: string, color: Color3, length: number) -> ()

--< CONFIG / CONSTANTS >--
local MAX_VISIBLE_ALERTS = 5
local FADE_TIME = 0.3
local FADE_INFO = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

--< STATE / VARIABLES >--
local AlertPresenter = {}

local customHandler: AlertHandler? = nil
local container: Frame? = nil
local visibleAlerts: { TextLabel } = {}

--< CORE LOGIC / FUNCTIONS >--
local function getContainer(): Frame?
	if container and container.Parent then
		return container
	end

	local player = Players.LocalPlayer :: Player
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "OpenTimelinesAlerts"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.IgnoreGuiInset = true

	local frame = Instance.new("Frame")
	frame.Name = "Stack"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 12)
	frame.Size = UDim2.new(0.6, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = frame

	gui.Parent = playerGui
	container = frame
	return frame
end

local function removeAlert(label: TextLabel)
	local index = table.find(visibleAlerts, label)
	if not index then
		return
	end

	table.remove(visibleAlerts, index)
	TweenService:Create(label, FADE_INFO, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
	task.delay(FADE_TIME, function()
		label:Destroy()
	end)
end

local function showDefault(message: string, color: Color3, length: number)
	local stack = getContainer()
	if not stack then
		return
	end

	local label = Instance.new("TextLabel")
	label.Name = "Alert"
	label.Size = UDim2.new(1, 0, 0, 32)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextTransparency = 1
	label.TextWrapped = true
	label.TextSize = 22
	label.Font = Enum.Font.Highway
	label.Text = message
	label.LayoutOrder = -#visibleAlerts
	label.Parent = stack

	table.insert(visibleAlerts, label)
	TweenService:Create(label, FADE_INFO, { TextTransparency = 0, BackgroundTransparency = 0.45 }):Play()

	-- Oldest alerts drop first once the stack is full
	while #visibleAlerts > MAX_VISIBLE_ALERTS do
		removeAlert(visibleAlerts[1])
	end

	task.delay(length, removeAlert, label)
end

function AlertPresenter.setHandler(handler: AlertHandler?)
	customHandler = handler
end

function AlertPresenter.show(message: string, color: Color3, length: number)
	local handler = customHandler
	if handler then
		handler(message, color, length)
	else
		showDefault(message, color, length)
	end
end

--< EXPORTS >--
return AlertPresenter
