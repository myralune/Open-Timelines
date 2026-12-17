--!strict

--< IMPORTS / SERVICES >--
local TweenService = game:GetService("TweenService")

local Constants = require("../Constants")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CONFIG / CONSTANTS >--
local WATER_COLORS: { [string]: Color3 } = {
	water = Color3.fromRGB(33, 84, 185),
	acid = Color3.fromRGB(0, 255, 0),
	lava = Color3.fromRGB(196, 40, 28),
}

local COLOR_TWEEN_INFO = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

table.freeze(WATER_COLORS)

--< CORE LOGIC / FUNCTIONS >--
local function getStateObject(water: BasePart): StringValue
	local existing = water:FindFirstChild("State")
	if existing and existing:IsA("StringValue") then
		return existing
	end

	local stateObject = Instance.new("StringValue")
	stateObject.Name = "State"
	stateObject.Value = "water"
	stateObject.Parent = water
	return stateObject
end

local function runServer(xframe: Types.XFrameConfig, _context: KeyframeTypes.ServerContext)
	local instance = xframe.instance
	local water = instance.Value
	if not water or not water:IsA("BasePart") then
		return
	end

	local state: unknown = instance:GetAttribute("State")
	local stateObject = getStateObject(water)
	if typeof(state) ~= "string" or not Constants.WaterStates[state] then
		return
	end

	if instance:GetAttribute("DontChangeColor") == true then
		stateObject.Value = state
		return
	end

	local specifiedColor: unknown = instance:GetAttribute("SpecifiedColor")
	local color = if typeof(specifiedColor) == "Color3" then specifiedColor else WATER_COLORS[state]

	TweenService:Create(water, COLOR_TWEEN_INFO, { Color = color }):Play()

	-- The state flips once the color finishes so the liquid does not change behavior early
	task.delay(COLOR_TWEEN_INFO.Time, function()
		stateObject.Value = state
	end)
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "SetWaterState",
	runServer = runServer,
}

--< EXPORTS >--
return definition
