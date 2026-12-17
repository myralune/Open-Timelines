--!strict

--< TYPES / INTERFACES >--
type Destroyable = { Destroy: (any) -> () }
type Disconnectable = { Disconnect: (any) -> () }

export type Task = RBXScriptConnection | Instance | thread | (() -> ()) | Destroyable | Disconnectable

type JanitorFields = {
	_tasks: { Task },
	_cleaning: boolean,
}

--< STATE / VARIABLES >--
local Janitor = {}
Janitor.__index = Janitor

export type Janitor = typeof(setmetatable({} :: JanitorFields, Janitor))

--< CORE LOGIC / FUNCTIONS >--
local function disposeItem(item: Task): boolean
	local untyped: any = item
	local itemType = typeof(untyped)

	if itemType == "RBXScriptConnection" then
		untyped:Disconnect()
	elseif itemType == "Instance" then
		untyped:Destroy()
	elseif itemType == "function" then
		untyped()
	elseif itemType == "thread" then
		task.cancel(untyped)
	elseif itemType == "table" then
		local candidate: { Destroy: ((any) -> ())?, Disconnect: ((any) -> ())? } = untyped
		local destroy = candidate.Destroy
		local disconnect = candidate.Disconnect
		if destroy then
			destroy(candidate)
		elseif disconnect then
			disconnect(candidate)
		end
	end
	return true
end

function Janitor.new(): Janitor
	local fields: JanitorFields = {
		_tasks = {},
		_cleaning = false,
	}
	return setmetatable(fields, Janitor)
end

function Janitor.Give(self: Janitor, item: Task): Task
	-- An item given mid-cleanup would leak, so it is disposed immediately
	if self._cleaning then
		disposeItem(item)
		return item
	end

	table.insert(self._tasks, item)
	return item
end

function Janitor.Cleanup(self: Janitor)
	if self._cleaning then
		return
	end

	self._cleaning = true
	local pending = self._tasks
	self._tasks = {}

	for index = #pending, 1, -1 do
		local ok, err = pcall(disposeItem, pending[index])
		if not ok then
			warn(`[OpenTimelines] Janitor task failed: {err}`)
		end
	end

	self._cleaning = false
end

function Janitor.Destroy(self: Janitor)
	self:Cleanup()
end

--< EXPORTS >--
return Janitor
