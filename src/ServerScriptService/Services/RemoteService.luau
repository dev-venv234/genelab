--!strict
-- Creates every RemoteEvent/RemoteFunction (from Shared/RemoteNames) and
-- rate-limits every client->server call per player (limits in Balance.RateLimits).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)

local RemoteService = {}

local events: { [string]: RemoteEvent } = {}
local functions: { [string]: RemoteFunction } = {}
local callTimes: { [Player]: { [string]: { number } } } = {}
local lastWarned: { [Player]: { [string]: number } } = {}

local WARN_COOLDOWN = 5 -- seconds between spam log lines per player per remote (log throttle, not gameplay)

local function isAllowed(player: Player, remoteName: string): boolean
	local limits = (Balance.RateLimits :: any)[remoteName] or Balance.RateLimits.Default
	local now = os.clock()

	local perPlayer = callTimes[player]
	if not perPlayer then
		perPlayer = {}
		callTimes[player] = perPlayer
	end
	local times = perPlayer[remoteName]
	if not times then
		times = {}
		perPlayer[remoteName] = times
	end

	-- Drop timestamps outside the window.
	local i = 1
	while i <= #times do
		if now - times[i] > limits.Window then
			table.remove(times, i)
		else
			i += 1
		end
	end

	if #times >= limits.MaxCalls then
		local warnedFor = lastWarned[player]
		if not warnedFor then
			warnedFor = {}
			lastWarned[player] = warnedFor
		end
		if now - (warnedFor[remoteName] or -math.huge) > WARN_COOLDOWN then
			warnedFor[remoteName] = now
			warn(string.format("[Security] Rate limit hit: %s (%d) spamming %s - extra calls ignored", player.Name, player.UserId, remoteName))
		end
		return false
	end

	table.insert(times, now)
	return true
end

function RemoteService:Init()
	local old = ReplicatedStorage:FindFirstChild("Remotes")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in RemoteNames.Events do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		events[name] = remote
	end
	for _, name in RemoteNames.Functions do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
		functions[name] = remote
	end
	folder.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player)
		callTimes[player] = nil
		lastWarned[player] = nil
	end)
end

function RemoteService:Start() end

-- Handle a RemoteFunction. Rate-limited calls return (false, message).
function RemoteService:OnInvoke(name: string, handler: (Player, ...any) -> ...any)
	local remote = functions[name]
	assert(remote, "Unknown RemoteFunction: " .. name)
	remote.OnServerInvoke = function(player: Player, ...: any)
		if not isAllowed(player, name) then
			return false, "Slow down!"
		end
		return handler(player, ...)
	end
end

-- Handle a client->server RemoteEvent. Rate-limited calls are dropped.
function RemoteService:OnEvent(name: string, handler: (Player, ...any) -> ())
	local remote = events[name]
	assert(remote, "Unknown RemoteEvent: " .. name)
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if isAllowed(player, name) then
			handler(player, ...)
		end
	end)
end

function RemoteService:FireClient(name: string, player: Player, ...: any)
	events[name]:FireClient(player, ...)
end

function RemoteService:FireAllClients(name: string, ...: any)
	events[name]:FireAllClients(...)
end

function RemoteService:Notify(player: Player, message: string, kind: string?)
	events[RemoteNames.Events.Notify]:FireClient(player, message, kind or "info")
end

return RemoteService
