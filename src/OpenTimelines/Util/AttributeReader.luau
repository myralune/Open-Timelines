--!strict

--< IMPORTS / SERVICES >--
local Constants = require("../Constants")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local AttributeReader = {}

local function hasPrefix(value: string, prefix: string): boolean
	return string.sub(value, 1, #prefix) == prefix
end

function AttributeReader.readNumber(instance: Instance, attributeName: string): number?
	local value: unknown = instance:GetAttribute(attributeName)
	if typeof(value) == "number" then
		return value
	end
	if typeof(value) == "string" then
		return tonumber(value)
	end
	return nil
end

function AttributeReader.readString(instance: Instance, attributeName: string): string?
	local value: unknown = instance:GetAttribute(attributeName)
	if typeof(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

function AttributeReader.readBoolean(instance: Instance, attributeName: string): boolean
	return instance:GetAttribute(attributeName) == true
end

function AttributeReader.readApplyToDescendants(instance: Instance): Types.ApplyToDescendants
	local value: unknown = instance:GetAttribute("XFrame_ApplyToDescendants")
	if value == nil then
		value = instance:GetAttribute(Constants.ApplyToDescendantsLegacyName)
	end

	if typeof(value) == "NumberRange" then
		return value
	end
	return value == true
end

function AttributeReader.normalizeOperator(rawOperator: unknown): Types.ArithmeticOperator?
	if typeof(rawOperator) ~= "string" then
		return nil
	end

	local trimmed = string.gsub(rawOperator, "%s", "")
	if trimmed == "" or not Constants.ArithmeticOperators[trimmed] then
		return nil
	end
	return trimmed :: Types.ArithmeticOperator
end

function AttributeReader.readParameters(xframe: Instance): Types.XFrameParameters
	local properties: { [string]: any } = {}
	local attributes: { [string]: any } = {}
	local tween: { [string]: any } = {}

	for attributeName, attributeValue in xframe:GetAttributes() do
		if hasPrefix(attributeName, Constants.PropertyPrefix) then
			properties[string.sub(attributeName, #Constants.PropertyPrefix + 1)] = attributeValue
		elseif hasPrefix(attributeName, Constants.AttributePrefix) then
			attributes[string.sub(attributeName, #Constants.AttributePrefix + 1)] = attributeValue
		elseif hasPrefix(attributeName, Constants.TweenPrefix) then
			tween[string.sub(attributeName, #Constants.TweenPrefix + 1)] = attributeValue
		elseif Constants.LegacyTweenSettings[attributeName] then
			tween[attributeName] = attributeValue
		end
	end

	return {
		properties = properties,
		attributes = attributes,
		tween = tween,
		operator = AttributeReader.normalizeOperator(xframe:GetAttribute("Operator")),
	}
end

--< EXPORTS >--
return AttributeReader
