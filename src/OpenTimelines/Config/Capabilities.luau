--!strict

--< IMPORTS / SERVICES >--
local AttributeReader = require("../Util/AttributeReader")
local Types = require("../Types")

--< TYPES / INTERFACES >--
type CapabilitySpec = {
	name: string,
	globalSite: Types.ExecutionSite,
	localSite: Types.ExecutionSite,
	localSupport: boolean,
	requiresTarget: boolean,
	legacy: boolean,
	localRestrictions: Types.LocalRestrictions?,
}

--< CONFIG / CONSTANTS >--
-- Mirrors the "Limited Local Functions" list in the FE2CM documentation
local SET_PROPERTIES_LOCAL_RESTRICTIONS: Types.LocalRestrictions = {
	forbiddenInstanceClasses = { "PVInstance", "BasePart", "GuiBase", "UIBase" },
	forbiddenProperties = { "Archivable", "Name", "Parent" },
	forbidOperator = true,
	forbidAttributes = true,
	forbidTweens = true,
}

local function capability(spec: CapabilitySpec): Types.KeyframeCapability
	return {
		name = spec.name,
		globalSite = spec.globalSite,
		localSite = spec.localSite,
		localSupport = spec.localSupport,
		requiresTarget = spec.requiresTarget,
		legacy = spec.legacy,
		localRestrictions = spec.localRestrictions,
	}
end

local CAPABILITIES: { [string]: Types.KeyframeCapability } = {
	SetWaterState = capability({
		name = "SetWaterState",
		globalSite = "Server",
		localSite = "Server",
		localSupport = false,
		requiresTarget = true,
		legacy = false,
	}),
	SetProperties = capability({
		name = "SetProperties",
		globalSite = "Server",
		localSite = "Client",
		localSupport = true,
		requiresTarget = true,
		legacy = false,
		localRestrictions = SET_PROPERTIES_LOCAL_RESTRICTIONS,
	}),
	Conditional = capability({
		name = "Conditional",
		globalSite = "Server",
		localSite = "Server",
		localSupport = true,
		requiresTarget = true,
		legacy = false,
	}),
	SetHumanoid = capability({
		name = "SetHumanoid",
		globalSite = "Server",
		localSite = "Server",
		localSupport = true,
		requiresTarget = false,
		legacy = false,
	}),
	Teleport = capability({
		name = "Teleport",
		globalSite = "Server",
		localSite = "Server",
		localSupport = true,
		requiresTarget = false,
		legacy = false,
	}),
	SetCamera = capability({
		name = "SetCamera",
		globalSite = "Client",
		localSite = "Client",
		localSupport = true,
		requiresTarget = false,
		legacy = false,
	}),
	ShakeCamera = capability({
		name = "ShakeCamera",
		globalSite = "Client",
		localSite = "Client",
		localSupport = true,
		requiresTarget = false,
		legacy = false,
	}),
	Alert = capability({
		name = "Alert",
		globalSite = "Client",
		localSite = "Client",
		localSupport = true,
		requiresTarget = false,
		legacy = false,
	}),

	Tween = capability({
		name = "Tween",
		globalSite = "Server",
		localSite = "Client",
		localSupport = true,
		requiresTarget = true,
		legacy = true,
		localRestrictions = SET_PROPERTIES_LOCAL_RESTRICTIONS,
	}),
	MovePart = capability({
		name = "MovePart",
		globalSite = "Server",
		localSite = "Server",
		localSupport = false,
		requiresTarget = true,
		legacy = true,
	}),
	Sound = capability({
		name = "Sound",
		globalSite = "Client",
		localSite = "Client",
		localSupport = true,
		requiresTarget = false,
		legacy = true,
	}),
}

table.freeze(CAPABILITIES)

--< CORE LOGIC / FUNCTIONS >--
local Capabilities = {}

function Capabilities.get(functionName: string): Types.KeyframeCapability?
	return CAPABILITIES[functionName]
end

function Capabilities.isKnown(functionName: string): boolean
	return CAPABILITIES[functionName] ~= nil
end

function Capabilities.canRunInScope(functionName: string, scope: Types.Scope): boolean
	local entry = CAPABILITIES[functionName]
	if not entry then
		return false
	end
	return scope == "Global" or entry.localSupport
end

-- Conditional always resolves to the server so branching stays authoritative
function Capabilities.resolveSite(functionName: string, scope: Types.Scope): Types.ExecutionSite?
	local entry = CAPABILITIES[functionName]
	if not entry or not Capabilities.canRunInScope(functionName, scope) then
		return nil
	end
	return if scope == "Global" then entry.globalSite else entry.localSite
end

function Capabilities.isInstanceForbiddenLocally(functionName: string, instance: Instance): boolean
	local entry = CAPABILITIES[functionName]
	local restrictions = if entry then entry.localRestrictions else nil
	if not restrictions then
		return false
	end

	for _, className in restrictions.forbiddenInstanceClasses do
		if instance:IsA(className) then
			return true
		end
	end
	return false
end

function Capabilities.isPropertyForbiddenLocally(functionName: string, propertyName: string): boolean
	local entry = CAPABILITIES[functionName]
	local restrictions = if entry then entry.localRestrictions else nil
	if not restrictions then
		return false
	end
	return table.find(restrictions.forbiddenProperties, propertyName) ~= nil
end

-- Returns a human-readable reason when a local XFrame breaks the restriction list
function Capabilities.findLocalViolation(functionName: string, target: Instance?, xframe: Instance): string?
	local entry = CAPABILITIES[functionName]
	local restrictions = if entry then entry.localRestrictions else nil
	if not restrictions then
		return nil
	end

	local parameters = AttributeReader.readParameters(xframe)

	if restrictions.forbidOperator and parameters.operator ~= nil then
		return "Operator is not permitted in local timelines"
	end
	if restrictions.forbidAttributes and next(parameters.attributes) ~= nil then
		return "Attribute_ changes are not permitted in local timelines"
	end
	if restrictions.forbidTweens and next(parameters.tween) ~= nil then
		return "Tween_ settings are not permitted in local timelines"
	end

	for _, forbiddenProperty in restrictions.forbiddenProperties do
		if parameters.properties[forbiddenProperty] ~= nil then
			return `Property_{forbiddenProperty} is not permitted in local timelines`
		end
	end

	if target and Capabilities.isInstanceForbiddenLocally(functionName, target) then
		return `{target.ClassName} targets are not permitted in local timelines`
	end

	return nil
end

--< EXPORTS >--
return Capabilities
