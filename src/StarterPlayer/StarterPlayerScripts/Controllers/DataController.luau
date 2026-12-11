--!strict
-- Keeps the latest copy of this player's data (sent by the server). Read-only on the client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteNames = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteNames"))

local DataController = {}

local current: any = nil
local changedEvent = Instance.new("BindableEvent")
DataController.Changed = changedEvent.Event -- (view)

local function apply(view: any)
	if type(view) ~= "table" or type(view.Genes) ~= "table" then
		return
	end
	current = view
	changedEvent:Fire(view)
end

function DataController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local changedRemote = remotes:WaitForChild(RemoteNames.Events.PlayerDataChanged) :: RemoteEvent
	changedRemote.OnClientEvent:Connect(apply)
end

function DataController:Start()
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local fn = remotes:WaitForChild(RemoteNames.Functions.GetPlayerData) :: RemoteFunction
		local view = fn:InvokeServer()
		if current == nil then
			apply(view)
		end
	end)
end

function DataController:Get(): any
	return current
end

function DataController:GeneCount(geneId: string): number
	return if current then (current.Genes[geneId] or 0) else 0
end

return DataController
