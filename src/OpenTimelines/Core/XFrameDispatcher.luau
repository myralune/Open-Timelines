--!strict

--[[
	XFrameDispatcher.create(options) returns the dispatch function a TimelineRunner expects.
		registry        TimelineRegistry used to resolve Conditional_Timeline targets
		additiveTween   AdditiveTween instance shared by server-side tweens
		sendToClient    delivers a marshalled payload to one player (implemented by the bridge)
		getPlayers      players that count as "everyone"; defaults to Players:GetPlayers()
]]

--< IMPORTS / SERVICES >--
local Players = game:GetService("Players")

local AdditiveTween = require("../Util/AdditiveTween")
local Capabilities = require("../Config/Capabilities")
local Constants = require("../Constants")
local KeyframeRegistry = require("../Keyframes/KeyframeRegistry")
local KeyframeTypes = require("../Keyframes/KeyframeTypes")
local TimelineRegistry = require("./TimelineRegistry")
local Types = require("../Types")

--< TYPES / INTERFACES >--
export type DispatcherOptions = {
	registry: TimelineRegistry.TimelineRegistry,
	additiveTween: AdditiveTween.AdditiveTween,
	sendToClient: (player: Player, functionName: string, payload: KeyframeTypes.Payload) -> (),
	getPlayers: (() -> { Player })?,
}

--< CORE LOGIC / FUNCTIONS >--
local XFrameDispatcher = {}

local function findBranchTarget(xframe: Types.XFrameConfig, registry: TimelineRegistry.TimelineRegistry): Types.TimelineConfig?
	local branch = xframe.instance:FindFirstChild(Constants.ConditionalTimelineName)
	local branchTarget = if branch and branch:IsA("ObjectValue") then branch.Value else nil
	if not branchTarget then
		return nil
	end
	return registry:GetByInstance(branchTarget)
end

function XFrameDispatcher.create(options: DispatcherOptions): Types.XFrameDispatcher
	local getPlayers: () -> { Player } = options.getPlayers or function(): { Player }
		return Players:GetPlayers()
	end
	local warnedInstances: { [Instance]: boolean } = {}

	local function warnOnce(xframe: Types.XFrameConfig, message: string)
		if warnedInstances[xframe.instance] then
			return
		end
		warnedInstances[xframe.instance] = true
		warn(`[OpenTimelines] {xframe.instance:GetFullName()}: {message}`)
	end

	local function relayToClients(
		run: Types.TimelineRun,
		xframe: Types.XFrameConfig,
		definition: KeyframeTypes.KeyframeDefinition,
		scope: Types.Scope
	)
		local marshal = definition.marshal
		if not marshal then
			return
		end

		local payload = marshal(xframe, scope)
		if not payload then
			return
		end

		local recipients: { Player } = if run.player then { run.player } else getPlayers()
		local prepareForPlayer = definition.prepareForPlayer

		for _, player in recipients do
			if prepareForPlayer then
				-- Preparation can yield on the text filter, so it never blocks the scheduler step
				task.spawn(function()
					local prepared = prepareForPlayer(payload, player)
					if prepared and player.Parent then
						options.sendToClient(player, xframe.functionName, prepared)
					end
				end)
			else
				options.sendToClient(player, xframe.functionName, payload)
			end
		end
	end

	return function(run: Types.TimelineRun, xframe: Types.XFrameConfig): Types.TimelineConfig?
		local functionName = xframe.functionName
		local definition = KeyframeRegistry.get(functionName)
		if functionName == "" or not definition then
			warnOnce(xframe, `unknown XFrame_Function "{functionName}"`)
			return nil
		end

		local scope: Types.Scope = if run.timeline.isLocal then "Local" else "Global"
		local site = Capabilities.resolveSite(functionName, scope)
		if not site then
			warnOnce(xframe, `{functionName} has no local support and was skipped`)
			return nil
		end

		local evaluate = definition.evaluate
		if evaluate then
			if evaluate(xframe) then
				return nil
			end
			return findBranchTarget(xframe, options.registry)
		end

		if site == "Server" then
			local runServer = definition.runServer
			if runServer then
				local context: KeyframeTypes.ServerContext = {
					player = run.player,
					additiveTween = options.additiveTween,
					getRecipients = function(): { Player }
						return if run.player then { run.player } else getPlayers()
					end,
				}
				runServer(xframe, context)
			end
		else
			relayToClients(run, xframe, definition, scope)
		end

		return nil
	end
end

--< EXPORTS >--
return XFrameDispatcher
