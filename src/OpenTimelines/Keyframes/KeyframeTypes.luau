--!strict

--< IMPORTS / SERVICES >--
local AdditiveTween = require("../Util/AdditiveTween")
local Types = require("../Types")

--< TYPES / INTERFACES >--
export type Payload = { [string]: any }

export type ServerContext = {
	player: Player?,
	additiveTween: AdditiveTween.AdditiveTween,
	getRecipients: () -> { Player },
}

-- A definition fills only the stages its function uses
export type KeyframeDefinition = {
	name: string,
	runServer: ((xframe: Types.XFrameConfig, context: ServerContext) -> ())?,
	evaluate: ((xframe: Types.XFrameConfig) -> boolean)?,
	marshal: ((xframe: Types.XFrameConfig, scope: Types.Scope) -> Payload?)?,
	prepareForPlayer: ((payload: Payload, player: Player) -> Payload?)?,
	runClient: ((payload: Payload) -> ())?,
	resetClient: (() -> ())?,
}

--< EXPORTS >--
return {}
