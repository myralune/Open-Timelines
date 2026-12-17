--!strict

--< IMPORTS / SERVICES >--
local Constants = require("../Constants")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CONFIG / CONSTANTS >--
local FORBIDDEN_PROPERTIES: { [string]: boolean } = {
	Parent = true,
	Name = true,
	Archivable = true,
	ClassName = true,
}

table.freeze(FORBIDDEN_PROPERTIES)

--< CORE LOGIC / FUNCTIONS >--
local function readProperties(instance: Instance): { [string]: any }
	local properties: { [string]: any } = {}

	for attributeName, value in instance:GetAttributes() do
		if string.sub(attributeName, 1, #Constants.PropertyPrefix) ~= Constants.PropertyPrefix then
			continue
		end

		local propertyName = string.sub(attributeName, #Constants.PropertyPrefix + 1)
		if not FORBIDDEN_PROPERTIES[propertyName] then
			properties[propertyName] = value
		end
	end

	return properties
end

local function applyToHumanoid(humanoid: Humanoid, properties: { [string]: any })
	for propertyName, value in properties do
		if propertyName == "Jump" then
			if value == true then
				humanoid.Jump = true
			end
		else
			pcall(function()
				(humanoid :: any)[propertyName] = value
			end)
		end
	end
end

-- Runs on the server so Health and WalkSpeed stay authoritative and replicate to every client
local function runServer(xframe: Types.XFrameConfig, context: KeyframeTypes.ServerContext)
	local properties = readProperties(xframe.instance)
	if next(properties) == nil then
		return
	end

	for _, player in context.getRecipients() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			applyToHumanoid(humanoid, properties)
		end
	end
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "SetHumanoid",
	runServer = runServer,
}

--< EXPORTS >--
return definition
