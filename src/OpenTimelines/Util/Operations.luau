--!strict

--< IMPORTS / SERVICES >--
local Types = require("../Types")

--< TYPES / INTERFACES >--
type BinaryOperation = (a: any, b: any) -> any

--< CONFIG / CONSTANTS >--
local function rotationOf(cframe: CFrame): CFrame
	return cframe - cframe.Position
end

local ARITHMETIC: { [string]: BinaryOperation } = {
	["+"] = function(a: any, b: any): any
		-- CFrame addition offsets position in world space while composing rotation
		if typeof(a) == "CFrame" and typeof(b) == "CFrame" then
			return CFrame.new(a.Position + b.Position) * (rotationOf(a) * rotationOf(b))
		end
		return a + b
	end,

	["-"] = function(a: any, b: any): any
		if typeof(a) == "CFrame" and typeof(b) == "CFrame" then
			return CFrame.new(a.Position - b.Position) * (rotationOf(a) * rotationOf(b):Inverse())
		end
		return a - b
	end,

	["*"] = function(a: any, b: any): any
		return a * b
	end,

	["/"] = function(a: any, b: any): any
		return a / b
	end,
}

local COMPARISONS: { [string]: (a: any, b: any) -> boolean } = {
	[">"] = function(a: any, b: any): boolean
		return a > b
	end,

	["<"] = function(a: any, b: any): boolean
		return a < b
	end,

	[">="] = function(a: any, b: any): boolean
		return a >= b
	end,

	["<="] = function(a: any, b: any): boolean
		return a <= b
	end,

	["=="] = function(a: any, b: any): boolean
		return a == b
	end,

	["~="] = function(a: any, b: any): boolean
		return a ~= b
	end,
}

table.freeze(ARITHMETIC)
table.freeze(COMPARISONS)

--< CORE LOGIC / FUNCTIONS >--
local Operations = {
	Arithmetic = ARITHMETIC,
	Comparisons = COMPARISONS,
}

-- Returns nil when the operands cannot be combined, so callers can fall back to a plain set
function Operations.tryApply(operator: Types.ArithmeticOperator, current: any, operand: any): any?
	local ok, result = pcall(ARITHMETIC[operator], current, operand)
	if ok then
		return result
	end
	return nil
end

-- Returns nil when the operands are not comparable (for example number against string)
function Operations.tryCompare(operator: Types.RelationalOperator, current: any, expected: any): boolean?
	local ok, result = pcall(COMPARISONS[operator], current, expected)
	if ok then
		return result
	end
	return nil
end

--< EXPORTS >--
return Operations
