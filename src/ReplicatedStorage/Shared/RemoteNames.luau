--!strict
-- The one list of every remote. RemoteService creates them all from this.
return {
	Functions = {
		RequestSplice = "RequestSplice", -- client -> server: (geneIds, confirmReplace) -> (ok, message)
		GetPlayerData = "GetPlayerData", -- client -> server: () -> ClientView
		UseAbility = "UseAbility", -- client -> server: (slot) -> (ok, message, readyAtServerTime)
		Dodge = "Dodge", -- client -> server: () -> (ok, message, readyAtServerTime)
		CancelQueue = "CancelQueue", -- client -> server: () -> ok
		ChooseReward = "ChooseReward", -- client -> server: (geneId) -> (ok, message)
		SetActiveCreature = "SetActiveCreature", -- client -> server: (creatureId) -> (ok, message)
		ReleaseCreature = "ReleaseCreature", -- client -> server: (creatureId) -> (ok, message)
		BuyLabUpgrade = "BuyLabUpgrade", -- client -> server: () -> (ok, message)
		TradeRespond = "TradeRespond", -- client -> server: (fromUserId, accept) -> (ok, message)
		TradeSetOffer = "TradeSetOffer", -- client -> server: ({Genes = {[id]=n}, Creatures = {ids}}) -> (ok, message)
		TradeSetReady = "TradeSetReady", -- client -> server: (ready) -> (ok, message)
		TradeConfirm = "TradeConfirm", -- client -> server: (confirm) on the final summary screen -> (ok, message)
		TradeCancel = "TradeCancel", -- client -> server: () -> ok
		WildToggleControl = "WildToggleControl", -- client -> server: () -> (ok, controllingCreature)
		UpdateSettings = "UpdateSettings",
		SpectateList = "SpectateList", -- client -> server: () -> (ok, { match info })
		SpectateJoin = "SpectateJoin", -- client -> server: (matchId, "Stands" | "Remote") -> (ok, message)
		SpectateLeave = "SpectateLeave", -- client -> server: () -> ok
		ScooterDismount = "ScooterDismount", -- client -> server: () -> (ok, message)
		PredictionPick = "PredictionPick", -- client -> server: (matchId, side 1|2) -> (ok, message)
		PredictionShopBuy = "PredictionShopBuy", -- client -> server: (itemId) -> (ok, message)
		PredictionShopEquip = "PredictionShopEquip", -- client -> server: (kind, itemId|nil) -> (ok, message)
		SpectateEmote = "SpectateEmote", -- client -> server: (emoteId) -> (ok, message) -- client -> server: (settings table) -> ok
	},
	Events = {
		PlayerDataChanged = "PlayerDataChanged", -- server -> client: (ClientView)
		Notify = "Notify", -- server -> client: (message, kind)
		DamagePopup = "DamagePopup", -- server -> all: (position, amount)
		CreatureHatched = "CreatureHatched", -- server -> all: (position, mutationInfo?)
		CreatureAttack = "CreatureAttack", -- server -> all: (model, windupSeconds, isRend, kind?)
		ScreenEffect = "ScreenEffect", -- server -> client: (kind, seconds)  e.g. "blind"
		TradeRequest = "TradeRequest", -- server -> client: (fromUserId, fromName, expiresAt)
		TradeState = "TradeState", -- server -> client: (state table, or {Open = false})
		DiscoveryAnnounced = "DiscoveryAnnounced", -- server -> all: (playerName, mutationName, color)
		BreachResult = "BreachResult", -- server -> all: ({Contained, Top = {{Name, Damage, Percent}}})
		QueueState = "QueueState", -- server -> client: ({InQueue, Tier, Range, JoinedAt})
		BattleState = "BattleState", -- server -> client: ({Phase, ...})
		TransitSequence = "TransitSequence", -- server -> client: (biomeId, seconds) start the flash + loading screen
		TransitDone = "TransitDone", -- server -> client: () end the loading screen
		IdScan = "IdScan", -- server -> client: the guard scans your ZETA LABS ID (badge info)
		PredictionState = "PredictionState", -- server -> spectators: (state table) the window / live split / lock / result
		SpectatorEmote = "SpectatorEmote", -- server -> all: (name, emoteId, position) a reaction pops up over the stands
		BiomeUnlocked = "BiomeUnlocked", -- server -> all: (playerName, biomeName, color, how)
		BattleResult = "BattleResult", -- server -> client: (results table)
	},
}
