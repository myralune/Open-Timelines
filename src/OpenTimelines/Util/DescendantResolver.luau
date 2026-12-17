--!strict

--[[
	DescendantResolver.resolve(target, applyToDescendants)
		false      only the target
		true       the target and every descendant
		NumberRange  the target (when Min <= 0) plus descendants whose depth falls inside [Min, Max]
]]

--< IMPORTS / SERVICES >--
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local DescendantResolver = {}

local function resolveByDepth(target: Instance, range: NumberRange): { Instance }
	local resolved: { Instance } = {}
	if range.Min <= 0 then
		table.insert(resolved, target)
	end

	local maxDepth = math.floor(range.Max)
	local currentLevel: { Instance } = { target }

	for depth = 1, maxDepth do
		local nextLevel: { Instance } = {}
		for _, parent in currentLevel do
			for _, child in parent:GetChildren() do
				table.insert(nextLevel, child)
			end
		end

		if #nextLevel == 0 then
			break
		end

		if depth >= range.Min then
			table.move(nextLevel, 1, #nextLevel, #resolved + 1, resolved)
		end
		currentLevel = nextLevel
	end

	return resolved
end

function DescendantResolver.resolve(target: Instance, applyToDescendants: Types.ApplyToDescendants): { Instance }
	if typeof(applyToDescendants) == "NumberRange" then
		return resolveByDepth(target, applyToDescendants)
	end

	if applyToDescendants then
		local descendants = target:GetDescendants()
		table.insert(descendants, 1, target)
		return descendants
	end

	return { target }
end

--< EXPORTS >--
return DescendantResolver
