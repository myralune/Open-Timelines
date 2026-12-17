--!strict

--< IMPORTS / SERVICES >--
local TextService = game:GetService("TextService")

--< STATE / VARIABLES >--
local broadcastCache: { [string]: string } = {}

--< CORE LOGIC / FUNCTIONS >--
local TextFilter = {}

-- Yields. Returns nil when filtering fails or the text was altered, so the caller drops the message
function TextFilter.filterForBroadcast(message: string, author: Player): string?
	local cached = broadcastCache[message]
	if cached then
		return cached
	end

	local ok, filtered = pcall(function(): string
		local result = TextService:FilterStringAsync(message, author.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)

	if not ok or filtered ~= message then
		return nil
	end

	broadcastCache[message] = filtered
	return filtered
end

--< EXPORTS >--
return TextFilter
