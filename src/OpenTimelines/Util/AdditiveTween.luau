--!strict

--[[
	AdditiveTween: concurrent tweens on one (object, property) pair are summed onto a base value.

	Operators passed to :Tween
		nil  set toward an absolute goal
		"+"  goal is a contribution; Vector3 on a CFrame is a world-space offset
		"-"  negated contribution
		"*"  Vector3 on a CFrame is a local-space offset; numeric types scale the base
		"/"  inverse of "*"

	Options
		isAttribute  tween an attribute instead of a property
		repeatCount  extra cycles after the first; negative repeats forever
		reverses     play each cycle forward then backward
		delayTime    seconds before the tween starts
		easingStyle / easingDirection  EnumItem or enum name; defaults to Sine / InOut
		source       identity of the caller (an XFrame); replaces that source's still-running tween instead of stacking
]]

--< IMPORTS / SERVICES >--
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Constants = require("../Constants")
local Easing = require("./Easing")
local Types = require("../Types")

--< TYPES / INTERFACES >--
export type TweenOptions = {
	isAttribute: boolean?,
	repeatCount: number?,
	reverses: boolean?,
	delayTime: number?,
	easingStyle: (Enum.EasingStyle | string)?,
	easingDirection: (Enum.EasingDirection | string)?,
	source: Instance?,
}

type ActiveTween = {
	source: Instance?,
	elapsed: number,
	duration: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	delayTime: number,
	repeatCount: number,
	reverses: boolean,
	fullDelta: any,
	currentDelta: any,
	posFullDelta: Vector3,
	posCurrent: Vector3,
	rotFullDelta: CFrame,
	rotCurrent: CFrame,
	fullValue: any,
	currentValue: any,
}

type PropertyEntry = {
	propertyName: string,
	isAttribute: boolean,
	propertyType: string,
	isModelCFrame: boolean,
	base: any,
	tweens: { ActiveTween },
	isUpdating: boolean,
}

type AdditiveTweenFields = {
	_state: { [Instance]: { [string]: PropertyEntry } },
	_connection: RBXScriptConnection?,
}

--< STATE / VARIABLES >--
local AdditiveTween = {}
AdditiveTween.__index = AdditiveTween

export type AdditiveTween = typeof(setmetatable({} :: AdditiveTweenFields, AdditiveTween))

--< CORE LOGIC / FUNCTIONS >--
local function getValue(object: Instance, entry: PropertyEntry): any
	if entry.isAttribute then
		return object:GetAttribute(entry.propertyName)
	end
	if entry.isModelCFrame then
		return (object :: Model):GetPivot()
	end
	return (object :: any)[entry.propertyName]
end

local function setValue(object: Instance, entry: PropertyEntry, value: any)
	entry.isUpdating = true
	if entry.isAttribute then
		object:SetAttribute(entry.propertyName, value)
	elseif entry.isModelCFrame then
		pcall((object :: Model).PivotTo, object :: Model, value)
	else
		pcall(function()
			(object :: any)[entry.propertyName] = value
		end)
	end
	entry.isUpdating = false
end

local function stateKey(propertyName: string, isAttribute: boolean): string
	return if isAttribute then `@attr:{propertyName}` else propertyName
end

