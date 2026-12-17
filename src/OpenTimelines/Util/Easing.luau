--!strict

--< IMPORTS / SERVICES >--
local Constants = require("../Constants")

--< CORE LOGIC / FUNCTIONS >--
local Easing = {}

local function findEnumItem(enumType: Enum, value: unknown): EnumItem?
	if typeof(value) == "EnumItem" then
		return if value.EnumType == enumType then value else nil
	end
	if typeof(value) ~= "string" then
		return nil
	end

	for _, item in enumType:GetEnumItems() do
		if item.Name == value then
			return item
		end
	end
	return nil
end

function Easing.isValidStyle(value: unknown): boolean
	return findEnumItem(Enum.EasingStyle :: any, value) ~= nil
end

function Easing.isValidDirection(value: unknown): boolean
	return findEnumItem(Enum.EasingDirection :: any, value) ~= nil
end

function Easing.resolveStyle(value: unknown): Enum.EasingStyle
	local item = findEnumItem(Enum.EasingStyle :: any, value)
	return if item then (item :: any) else Constants.DefaultEasingStyle
end

function Easing.resolveDirection(value: unknown): Enum.EasingDirection
	local item = findEnumItem(Enum.EasingDirection :: any, value)
	return if item then (item :: any) else Constants.DefaultEasingDirection
end

--< EXPORTS >--
return Easing
