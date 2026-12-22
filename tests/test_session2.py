"""Additional real modules and scenario groups for Session 2."""
MODULES = ("server/SpawnService", "server/TestArena", "client/MatchStatusUI")
SPECS = {
    "Spawning": ("E", 12),
    "Active": ("F", 11),
    "Disconnects": ("G", 11),
    "Arena": ("H", 4),
}
# Active.spec also checks client startup and the generated HUD tree.
HUD_CASES = {f"I{n:02}": "Active" for n in range(1, 17)}
