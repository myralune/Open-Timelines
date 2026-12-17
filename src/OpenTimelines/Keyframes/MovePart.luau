--!strict

--< IMPORTS / SERVICES >--
local AdditiveTween = require("../Util/AdditiveTween")
local AttributeReader = require("../Util/AttributeReader")
local DescendantResolver = require("../Util/DescendantResolver")
local Easing = require("../Util/Easing")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function readEasing(instance: Instance, prefixedName: string, legacyName: string, fallback: string): unknown
	local value: unknown = instance:GetAttribute(prefixedName)
	if value == nil then
		value = instance:GetAttribute(legacyName)
	end
	return if value == nil then fallback else value
end

local function runServer(xframe: Types.XFrameConfig, context: KeyframeTypes.ServerContext)
	local instance = xframe.instance
	local target = instance.Value
	if not target then
		return
	end

	local translation: unknown = instance:GetAttribute("Translation")
	if typeof(translation) ~= "Vector3" then
		warn(`[OpenTimelines] MovePart {instance:GetFullName()}: Translation must be a Vector3`)
		return
	end

	local duration = AttributeReader.readNumber(instance, "XFrame_Length") or 1
	local operator: Types.ArithmeticOperator = if instance:GetAttribute("UseLocalSpace") == true then "*" else "+"

	local options: AdditiveTween.TweenOptions = {
		easingStyle = Easing.resolveStyle(readEasing(instance, "Tween_EasingStyle", "EasingStyle", "Linear")),
		easingDirection = Easing.resolveDirection(readEasing(instance, "Tween_EasingDirection", "EasingDirection", "InOut")),
	}

	for _, object in DescendantResolver.resolve(target, AttributeReader.readApplyToDescendants(instance)) do
		if object:IsA("Model") or object:IsA("BasePart") then
			context.additiveTween:Tween(object, "CFrame", translation, operator, duration, options)
		end
	end
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "MovePart",
	runServer = runServer,
}

--< EXPORTS >--
return definition
