# GENE LAB

Roblox game source (Luau), exported from Roblox Studio.

`src/` mirrors the Studio tree:

- `ServerScriptService/` — server services (Init/Start order in `Main.server.luau`)
- `ReplicatedStorage/Shared/` — shared config (`Config/Balance`, `Genes`, `Biomes`, …), types, remote names
- `StarterPlayer/StarterPlayerScripts/` — client controllers (order in `ClientMain.client.luau`)
- `ServerStorage/Tools/` — edit-time world-building tools (jungle terrain, foliage, landmarks)

Built geometry, terrain and UI live in the place file, not here. Scripts only.

Before launch: remove `DebugService` and `Balance.Debug`.
