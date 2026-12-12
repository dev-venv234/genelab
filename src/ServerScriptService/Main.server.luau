--!strict
-- Starts every service in order: Init on all, then Start on all.
local Services = script.Parent:WaitForChild("Services")

local ORDER = {
	"RemoteService",
	"DataService",
	"DiscoveryService",
	"DummyService",
	"CreatureService",
	"BattleService",
	"LabService",
	"HallService",
	"HallOfFameService",
	"MarketService",
	"TradeService",
	"WildService",
	"TransitService",
	"HazardService",
	"SpectateService",
	"PredictionService",
	"ArenaVariantService",
	"CheckpointService",
	"ScooterService",
	"EventService",
	"DebugService", -- REMOVE BEFORE LAUNCH
}

local loaded = {}
for _, name in ORDER do
	loaded[name] = require(Services:WaitForChild(name)) :: any
end
for _, name in ORDER do
	loaded[name]:Init()
end
for _, name in ORDER do
	loaded[name]:Start()
end

print("[GeneLab] Server started")
