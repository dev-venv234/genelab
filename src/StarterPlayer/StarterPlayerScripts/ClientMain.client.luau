--!strict
-- Starts every client controller in order: Init on all, then Start on all.
local Controllers = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"DataController",
	"ToastController",
	"InventoryController",
	"SpliceController",
	"StorageController",
	"UpgradeController",
	"LabHudController",
	"WorldController",
	"CreatureAnimController",
	"QueueController",
	"BattleController",
	"ResultsController",
	"TradeController",
	"WildController",
	"JungleController",
	"TransitController",
	"TundraController",
	"VolcanicController",
	"OceanController",
	"ToxicController",
	"BiomeMapController",
	"SpectateController",
	"ArenaDisplayController",
	"PredictionController",
	"NameplateController",
	"ArenaFxController",
	"ZetaIdController",
	"DroneController",
	"ScooterController",
	"MusicController",
	"FootstepController",
	"EventController",
	"GraphicsController",
	"LightingController",
	"FxController",
}

local loaded = {}
for _, name in ORDER do
	loaded[name] = require(Controllers:WaitForChild(name)) :: any
end
for _, name in ORDER do
	loaded[name]:Init()
end
for _, name in ORDER do
	loaded[name]:Start()
end
