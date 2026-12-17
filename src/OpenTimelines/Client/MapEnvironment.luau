--!strict

--[[
	MapEnvironment.new(options?) shows the running map's Settings.Lighting and Settings.MapUI on this client, the way
	FE2 does: Lighting attributes become Lighting properties, PostEffect / Sky / Atmosphere children replace Lighting's
	own, Clouds go under Terrain, and MapUI is cloned into the PlayerGui. Later changes to those originals, whether a
	server timeline (replicated) or a local timeline made them, are copied across, and everything is put back when the
	map ends.
		:Start()        follows the server's active map (OpenTimelinesRemotes.ActiveMap); yields until the remotes exist
		:SetMap(map?)   shows a map directly instead
		:Destroy()
	Options: guiParent, where the MapUI copy goes (defaults to the local player's PlayerGui).
	Settings.Lighting with UseCurrentLighting = true leaves lighting untouched; MapUI is still shown.
]]

--< IMPORTS / SERVICES >--
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require("../Constants")
local Janitor = require("../Util/Janitor")

--< TYPES / INTERFACES >--
export type MapEnvironmentOptions = {
	guiParent: Instance?,
}

type SavedChild = {
	instance: Instance,
	parent: Instance,
}

type MapEnvironmentFields = {
	_options: MapEnvironmentOptions,
	_map: Instance?,
	_mapJanitor: Janitor.Janitor,
	_janitor: Janitor.Janitor,
	_savedLighting: { [string]: any },
	_savedChildren: { SavedChild },
	_copies: { Instance },
	_refreshQueued: boolean,
	_destroyed: boolean,
}

--< CONFIG / CONSTANTS >--
local LIGHTING_PROPERTIES: { string } = {
	"Ambient", "Brightness", "ClockTime", "ColorShift_Bottom", "ColorShift_Top", "EnvironmentDiffuseScale",
	"EnvironmentSpecularScale", "ExposureCompensation", "FogColor", "FogEnd", "FogStart", "GeographicLatitude",
	"OutdoorAmbient", "ShadowSoftness",
}
local IGNORED_PROPERTIES: { [string]: boolean } = { Parent = true, Name = true, Archivable = true }

--< STATE / VARIABLES >--
local MapEnvironment = {}
MapEnvironment.__index = MapEnvironment

export type MapEnvironment = typeof(setmetatable({} :: MapEnvironmentFields, MapEnvironment))

--< CORE LOGIC / FUNCTIONS >--
local function isLightingEffect(instance: Instance): boolean
	return instance:IsA("PostEffect") or instance:IsA("Sky") or instance:IsA("Atmosphere")
end

local function writeProperty(target: Instance, property: string, value: any)
	pcall(function()
		(target :: any)[property] = value
	end)
end

local function applyLightingAttribute(name: string, value: any)
	if name == "TimeOfDay" or table.find(LIGHTING_PROPERTIES, name) then
		writeProperty(Lighting, name, value)
	end
end

function MapEnvironment.new(options: MapEnvironmentOptions?): MapEnvironment
	local fields: MapEnvironmentFields = {
		_options = options or {},
		_map = nil,
		_mapJanitor = Janitor.new(),
		_janitor = Janitor.new(),
		_savedLighting = {},
		_savedChildren = {},
		_copies = {},
		_refreshQueued = false,
		_destroyed = false,
	}
	return setmetatable(fields, MapEnvironment)
end

local function setAside(self: MapEnvironment, instance: Instance)
	local parent = instance.Parent
	if parent then
		table.insert(self._savedChildren, { instance = instance, parent = parent })
		instance.Parent = nil
	end
end

local function queueRefresh(self: MapEnvironment)
	if self._refreshQueued or self._destroyed then
		return
	end
	self._refreshQueued = true
	task.defer(function()
		self._refreshQueued = false
		if not self._destroyed then
			self:SetMap(self._map, true)
		end
	end)
end

-- Each copy follows its original property by property, so tweens and sets made by timelines show up live
local function mirror(self: MapEnvironment, original: Instance, copy: Instance)
	local janitor = self._mapJanitor
	if not original:IsA("ValueBase") then
		janitor:Give(original.Changed:Connect(function(property: string)
			if not IGNORED_PROPERTIES[property] then
				local ok, value = pcall(function(): any
					return (original :: any)[property]
				end)
				if ok then
					writeProperty(copy, property, value)
				end
			end
		end))
	end
	janitor:Give(original.AttributeChanged:Connect(function(attribute: string)
		copy:SetAttribute(attribute, original:GetAttribute(attribute))
	end))

	local originalChildren = original:GetChildren()
	local copyChildren = copy:GetChildren()
	for index, child in originalChildren do
		local copyChild = copyChildren[index]
		if copyChild and copyChild.ClassName == child.ClassName and copyChild.Name == child.Name then
			mirror(self, child, copyChild)
		end
	end
end

local function cloneMirrored(self: MapEnvironment, original: Instance, parent: Instance): Instance?
	local wasArchivable = original.Archivable
	original.Archivable = true
	local copy = original:Clone()
	original.Archivable = wasArchivable
	if not copy then
		return nil
	end
	copy.Archivable = false
	mirror(self, original, copy)
	copy.Parent = parent
	table.insert(self._copies, copy)
	return copy
end

function MapEnvironment._applyLighting(self: MapEnvironment, config: Instance)
	for _, property in LIGHTING_PROPERTIES do
		local ok, value = pcall(function(): any
			return (Lighting :: any)[property]
		end)
		if ok then
			self._savedLighting[property] = value
		end
	end

	local terrain = workspace:FindFirstChildOfClass("Terrain")
	local hasClouds = config:FindFirstChildOfClass("Clouds") ~= nil
	for _, child in Lighting:GetChildren() do
		if isLightingEffect(child) then
			setAside(self, child)
		end
	end
	if terrain and hasClouds then
		for _, child in terrain:GetChildren() do
			if child:IsA("Clouds") then
				setAside(self, child)
			end
		end
	end

	-- TimeOfDay first so an explicit ClockTime attribute, applied after it, has the final say
	local timeOfDay = config:GetAttribute("TimeOfDay")
	if timeOfDay ~= nil then
		applyLightingAttribute("TimeOfDay", timeOfDay)
	end
	for name, value in config:GetAttributes() do
		if name ~= "TimeOfDay" then
			applyLightingAttribute(name, value)
		end
	end
	self._mapJanitor:Give(config.AttributeChanged:Connect(function(name: string)
		if name == "UseCurrentLighting" then
			queueRefresh(self)
			return
		end
		local value = config:GetAttribute(name)
		if value ~= nil then
			applyLightingAttribute(name, value)
		end
	end))

	for _, child in config:GetChildren() do
		if isLightingEffect(child) then
			cloneMirrored(self, child, Lighting)
		elseif child:IsA("Clouds") and terrain then
			cloneMirrored(self, child, terrain)
		end
	end
	self._mapJanitor:Give(config.ChildAdded:Connect(function()
		queueRefresh(self)
	end))
	self._mapJanitor:Give(config.ChildRemoved:Connect(function()
		queueRefresh(self)
	end))
end

local function guiParent(self: MapEnvironment): Instance?
	local configured = self._options.guiParent
	if configured then
		return configured
	end
	local player = Players.LocalPlayer
	return if player then player:FindFirstChildOfClass("PlayerGui") else nil
end

function MapEnvironment._applyMapUI(self: MapEnvironment, mapUI: Instance)
	local parent = guiParent(self)
	if not parent then
		return
	end
	local copy = cloneMirrored(self, mapUI, parent)
	if copy and copy:IsA("ScreenGui") then
		copy.ResetOnSpawn = false
	end
	self._mapJanitor:Give(mapUI.DescendantAdded:Connect(function()
		queueRefresh(self)
	end))
	self._mapJanitor:Give(mapUI.DescendantRemoving:Connect(function()
		queueRefresh(self)
	end))
end

function MapEnvironment._restore(self: MapEnvironment)
	self._mapJanitor:Cleanup()
	for _, copy in self._copies do
		copy:Destroy()
	end
	table.clear(self._copies)
	for property, value in self._savedLighting do
		writeProperty(Lighting, property, value)
	end
	table.clear(self._savedLighting)
	for _, saved in self._savedChildren do
		saved.instance.Parent = saved.parent
	end
	table.clear(self._savedChildren)
end

-- Settings may stream in or be edited after the map starts, so its arrival and changes trigger a rebuild
function MapEnvironment.SetMap(self: MapEnvironment, map: Instance?, force: boolean?)
	if self._destroyed or (map == self._map and not force) then
		return
	end
	self:_restore()
	self._map = map
	if not map or not map.Parent then
		return
	end

	self._mapJanitor:Give(map.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Settings" then
			queueRefresh(self)
		end
	end))
	local settings = map:FindFirstChild("Settings")
	if not settings then
		return
	end
	self._mapJanitor:Give(settings.ChildAdded:Connect(function()
		queueRefresh(self)
	end))
	self._mapJanitor:Give(settings.ChildRemoved:Connect(function()
		queueRefresh(self)
	end))

	local config = settings:FindFirstChild("Lighting")
	if config and config:GetAttribute("UseCurrentLighting") ~= true then
		self:_applyLighting(config)
	elseif config then
		self._mapJanitor:Give(config.AttributeChanged:Connect(function(name: string)
			if name == "UseCurrentLighting" then
				queueRefresh(self)
			end
		end))
	end
	local mapUI = settings:FindFirstChild("MapUI")
	if mapUI and mapUI:IsA("ScreenGui") then
		self:_applyMapUI(mapUI)
	end
end

function MapEnvironment.Start(self: MapEnvironment)
	local folder = ReplicatedStorage:WaitForChild(Constants.RemotesFolderName)
	local activeMap = folder:WaitForChild(Constants.ActiveMapName) :: ObjectValue
	if self._destroyed then
		return
	end
	self._janitor:Give(activeMap:GetPropertyChangedSignal("Value"):Connect(function()
		self:SetMap(activeMap.Value)
	end))
	self:SetMap(activeMap.Value)
end

function MapEnvironment.Destroy(self: MapEnvironment)
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Destroy()
	self:_restore()
	self._mapJanitor:Destroy()
	self._map = nil
end

--< EXPORTS >--
return MapEnvironment
