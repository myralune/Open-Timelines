--!strict

--< TYPES / INTERFACES >--
type StringSet = { [string]: boolean }

--< CONFIG / CONSTANTS >--
local TIMELINE_ATTRIBUTES: StringSet = {
	Trigger_Delay = true,
	Trigger_Button = true,
	Trigger_Timeline = true,
	Trigger_Touch = true,
	Trigger_Dormant = true,
	LocalTrigger_Touch = true,
	LocalTrigger_Dormant = true,
	Touch_Debounce = true,
	Touch_AllowMultiple = true,
	RepeatOnCompletion = true,
}

local XFRAME_ATTRIBUTES: StringSet = {
	XFrame_Function = true,
	XFrame_Timestamp = true,
	XFrame_Length = true,
	XFrame_ApplyToDescendants = true,
	XFrame_Priority = true,
}

-- Unprefixed spellings that older maps still use
local LEGACY_TWEEN_SETTINGS: StringSet = {
	EasingStyle = true,
	EasingDirection = true,
	RepeatCount = true,
	Reverses = true,
	DelayTime = true,
}

local WATER_STATES: StringSet = {
	water = true,
	acid = true,
	lava = true,
}

local ARITHMETIC_OPERATORS: StringSet = {
	["+"] = true,
	["-"] = true,
	["*"] = true,
	["/"] = true,
}

local RELATIONAL_OPERATORS: StringSet = {
	["=="] = true,
	["~="] = true,
	[">"] = true,
	[">="] = true,
	["<"] = true,
	["<="] = true,
}

table.freeze(TIMELINE_ATTRIBUTES)
table.freeze(XFRAME_ATTRIBUTES)
table.freeze(LEGACY_TWEEN_SETTINGS)
table.freeze(WATER_STATES)
table.freeze(ARITHMETIC_OPERATORS)
table.freeze(RELATIONAL_OPERATORS)

local Constants = {
	TimelinesFolderName = "Timelines",
	ConditionalTimelineName = "Conditional_Timeline",

	PropertyPrefix = "Property_",
	AttributePrefix = "Attribute_",
	TweenPrefix = "Tween_",
	ApplyToDescendantsLegacyName = "ApplyToDescendants",

	TimelineAttributes = TIMELINE_ATTRIBUTES,
	XFrameAttributes = XFRAME_ATTRIBUTES,
	LegacyTweenSettings = LEGACY_TWEEN_SETTINGS,
	WaterStates = WATER_STATES,
	ArithmeticOperators = ARITHMETIC_OPERATORS,
	RelationalOperators = RELATIONAL_OPERATORS,

	RemotesFolderName = "OpenTimelinesRemotes",
	KeyframeRemoteName = "Keyframe",
	ResetRemoteName = "Reset",
	TouchRemoteName = "TouchReport",
	ActiveMapName = "ActiveMap",

	TouchTag = "OpenTimelinesTouchTrigger",
	TouchReportInterval = 0.25,
	TouchProbeSize = Vector3.new(4, 5, 4),
	TouchSweepMinDistance = 0.05,
	TouchSweepMaxDistance = 40,

	MaxAlertLength = 15,
	DefaultAlertLength = 3,
	MaxShakeLength = 15,
	RepeatedTouchFloor = 0.05,
	MinimumTweenDuration = 0.001,

	-- Flood Frontier's tween falls back to Sine when no easing attribute is set
	DefaultEasingStyle = Enum.EasingStyle.Sine,
	DefaultEasingDirection = Enum.EasingDirection.InOut,
}

table.freeze(Constants)

--< EXPORTS >--
return Constants
