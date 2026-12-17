--!strict

--< IMPORTS / SERVICES >--
local AttributeReader = require("../Util/AttributeReader")
local Constants = require("../Constants")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local ConfigParser = {}

local function hasAnyAttribute(instance: Instance, names: { [string]: boolean }): boolean
	for attributeName in instance:GetAttributes() do
		if names[attributeName] then
			return true
		end
	end
	return false
end

local function resolveTouchCooldown(config: Configuration): (number?, number)
	local attribute = config:GetAttribute("Touch_Debounce")
	local debounceAttribute: number? = if typeof(attribute) == "number" then attribute else nil
	local cooldown = debounceAttribute or math.huge

	-- Touch_AllowMultiple is the legacy spelling of a non-infinite debounce
	local allowMultiple: unknown = config:GetAttribute("Touch_AllowMultiple")
	if allowMultiple == nil then
		allowMultiple = cooldown > 0
	end
	if allowMultiple == true and cooldown == 0 then
		cooldown = Constants.RepeatedTouchFloor
	end

	return debounceAttribute, cooldown
end

local function computeDuration(xframes: { Types.XFrameConfig }): number
	local furthest = 0

	for _, xframe in xframes do
		local instance = xframe.instance
		local repeatCount = AttributeReader.readNumber(instance, "Tween_RepeatCount") or 0
		if repeatCount == -1 then
			repeatCount = 0
		end

		local reverseMultiplier = if instance:GetAttribute("Tween_Reverses") then 2 else 1
		local endPoint = xframe.timestamp + xframe.length * (1 + repeatCount) * reverseMultiplier
		furthest = math.max(furthest, endPoint)
	end

	return furthest
end

function ConfigParser.isTimeline(instance: Instance): boolean
	return instance:IsA("Configuration") and hasAnyAttribute(instance, Constants.TimelineAttributes)
end

function ConfigParser.isXFrame(instance: Instance): boolean
	return instance:IsA("ObjectValue") and hasAnyAttribute(instance, Constants.XFrameAttributes)
end

function ConfigParser.parseXFrame(instance: ObjectValue): Types.XFrameConfig
	local functionAttribute: unknown = instance:GetAttribute("XFrame_Function")

	return {
		instance = instance,
		functionName = if typeof(functionAttribute) == "string" then functionAttribute else "",
		timestamp = AttributeReader.readNumber(instance, "XFrame_Timestamp") or 0,
		length = AttributeReader.readNumber(instance, "XFrame_Length") or 0,
		priority = AttributeReader.readNumber(instance, "XFrame_Priority") or 0,
	}
end

function ConfigParser.parseXFrames(timeline: Configuration): { Types.XFrameConfig }
	local xframes: { Types.XFrameConfig } = {}
	local sourceOrder: { [Types.XFrameConfig]: number } = {}

	for _, descendant in timeline:GetDescendants() do
		if descendant:IsA("ObjectValue") and ConfigParser.isXFrame(descendant) then
			local parsed = ConfigParser.parseXFrame(descendant)
			table.insert(xframes, parsed)
			sourceOrder[parsed] = #xframes
		end
	end

	-- Earlier timestamp first; higher priority first on ties; explorer order breaks the rest
	table.sort(xframes, function(a: Types.XFrameConfig, b: Types.XFrameConfig): boolean
		if a.timestamp ~= b.timestamp then
			return a.timestamp < b.timestamp
		end
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return sourceOrder[a] < sourceOrder[b]
	end)

	return xframes
end

function ConfigParser.parseTimeline(config: Configuration): Types.TimelineConfig
	local button = AttributeReader.readNumber(config, "Trigger_Button")
	local validButton: number? = if button ~= nil and button > 0 then button else nil

	local triggerTimeline = AttributeReader.readString(config, "Trigger_Timeline")
	local touchPartName = AttributeReader.readString(config, "Trigger_Touch")
	local localTouchPartName = AttributeReader.readString(config, "LocalTrigger_Touch")
	local dormant = AttributeReader.readBoolean(config, "Trigger_Dormant")
	local localDormant = AttributeReader.readBoolean(config, "LocalTrigger_Dormant")

	local debounceAttribute, touchCooldown = resolveTouchCooldown(config)
	local xframes = ConfigParser.parseXFrames(config)

	return {
		instance = config,
		name = config.Name,
		isLocal = localTouchPartName ~= nil or localDormant,
		runsOnStart = validButton == nil
			and triggerTimeline == nil
			and touchPartName == nil
			and localTouchPartName == nil
			and not dormant
			and not localDormant,
		delay = math.max(AttributeReader.readNumber(config, "Trigger_Delay") or 0, 0),
		button = validButton,
		triggerTimeline = triggerTimeline,
		touchPartName = touchPartName,
		localTouchPartName = localTouchPartName,
		dormant = dormant,
		localDormant = localDormant,
		touchDebounceAttribute = debounceAttribute,
		touchCooldown = touchCooldown,
		repeatOnCompletion = AttributeReader.readBoolean(config, "RepeatOnCompletion"),
		xframes = xframes,
		duration = computeDuration(xframes),
	}
end

function ConfigParser.parseFolder(folder: Instance): { Types.TimelineConfig }
	local timelines: { Types.TimelineConfig } = {}

	for _, descendant in folder:GetDescendants() do
		if descendant:IsA("Configuration") and ConfigParser.isTimeline(descendant) then
			table.insert(timelines, ConfigParser.parseTimeline(descendant))
		end
	end

	return timelines
end

function ConfigParser.findTimelinesFolder(container: Instance): Instance?
	return container:FindFirstChild(Constants.TimelinesFolderName)
end

--< EXPORTS >--
return ConfigParser
