--!strict

--[[
	ServerBridge options
		onTouchReport  called with the reporting player and the part the client named

	The remotes are created once and kept for the life of the place, so clients connect a single time
	even when a TimelinesServer is rebuilt every round. The ActiveMap ObjectValue beside them names the running map.
]]

--< IMPORTS / SERVICES >--
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require("../Constants")
local Janitor = require("../Util/Janitor")

--< TYPES / INTERFACES >--
export type ServerBridgeOptions = {
	onTouchReport: (player: Player, part: unknown) -> (),
}

type BridgeFields = {
	_keyframeRemote: RemoteEvent,
	_resetRemote: RemoteEvent,
	_activeMap: ObjectValue,
	_janitor: Janitor.Janitor,
}

--< STATE / VARIABLES >--
local ServerBridge = {}
ServerBridge.__index = ServerBridge

export type ServerBridge = typeof(setmetatable({} :: BridgeFields, ServerBridge))

--< CORE LOGIC / FUNCTIONS >--
local function getOrCreateRemote(folder: Folder, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function getOrCreateActiveMap(folder: Folder): ObjectValue
	local existing = folder:FindFirstChild(Constants.ActiveMapName)
	if existing and existing:IsA("ObjectValue") then
		return existing
	end

	local value = Instance.new("ObjectValue")
	value.Name = Constants.ActiveMapName
	value.Parent = folder
	return value
end

local function getOrCreateFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(Constants.RemotesFolderName)
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = Constants.RemotesFolderName
	folder.Parent = ReplicatedStorage
	return folder
end

function ServerBridge.new(options: ServerBridgeOptions): ServerBridge
	local folder = getOrCreateFolder()
	local touchRemote = getOrCreateRemote(folder, Constants.TouchRemoteName)

	local fields: BridgeFields = {
		_keyframeRemote = getOrCreateRemote(folder, Constants.KeyframeRemoteName),
		_resetRemote = getOrCreateRemote(folder, Constants.ResetRemoteName),
		_activeMap = getOrCreateActiveMap(folder),
		_janitor = Janitor.new(),
	}

	fields._janitor:Give(touchRemote.OnServerEvent:Connect(function(player: Player, part: unknown)
		options.onTouchReport(player, part)
	end))

	return setmetatable(fields, ServerBridge)
end

function ServerBridge.SendKeyframe(self: ServerBridge, player: Player, functionName: string, payload: { [string]: any })
	self._keyframeRemote:FireClient(player, functionName, payload)
end

function ServerBridge.ResetClients(self: ServerBridge)
	self._resetRemote:FireAllClients()
end

-- Clients showing map lighting and MapUI follow this value; clearing only our own map keeps a newer round's map intact
function ServerBridge.SetActiveMap(self: ServerBridge, map: Instance?)
	self._activeMap.Value = map
end

function ServerBridge.ClearActiveMap(self: ServerBridge, map: Instance)
	if self._activeMap.Value == map then
		self._activeMap.Value = nil
	end
end

function ServerBridge.Destroy(self: ServerBridge)
	self._janitor:Destroy()
end

--< EXPORTS >--
return ServerBridge
