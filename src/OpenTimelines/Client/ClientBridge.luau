--!strict

--< IMPORTS / SERVICES >--
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Capabilities = require("../Config/Capabilities")
local Constants = require("../Constants")
local Janitor = require("../Util/Janitor")
local KeyframeRegistry = require("../Keyframes/KeyframeRegistry")

--< TYPES / INTERFACES >--
type BridgeFields = {
	_janitor: Janitor.Janitor,
	_touchRemote: RemoteEvent,
}

--< STATE / VARIABLES >--
local ClientBridge = {}
ClientBridge.__index = ClientBridge

export type ClientBridge = typeof(setmetatable({} :: BridgeFields, ClientBridge))

--< CORE LOGIC / FUNCTIONS >--
local function waitForRemote(folder: Instance, name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

-- Only functions that execute on a client are accepted, whatever name the server sends
local function runKeyframe(functionName: unknown, payload: unknown)
	if typeof(functionName) ~= "string" or typeof(payload) ~= "table" then
		return
	end

	local capability = Capabilities.get(functionName)
	local definition = KeyframeRegistry.get(functionName)
	local runClient = if definition then definition.runClient else nil
	if not capability or not runClient then
		return
	end
	if capability.globalSite ~= "Client" and capability.localSite ~= "Client" then
		return
	end

	local ok, err = pcall(function(): boolean
		runClient(payload :: { [string]: any })
		return true
	end)
	if not ok then
		warn(`[OpenTimelines] Client keyframe {functionName} failed: {err}`)
	end
end

-- Blocks until the server has created the remotes
function ClientBridge.new(): ClientBridge
	local folder = ReplicatedStorage:WaitForChild(Constants.RemotesFolderName)
	local keyframeRemote = waitForRemote(folder, Constants.KeyframeRemoteName)
	local resetRemote = waitForRemote(folder, Constants.ResetRemoteName)

	local fields: BridgeFields = {
		_janitor = Janitor.new(),
		_touchRemote = waitForRemote(folder, Constants.TouchRemoteName),
	}

	fields._janitor:Give(keyframeRemote.OnClientEvent:Connect(runKeyframe))
	fields._janitor:Give(resetRemote.OnClientEvent:Connect(function()
		KeyframeRegistry.resetClient()
	end))

	return setmetatable(fields, ClientBridge)
end

function ClientBridge.ReportTouch(self: ClientBridge, part: BasePart)
	self._touchRemote:FireServer(part)
end

function ClientBridge.Destroy(self: ClientBridge)
	self._janitor:Destroy()
end

--< EXPORTS >--
return ClientBridge
