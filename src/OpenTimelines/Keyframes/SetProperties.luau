--!strict

--< IMPORTS / SERVICES >--
local AdditiveTween = require("../Util/AdditiveTween")
local AttributeReader = require("../Util/AttributeReader")
local Capabilities = require("../Config/Capabilities")
local DescendantResolver = require("../Util/DescendantResolver")
local Easing = require("../Util/Easing")
local KeyframeTypes = require("./KeyframeTypes")
local Operations = require("../Util/Operations")
local Types = require("../Types")

--< CONFIG / CONSTANTS >--
local FUNCTION_NAME = "SetProperties"

local TWEENABLE_TYPES: { [string]: boolean } = {
	number = true,
	Vector2 = true,
	Vector3 = true,
	CFrame = true,
	Color3 = true,
	UDim = true,
	UDim2 = true,
	NumberRange = true,
	NumberSequence = true,
	ColorSequence = true,
}

table.freeze(TWEENABLE_TYPES)

--< CORE LOGIC / FUNCTIONS >--
-- Lets a plain number or Color3 stand in for a sequence or range property
local function coerceValue(currentType: string, value: any): any
	if typeof(value) == currentType then
		return value
	end

	local ok, converted = pcall(function(): any
		if currentType == "NumberSequence" then
			return NumberSequence.new(value :: number)
		elseif currentType == "ColorSequence" then
			return ColorSequence.new(value :: Color3)
		elseif currentType == "NumberRange" then
			return NumberRange.new(value :: number)
		end
		return value
	end)

	return if ok then converted else value
end

local function buildTweenOptions(parameters: Types.XFrameParameters, isAttribute: boolean, source: Instance): AdditiveTween.TweenOptions
	local tween = parameters.tween
	return {
		source = source,
		isAttribute = isAttribute,
		repeatCount = tonumber(tween.RepeatCount),
		reverses = tween.Reverses == true,
		delayTime = tonumber(tween.DelayTime),
		easingStyle = Easing.resolveStyle(tween.EasingStyle),
		easingDirection = Easing.resolveDirection(tween.EasingDirection),
	}
end

local function applyOperator(operator: Types.ArithmeticOperator?, current: any, operand: any): any
	if not operator then
		return operand
	end

	local combined = Operations.tryApply(operator, current, operand)
	return if combined ~= nil then combined else operand
end

local function readCurrentProperty(object: Instance, propertyName: string): (boolean, any)
	return pcall(function(): any
		return (object :: any)[propertyName]
	end)
end

local function applyToServerTarget(
	object: Instance,
	parameters: Types.XFrameParameters,
	length: number,
	additiveTween: AdditiveTween.AdditiveTween,
	propertyOptions: AdditiveTween.TweenOptions,
	attributeOptions: AdditiveTween.TweenOptions
)
	local operator: Types.ArithmeticOperator? = parameters.operator
	local origin = parameters.properties.Origin

	if object:IsA("PVInstance") and (typeof(origin) == "CFrame" or typeof(origin) == "Vector3") then
		additiveTween:Tween(object, "CFrame", origin, operator, length, propertyOptions)
	end

	for propertyName, rawValue in parameters.properties do
		if propertyName == "Origin" then
			continue
		end

		local readable, current = readCurrentProperty(object, propertyName)
		if not readable then
			continue
		end

		local currentType = typeof(current)
		local value = coerceValue(currentType, rawValue)

		if TWEENABLE_TYPES[currentType] and length > 0 then
			additiveTween:Tween(object, propertyName, value, operator, length, propertyOptions)
		else
			local finalValue = applyOperator(operator, current, value)
			pcall(function()
				(object :: any)[propertyName] = finalValue
			end)
		end
	end

	for attributeName, rawValue in parameters.attributes do
		local current: any = object:GetAttribute(attributeName)
		local currentType = typeof(current)

		if TWEENABLE_TYPES[currentType] and length > 0 then
			additiveTween:Tween(object, attributeName, rawValue, operator, length, attributeOptions)
		else
			object:SetAttribute(attributeName, applyOperator(operator, current, rawValue))
		end
	end
end

local function runServer(xframe: Types.XFrameConfig, context: KeyframeTypes.ServerContext)
	local instance = xframe.instance
	local target = instance.Value
	if not target then
		return
	end

	local parameters = AttributeReader.readParameters(instance)
	local length = AttributeReader.readNumber(instance, "XFrame_Length") or 1
	local propertyOptions = buildTweenOptions(parameters, false, instance)
	local attributeOptions = buildTweenOptions(parameters, true, instance)

	for _, object in DescendantResolver.resolve(target, AttributeReader.readApplyToDescendants(instance)) do
		applyToServerTarget(object, parameters, length, context.additiveTween, propertyOptions, attributeOptions)
	end
end

-- Local timelines never tween or use operators, so the payload is only a target and plain values
local function marshal(xframe: Types.XFrameConfig, scope: Types.Scope): KeyframeTypes.Payload?
	if scope == "Global" then
		return nil
	end

	local instance = xframe.instance
	local target = instance.Value
	if not target then
		return nil
	end

	local violation = Capabilities.findLocalViolation(FUNCTION_NAME, target, instance)
	if violation then
		warn(`[OpenTimelines] {instance:GetFullName()} skipped: {violation}`)
		return nil
	end

	return {
		target = target,
		applyToDescendants = AttributeReader.readApplyToDescendants(instance),
		properties = AttributeReader.readParameters(instance).properties,
	}
end

local function runClient(payload: KeyframeTypes.Payload)
	local target = payload.target
	local properties = payload.properties
	if typeof(target) ~= "Instance" or typeof(properties) ~= "table" then
		return
	end

	local applyToDescendants: Types.ApplyToDescendants = if typeof(payload.applyToDescendants) == "NumberRange"
		then payload.applyToDescendants
		else payload.applyToDescendants == true

	-- The class and property restrictions are re-checked here because descendants can differ from the root target
	for _, object in DescendantResolver.resolve(target, applyToDescendants) do
		if Capabilities.isInstanceForbiddenLocally(FUNCTION_NAME, object) then
			continue
		end

		for propertyName, rawValue in properties do
			if typeof(propertyName) ~= "string" or Capabilities.isPropertyForbiddenLocally(FUNCTION_NAME, propertyName) then
				continue
			end

			local readable, current = readCurrentProperty(object, propertyName)
			if readable then
				local value = coerceValue(typeof(current), rawValue)
				pcall(function()
					(object :: any)[propertyName] = value
				end)
			end
		end
	end
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = FUNCTION_NAME,
	runServer = runServer,
	marshal = marshal,
	runClient = runClient,
}

--< EXPORTS >--
return definition
