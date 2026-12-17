--!strict

--< IMPORTS / SERVICES >--
local Constants = require("../Constants")
local KeyframeTypes = require("./KeyframeTypes")
local Operations = require("../Util/Operations")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function hasPrefix(value: string, prefix: string): boolean
	return string.sub(value, 1, #prefix) == prefix
end

local function isRelationalOperator(value: unknown): boolean
	return typeof(value) == "string" and Constants.RelationalOperators[value] == true
end

-- Returns true when the timeline should keep going
local function evaluate(xframe: Types.XFrameConfig): boolean
	local instance = xframe.instance
	local target = instance.Value
	if not target then
		return false
	end

	local relational: unknown = instance:GetAttribute("RelationalOperator")
	if not isRelationalOperator(relational) then
		return true
	end
	local operator: Types.RelationalOperator = relational :: Types.RelationalOperator

	for attributeName, expected in instance:GetAttributes() do
		local current: any
		if hasPrefix(attributeName, Constants.PropertyPrefix) then
			local propertyName = string.sub(attributeName, #Constants.PropertyPrefix + 1)
			local readable, value = pcall(function(): any
				return (target :: any)[propertyName]
			end)
			if not readable then
				continue
			end
			current = value
		elseif hasPrefix(attributeName, Constants.AttributePrefix) then
			current = target:GetAttribute(string.sub(attributeName, #Constants.AttributePrefix + 1))
		else
			continue
		end

		local result = Operations.tryCompare(operator, current, expected)
		if result == nil then
			warn(`[OpenTimelines] Conditional {instance:GetFullName()} compared incompatible values`)
			return true
		end
		return result
	end

	return true
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "Conditional",
	evaluate = evaluate,
}

--< EXPORTS >--
return definition
