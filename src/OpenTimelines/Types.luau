--!strict

--< TYPES / INTERFACES >--
export type Scope = "Global" | "Local"
export type ExecutionSite = "Server" | "Client"
export type RunPhase = "Delay" | "Frames" | "Fill"
export type IssueSeverity = "Error" | "Warning"

export type ArithmeticOperator = "+" | "-" | "*" | "/"
export type RelationalOperator = "==" | "~=" | ">" | ">=" | "<" | "<="
export type WaterState = "water" | "acid" | "lava"

export type ApplyToDescendants = boolean | NumberRange

export type XFrameConfig = {
	instance: ObjectValue,
	functionName: string,
	timestamp: number,
	length: number,
	priority: number,
}

export type TimelineConfig = {
	instance: Configuration,
	name: string,
	isLocal: boolean,
	runsOnStart: boolean,
	delay: number,
	button: number?,
	triggerTimeline: string?,
	touchPartName: string?,
	localTouchPartName: string?,
	dormant: boolean,
	localDormant: boolean,
	touchDebounceAttribute: number?,
	touchCooldown: number,
	repeatOnCompletion: boolean,
	xframes: { XFrameConfig },
	duration: number,
}

export type XFrameParameters = {
	properties: { [string]: any },
	attributes: { [string]: any },
	tween: { [string]: any },
	operator: ArithmeticOperator?,
}

export type TweenSettings = {
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	delayTime: number,
	repeatCount: number,
	reverses: boolean,
}

export type LocalRestrictions = {
	forbiddenInstanceClasses: { string },
	forbiddenProperties: { string },
	forbidOperator: boolean,
	forbidAttributes: boolean,
	forbidTweens: boolean,
}

export type KeyframeCapability = {
	name: string,
	globalSite: ExecutionSite,
	localSite: ExecutionSite,
	localSupport: boolean,
	requiresTarget: boolean,
	legacy: boolean,
	localRestrictions: LocalRestrictions?,
}

export type TimelineRun = {
	id: string,
	timeline: TimelineConfig,
	player: Player?,
	phase: RunPhase,
	nextIndex: number,
	cycleStart: number,
	timeOffset: number,
	isPaused: boolean,
	pausedAt: number,
	conditionalFailed: boolean,
}

-- Returns the timeline to branch to when a Conditional fails, otherwise nil
export type XFrameDispatcher = (run: TimelineRun, xframe: XFrameConfig) -> TimelineConfig?

export type ValidationIssue = {
	instance: Instance,
	severity: IssueSeverity,
	message: string,
}

export type ValidatorOptions = {
	buttonExists: ((buttonNumber: number) -> boolean)?,
}

--< EXPORTS >--
return {}
