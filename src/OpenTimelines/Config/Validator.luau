--!strict

--< IMPORTS / SERVICES >--
local AttributeReader = require("../Util/AttributeReader")
local Capabilities = require("./Capabilities")
local ConfigParser = require("./ConfigParser")
local Constants = require("../Constants")
local Easing = require("../Util/Easing")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local Validator = {}

local function readEasing(xframe: Instance, prefixedName: string, legacyName: string): unknown
	local value: unknown = xframe:GetAttribute(prefixedName)
	if value == nil then
		value = xframe:GetAttribute(legacyName)
	end
	return value
end

function Validator.validateFolder(folder: Instance, options: Types.ValidatorOptions?): { Types.ValidationIssue }
	local issues: { Types.ValidationIssue } = {}
	local buttonExists = if options then options.buttonExists else nil

	local function report(instance: Instance, severity: Types.IssueSeverity, message: string)
		table.insert(issues, {
			instance = instance,
			severity = severity,
			message = message,
		})
	end

	local timelines = ConfigParser.parseFolder(folder)
	local timelineNames: { [string]: boolean } = {}
	local conditionalTargets: { [Instance]: boolean } = {}

	for _, timeline in timelines do
		timelineNames[timeline.name] = true

		for _, xframe in timeline.xframes do
			local branch = xframe.instance:FindFirstChild(Constants.ConditionalTimelineName)
			local branchTarget = if branch and branch:IsA("ObjectValue") then branch.Value else nil
			if branchTarget then
				conditionalTargets[branchTarget] = true
			end
		end
	end

	local function validateAttributeTypes(timeline: Types.TimelineConfig)
		local config = timeline.instance

		local expectations: { { name: string, expected: string } } = {
			{ name = "Trigger_Delay", expected = "number" },
			{ name = "Trigger_Touch", expected = "string" },
			{ name = "LocalTrigger_Touch", expected = "string" },
			{ name = "Trigger_Timeline", expected = "string" },
			{ name = "Trigger_Dormant", expected = "boolean" },
			{ name = "LocalTrigger_Dormant", expected = "boolean" },
			{ name = "Touch_Debounce", expected = "number" },
			{ name = "RepeatOnCompletion", expected = "boolean" },
		}

		for _, expectation in expectations do
			local value: unknown = config:GetAttribute(expectation.name)
			if value ~= nil and typeof(value) ~= expectation.expected then
				report(config, "Error", `{expectation.name} should be a {expectation.expected}, got {typeof(value)}`)
			end
		end

		if config:GetAttribute("Touch_AllowMultiple") ~= nil then
			report(config, "Warning", "Touch_AllowMultiple is deprecated; use Touch_Debounce instead")
		end
		if config:GetAttribute("Touch_Debounce") ~= nil and timeline.touchPartName == nil and timeline.localTouchPartName == nil then
			report(config, "Warning", "Touch_Debounce has no effect without Trigger_Touch or LocalTrigger_Touch")
		end
	end

	local function validateTriggers(timeline: Types.TimelineConfig)
		local config = timeline.instance

		if timeline.triggerTimeline and not timelineNames[timeline.triggerTimeline] then
			report(config, "Error", `Trigger_Timeline "{timeline.triggerTimeline}" does not match any timeline name`)
		end

		local rawButton = AttributeReader.readNumber(config, "Trigger_Button")
		if config:GetAttribute("Trigger_Button") ~= nil then
			if rawButton == nil then
				report(config, "Error", "Trigger_Button should be a number")
			elseif rawButton < 0 then
				report(config, "Error", "Trigger_Button should be 0 or a positive button number")
			elseif rawButton > 0 and buttonExists and not buttonExists(rawButton) then
				report(config, "Warning", `Trigger_Button {rawButton} has no matching button`)
			end
		end

		if (timeline.dormant or timeline.localDormant) and not conditionalTargets[config] then
			report(config, "Warning", "Dormant timeline is never referenced by a Conditional_Timeline")
		end

		if #timeline.xframes == 0 then
			report(config, "Warning", "Timeline has no XFrames")
		end
	end

	local function validateConditional(xframe: ObjectValue)
		local relational: unknown = xframe:GetAttribute("RelationalOperator")
		if relational ~= nil and (typeof(relational) ~= "string" or not Constants.RelationalOperators[relational]) then
			report(xframe, "Error", `Invalid RelationalOperator "{tostring(relational)}"`)
		end

		local branch = xframe:FindFirstChild(Constants.ConditionalTimelineName)
		if not branch then
			return
		end
		if not branch:IsA("ObjectValue") then
			report(branch, "Error", "Conditional_Timeline should be an ObjectValue")
		elseif branch.Value == nil then
			report(xframe, "Error", "Conditional_Timeline is present but its Value is empty")
		elseif not ConfigParser.isTimeline(branch.Value) then
			report(xframe, "Error", "Conditional_Timeline points to something that is not a timeline")
		end
	end

	local function validateXFrame(timeline: Types.TimelineConfig, parsed: Types.XFrameConfig)
		local xframe = parsed.instance
		local functionAttribute: unknown = xframe:GetAttribute("XFrame_Function")

		if functionAttribute == nil then
			report(xframe, "Error", "Missing XFrame_Function attribute")
			return
		end
		if typeof(functionAttribute) ~= "string" then
			report(xframe, "Error", `XFrame_Function should be a string, got {typeof(functionAttribute)}`)
			return
		end

		local capability = Capabilities.get(functionAttribute)
		if not capability then
			report(xframe, "Error", `Unknown XFrame_Function "{functionAttribute}"`)
			return
		end

		local timestamp: unknown = xframe:GetAttribute("XFrame_Timestamp")
		if timestamp == nil then
			report(xframe, "Warning", "Missing XFrame_Timestamp; treated as 0")
		elseif typeof(timestamp) ~= "number" then
			report(xframe, "Error", `XFrame_Timestamp should be a number, got {typeof(timestamp)}`)
		end

		local length: unknown = xframe:GetAttribute("XFrame_Length")
		if length ~= nil and (typeof(length) ~= "number" or length < 0) then
			report(xframe, "Error", `XFrame_Length should be a non-negative number, got {tostring(length)}`)
		end

		if capability.requiresTarget and xframe.Value == nil then
			report(xframe, "Error", `{functionAttribute} needs a target but the ObjectValue is empty`)
		end

		local rawOperator: unknown = xframe:GetAttribute("Operator")
		if rawOperator ~= nil and AttributeReader.normalizeOperator(rawOperator) == nil then
			if not (typeof(rawOperator) == "string" and string.gsub(rawOperator, "%s", "") == "") then
				report(xframe, "Error", `Invalid Operator "{tostring(rawOperator)}" (expected + - * /)`)
			end
		end

		local style = readEasing(xframe, "Tween_EasingStyle", "EasingStyle")
		if style ~= nil and not Easing.isValidStyle(style) then
			report(xframe, "Error", `Invalid EasingStyle "{tostring(style)}"`)
		end
		local direction = readEasing(xframe, "Tween_EasingDirection", "EasingDirection")
		if direction ~= nil and not Easing.isValidDirection(direction) then
			report(xframe, "Error", `Invalid EasingDirection "{tostring(direction)}"`)
		end

		if functionAttribute == "Conditional" then
			validateConditional(xframe)
		elseif functionAttribute == "SetWaterState" then
			local state: unknown = xframe:GetAttribute("State")
			if state ~= nil and (typeof(state) ~= "string" or not Constants.WaterStates[state]) then
				report(xframe, "Error", `Invalid water State "{tostring(state)}" (expected water, acid or lava)`)
			end
		elseif functionAttribute == "Alert" or functionAttribute == "ShakeCamera" then
			if parsed.length > Constants.MaxAlertLength then
				report(xframe, "Warning", `XFrame_Length is capped at {Constants.MaxAlertLength} seconds`)
			end
		end

		if timeline.isLocal then
			if not capability.localSupport then
				report(xframe, "Warning", `{functionAttribute} has no local support and will not run in a local timeline`)
				return
			end

			local violation = Capabilities.findLocalViolation(functionAttribute, xframe.Value, xframe)
			if violation then
				report(xframe, "Warning", `{violation}; the XFrame will not run`)
			end
		end
	end

	for _, timeline in timelines do
		validateAttributeTypes(timeline)
		validateTriggers(timeline)

		for _, xframe in timeline.xframes do
			validateXFrame(timeline, xframe)
		end
	end

	return issues
end

--< EXPORTS >--
return Validator
