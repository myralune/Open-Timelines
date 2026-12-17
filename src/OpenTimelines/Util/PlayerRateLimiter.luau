--!strict

--< TYPES / INTERFACES >--
type Bucket = {
	tokens: number,
	lastRefill: number,
}

type LimiterFields = {
	_ratePerSecond: number,
	_capacity: number,
	_clock: () -> number,
	_buckets: { [Player]: Bucket },
}

--< STATE / VARIABLES >--
local PlayerRateLimiter = {}
PlayerRateLimiter.__index = PlayerRateLimiter

export type PlayerRateLimiter = typeof(setmetatable({} :: LimiterFields, PlayerRateLimiter))

--< CORE LOGIC / FUNCTIONS >--
function PlayerRateLimiter.new(ratePerSecond: number, burst: number?, clock: (() -> number)?): PlayerRateLimiter
	local fields: LimiterFields = {
		_ratePerSecond = ratePerSecond,
		_capacity = burst or ratePerSecond,
		_clock = clock or os.clock,
		_buckets = {},
	}
	return setmetatable(fields, PlayerRateLimiter)
end

-- Spends one token; false means the player is over their allowance
function PlayerRateLimiter.Take(self: PlayerRateLimiter, player: Player): boolean
	local now = self._clock()
	local bucket = self._buckets[player]

	if not bucket then
		bucket = { tokens = self._capacity, lastRefill = now }
		self._buckets[player] = bucket
	end

	bucket.tokens = math.min(self._capacity, bucket.tokens + (now - bucket.lastRefill) * self._ratePerSecond)
	bucket.lastRefill = now

	if bucket.tokens < 1 then
		return false
	end

	bucket.tokens -= 1
	return true
end

function PlayerRateLimiter.Remove(self: PlayerRateLimiter, player: Player)
	self._buckets[player] = nil
end

function PlayerRateLimiter.Clear(self: PlayerRateLimiter)
	table.clear(self._buckets)
end

--< EXPORTS >--
return PlayerRateLimiter
