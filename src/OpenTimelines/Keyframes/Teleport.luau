--!strict

--< IMPORTS / SERVICES >--
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function resolveDestination(rootCFrame: CFrame, target: BasePart?, offset: Vector3?): CFrame?
	if target and offset then
		return target.CFrame * CFrame.new(offset)
	elseif offset then
		return rootCFrame + offset
	elseif target then
		return target.CFrame
	end
	return nil
end

local function runServer(xframe: Types.XFrameConfig, context: KeyframeTypes.ServerContext)
	local instance = xframe.instance
	local value = instance.Value
	local target = if value and value:IsA("BasePart") then value else nil

	local rawOffset: unknown = instance:GetAttribute("TranslateDestination")
	local offset = if typeof(rawOffset) == "Vector3" then rawOffset else nil

	for _, player in context.getRecipients() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			continue
		end

		local destination = resolveDestination(root.CFrame, target, offset)
		if destination then
			root.CFrame = destination
		end
	end
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "Teleport",
	runServer = runServer,
}

--< EXPORTS >--
return definition