local function lerpNumberSequence(base: NumberSequence, goal: NumberSequence, alpha: number): NumberSequence
	local count = math.max(#base.Keypoints, #goal.Keypoints)
	local points: { NumberSequenceKeypoint } = {}

	for index = 1, count do
		local from = base.Keypoints[math.min(index, #base.Keypoints)]
		local to = goal.Keypoints[math.min(index, #goal.Keypoints)]
		table.insert(
			points,
			NumberSequenceKeypoint.new(
				from.Time + (to.Time - from.Time) * alpha,
				from.Value + (to.Value - from.Value) * alpha,
				from.Envelope + (to.Envelope - from.Envelope) * alpha
			)
		)
	end

	return NumberSequence.new(points)
end

local function lerpColorSequence(base: ColorSequence, goal: ColorSequence, alpha: number): ColorSequence
	local count = math.max(#base.Keypoints, #goal.Keypoints)
	local points: { ColorSequenceKeypoint } = {}

	for index = 1, count do
		local from = base.Keypoints[math.min(index, #base.Keypoints)]
		local to = goal.Keypoints[math.min(index, #goal.Keypoints)]
		table.insert(
			points,
			ColorSequenceKeypoint.new(from.Time + (to.Time - from.Time) * alpha, from.Value:Lerp(to.Value, alpha))
		)
	end

	return ColorSequence.new(points)
end

local function scaleDelta(target: any, alpha: number, propertyType: string): any
	if propertyType == "number" or propertyType == "Vector2" or propertyType == "Vector3" then
		return target * alpha
	end
	if propertyType == "Color3" then
		return Color3.new(target.R * alpha, target.G * alpha, target.B * alpha)
	end
	if propertyType == "UDim" then
		return UDim.new(target.Scale * alpha, target.Offset * alpha)
	end
	if propertyType == "UDim2" then
		return UDim2.new(
			target.X.Scale * alpha,
			target.X.Offset * alpha,
			target.Y.Scale * alpha,
			target.Y.Offset * alpha
		)
	end
	if propertyType == "NumberRange" then
		return NumberRange.new(target.Min * alpha, target.Max * alpha)
	end

	local ok, scaled = pcall(function()
		return target * alpha
	end)
	return if ok then scaled else target
end

local function addDelta(a: any, b: any, propertyType: string): any
	if propertyType == "Color3" then
		return Color3.new(a.R + b.R, a.G + b.G, a.B + b.B)
	end
	if propertyType == "UDim" then
		return UDim.new(a.Scale + b.Scale, a.Offset + b.Offset)
	end
	if propertyType == "NumberRange" then
		return NumberRange.new(a.Min + b.Min, a.Max + b.Max)
	end
	return a + b
end

local function negateDelta(a: any, propertyType: string): any
	if propertyType == "Color3" then
		return Color3.new(-a.R, -a.G, -a.B)
	end
	if propertyType == "UDim" then
		return UDim.new(-a.Scale, -a.Offset)
	end
	if propertyType == "NumberRange" then
		return NumberRange.new(-a.Min, -a.Max)
	end
	return -a
end

-- Splits a CFrame goal into a world-position channel and a composed rotation channel
local function computeCFrameDelta(base: CFrame, goal: any, operator: Types.ArithmeticOperator?): (Vector3, CFrame)
	local goalIsCFrame = typeof(goal) == "CFrame"
	local goalIsVector = typeof(goal) == "Vector3"
	if not (goalIsCFrame or goalIsVector) then
		return Vector3.zero, CFrame.identity
	end

	local basePosition = base.Position
	local baseRotation = base - basePosition

	if operator == nil then
		local target: CFrame = if goalIsCFrame then goal else CFrame.new(goal) * baseRotation
		local rotationDelta = baseRotation:Inverse() * (target - target.Position)
		return target.Position - basePosition, rotationDelta
	end

	local goalRotation: CFrame = if goalIsCFrame then goal - goal.Position else CFrame.identity
	local goalOffset: Vector3 = if goalIsCFrame then goal.Position else goal

	if operator == "+" then
		return goalOffset, goalRotation
	elseif operator == "-" then
		return -goalOffset, goalRotation:Inverse()
	elseif operator == "*" then
		return baseRotation:VectorToWorldSpace(goalOffset), goalRotation
	end

	return -baseRotation:VectorToWorldSpace(goalOffset), goalRotation:Inverse()
end

local function computeFullDelta(base: any, goal: any, operator: Types.ArithmeticOperator?, propertyType: string): any
	if operator == nil then
		if propertyType == "NumberSequence" or propertyType == "ColorSequence" then
			return goal
		end
		return addDelta(goal, negateDelta(base, propertyType), propertyType)
	end

	local isScalable = propertyType == "number" or propertyType == "Vector2" or propertyType == "Vector3"

	if operator == "+" then
		return goal
	elseif operator == "-" then
		return negateDelta(goal, propertyType)
	elseif operator == "*" then
		return if isScalable then base * goal - base else goal
	end

	return if isScalable then base / goal - base else negateDelta(goal, propertyType)
end

local function foldFinishedTween(entry: PropertyEntry, tween: ActiveTween)
	-- A reversing tween ends where it began, so it adds nothing to the base
	if tween.reverses then
		return
	end

	local propertyType = entry.propertyType
	if propertyType == "CFrame" then
		local base: CFrame = entry.base
		entry.base = CFrame.new(base.Position + tween.posFullDelta) * ((base - base.Position) * tween.rotFullDelta)
	elseif propertyType == "NumberSequence" or propertyType == "ColorSequence" then
		entry.base = tween.fullValue
	else
		entry.base = addDelta(entry.base, tween.fullDelta, propertyType)
	end
end

-- A repeating timeline restarting an XFrame must not stack it on its own still-running tween
local function replaceSameSource(entry: PropertyEntry, source: Instance?)
	if source == nil then
		return
	end

	for index = #entry.tweens, 1, -1 do
		local tween = entry.tweens[index]
		if tween.source == source then
			table.remove(entry.tweens, index)
			-- An endless tween rests at its start value between cycles, so it leaves nothing behind
			if tween.repeatCount >= 0 then
				foldFinishedTween(entry, tween)
			end
		end
	end
end

local function recalculate(object: Instance, entry: PropertyEntry)
	if entry.isUpdating then
		return
	end

	local propertyType = entry.propertyType
	local finalValue: any

	if propertyType == "CFrame" then
		local base: CFrame = entry.base
		local basePosition = base.Position
		local sumPosition = Vector3.zero
		local composedRotation = CFrame.identity

		for _, tween in entry.tweens do
			sumPosition += tween.posCurrent
			composedRotation *= tween.rotCurrent
		end

		finalValue = CFrame.new(basePosition + sumPosition) * (base - basePosition) * composedRotation
	elseif propertyType == "NumberSequence" or propertyType == "ColorSequence" then
		local latest = entry.tweens[#entry.tweens]
		finalValue = if latest then latest.currentValue else entry.base
	else
		finalValue = entry.base
		for _, tween in entry.tweens do
			finalValue = addDelta(finalValue, tween.currentDelta, propertyType)
		end
	end

	setValue(object, entry, finalValue)
end

local function computeRawAlpha(tween: ActiveTween): (number, boolean)
	local effectiveTime = tween.elapsed - tween.delayTime
	if effectiveTime <= 0 then
		return 0, false
	end

	local cycleDuration = tween.duration * (if tween.reverses then 2 else 1)
	local totalTime = if tween.repeatCount < 0 then math.huge else (1 + tween.repeatCount) * cycleDuration

	if effectiveTime >= totalTime then
		return (if tween.reverses then 0 else 1), true
	end

	local cycleTime = effectiveTime % cycleDuration
	if tween.reverses and cycleTime > tween.duration then
		return 1 - (cycleTime - tween.duration) / tween.duration, false
	end
	return cycleTime / tween.duration, false
end

local function advanceTween(entry: PropertyEntry, tween: ActiveTween, deltaTime: number): boolean
	tween.elapsed += deltaTime

	local rawAlpha, finished = computeRawAlpha(tween)
	local alpha = TweenService:GetValue(math.clamp(rawAlpha, 0, 1), tween.style, tween.direction)
	local propertyType = entry.propertyType

	if propertyType == "CFrame" then
		tween.posCurrent = tween.posFullDelta * alpha
		tween.rotCurrent = CFrame.identity:Lerp(tween.rotFullDelta, alpha)
	elseif propertyType == "NumberSequence" then
		tween.currentValue = lerpNumberSequence(entry.base, tween.fullValue, alpha)
	elseif propertyType == "ColorSequence" then
		tween.currentValue = lerpColorSequence(entry.base, tween.fullValue, alpha)
	else
		tween.currentDelta = scaleDelta(tween.fullDelta, alpha, propertyType)
	end

	return finished
end

local function stepEntry(object: Instance, objectState: { [string]: PropertyEntry }, key: string, entry: PropertyEntry, deltaTime: number)
	local finishedIndices: { number } = {}

	for index, tween in entry.tweens do
		if advanceTween(entry, tween, deltaTime) then
			table.insert(finishedIndices, index)
		end
	end

	recalculate(object, entry)

	if #finishedIndices == 0 then
		return
	end

	for position = #finishedIndices, 1, -1 do
		local tween = table.remove(entry.tweens, finishedIndices[position])
		if tween then
			foldFinishedTween(entry, tween)
		end
	end

	if #entry.tweens == 0 then
		setValue(object, entry, entry.base)
		objectState[key] = nil
	else
		recalculate(object, entry)
	end
end

local function step(self: AdditiveTween, deltaTime: number)
	for object, objectState in self._state do
		if not object.Parent then
			self._state[object] = nil
			continue
		end

		for key, entry in objectState do
			stepEntry(object, objectState, key, entry, deltaTime)
		end

		if next(objectState) == nil then
			self._state[object] = nil
		end
	end

	if next(self._state) == nil and self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

local function ensureConnection(self: AdditiveTween)
	if self._connection then
		return
	end

	self._connection = RunService.PreSimulation:Connect(function(deltaTime: number)
		step(self, deltaTime)
	end)
end

local function ensureEntry(self: AdditiveTween, object: Instance, propertyName: string, isAttribute: boolean): (PropertyEntry?, string)
	local objectState = self._state[object]
	if not objectState then
		objectState = {}
		self._state[object] = objectState
	end

	local key = stateKey(propertyName, isAttribute)
	local existing = objectState[key]
	if existing then
		return existing, key
	end

	local isModelCFrame = not isAttribute and propertyName == "CFrame" and object:IsA("Model")
	local entry: PropertyEntry = {
		propertyName = propertyName,
		isAttribute = isAttribute,
		propertyType = "nil",
		isModelCFrame = isModelCFrame,
		base = nil,
		tweens = {},
		isUpdating = false,
	}

	local ok, current = pcall(getValue, object, entry)
	if not ok or current == nil then
		if next(objectState) == nil then
			self._state[object] = nil
		end
		return nil, key
	end

	entry.propertyType = typeof(current)
	entry.base = current
	objectState[key] = entry
	return entry, key
end

function AdditiveTween.new(): AdditiveTween
	local fields: AdditiveTweenFields = {
		_state = {},
		_connection = nil,
	}
	return setmetatable(fields, AdditiveTween)
end

function AdditiveTween.Tween(
	self: AdditiveTween,
	object: Instance,
	propertyName: string,
	goal: any,
	operator: Types.ArithmeticOperator?,
	duration: number,
	options: TweenOptions?
)
	if not object.Parent then
		return
	end

	local settings: TweenOptions = options or {}
	local isAttribute = settings.isAttribute == true

	local entry, key = ensureEntry(self, object, propertyName, isAttribute)
	if not entry then
		if isAttribute then
			warn(`[OpenTimelines] Attribute "{propertyName}" on {object:GetFullName()} has no current value; tween skipped`)
		end
		return
	end

	replaceSameSource(entry, settings.source)

	local tween: ActiveTween = {
		source = settings.source,
		elapsed = 0,
		duration = math.max(duration, Constants.MinimumTweenDuration),
		style = Easing.resolveStyle(settings.easingStyle),
		direction = Easing.resolveDirection(settings.easingDirection),
		delayTime = math.max(settings.delayTime or 0, 0),
		repeatCount = settings.repeatCount or 0,
		reverses = settings.reverses == true,
		fullDelta = nil,
		currentDelta = nil,
		posFullDelta = Vector3.zero,
		posCurrent = Vector3.zero,
		rotFullDelta = CFrame.identity,
		rotCurrent = CFrame.identity,
		fullValue = nil,
		currentValue = entry.base,
	}

	local propertyType = entry.propertyType
	if propertyType == "CFrame" then
		tween.posFullDelta, tween.rotFullDelta = computeCFrameDelta(entry.base, goal, operator)
	elseif propertyType == "NumberSequence" or propertyType == "ColorSequence" then
		tween.fullValue = goal
	else
		tween.fullDelta = computeFullDelta(entry.base, goal, operator, propertyType)
		tween.currentDelta = scaleDelta(tween.fullDelta, 0, propertyType)
	end

	if duration <= 0 then
		foldFinishedTween(entry, tween)
		if #entry.tweens == 0 then
			setValue(object, entry, entry.base)
			local objectState = self._state[object]
			if objectState then
				objectState[key] = nil
				if next(objectState) == nil then
					self._state[object] = nil
				end
			end
		else
			recalculate(object, entry)
		end
		return
	end

	table.insert(entry.tweens, tween)
	ensureConnection(self)
end

function AdditiveTween.CancelObject(self: AdditiveTween, object: Instance)
	self._state[object] = nil

	if next(self._state) == nil and self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

function AdditiveTween.CancelAll(self: AdditiveTween)
	table.clear(self._state)

	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

function AdditiveTween.Destroy(self: AdditiveTween)
	self:CancelAll()
end

--< EXPORTS >--
return AdditiveTween
