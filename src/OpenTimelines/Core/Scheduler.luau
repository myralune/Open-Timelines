--!strict

--< IMPORTS / SERVICES >--
local RunService = game:GetService("RunService")

--< TYPES / INTERFACES >--
export type StepCallback = (now: number) -> boolean

type SchedulerFields = {
	_onStep: StepCallback,
	_clock: () -> number,
	_connection: RBXScriptConnection?,
}

--< STATE / VARIABLES >--
local Scheduler = {}
Scheduler.__index = Scheduler

export type Scheduler = typeof(setmetatable({} :: SchedulerFields, Scheduler))

--< CORE LOGIC / FUNCTIONS >--
function Scheduler.new(onStep: StepCallback, clock: (() -> number)?): Scheduler
	local fields: SchedulerFields = {
		_onStep = onStep,
		_clock = clock or os.clock,
		_connection = nil,
	}
	return setmetatable(fields, Scheduler)
end

-- Connects on demand; the step callback returning false puts the scheduler back to sleep
function Scheduler.Wake(self: Scheduler)
	if self._connection then
		return
	end

	self._connection = RunService.Heartbeat:Connect(function()
		if not self._onStep(self._clock()) then
			self:Sleep()
		end
	end)
end

function Scheduler.Sleep(self: Scheduler)
	local connection = self._connection
	if connection then
		self._connection = nil
		connection:Disconnect()
	end
end

function Scheduler.IsAwake(self: Scheduler): boolean
	return self._connection ~= nil
end

function Scheduler.Destroy(self: Scheduler)
	self:Sleep()
end

--< EXPORTS >--
return Scheduler
