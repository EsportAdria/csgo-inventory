This is Esport Adria's copy of Inventory Simulator for CS:GO by Ian Lucas
(https://github.com/ianlucas/csgo-sm-inventory-simulator, MIT License).
What we changed:
  - Skins, stickers, music kits and graffiti that only exist in CS2 are left out.
  - Changed loadouts are applied by themselves (invsim_autorefresh_interval).
  - A failed first load is tried again, and a mistyped invsim_url no longer
    keeps players on the loading screen.
  - A weapon asked for by name is the weapon given, not the loadout's other
    weapon of the same slot. Taking a skin off keeps the weapon in hand.

invsim_url "https://inventory.cstrike.app"
    API URL for the Inventory Simulator service.

invsim_apikey ""
    API key for the Inventory Simulator service.

invsim_file "inventories.json"
    Inventory data file to load when the plugin starts.

invsim_ws_enabled 0
    Allow players to refresh their inventory using the !ws command.

invsim_ws_immediately 0
    Apply skin changes immediately without requiring a respawn.

invsim_ws_cooldown 30
    Cooldown duration in seconds between inventory refreshes per player.

invsim_chat_prefix ""
    Prefix displayed before chat messages.

invsim_ws_url_print_format "{Host}"
    URL format string displayed when using the !ws command.

invsim_wslogin 0
    Allow players to authenticate with Inventory Simulator and display their login URL (not recommended).

invsim_persist_inventory 0
    Keep a player's cached inventory after they disconnect.

invsim_require_inventory 0
    Require the player's inventory to be fetched before allowing them to join the game.

invsim_spray_enabled 0
    Enable spraying via the !spray command and/or use key. Enabling downloads tiny VMT wrappers for every graffiti texture available in the server's CS:GO files.

invsim_spray_on_use 0
    Apply spray when the player presses the use key.

invsim_spray_cooldown 30
    Cooldown duration in seconds between sprays per player.

invsim_stattrak_ignore_bots 1
    Ignore StatTrak kill count increments for bot kills.

invsim_fallback_team 0
    Allow using skins from any team (prioritizes current team first).

invsim_loadout_enabled 1
    Give players the weapons of their equipped loadout instead of their game loadout.

invsim_minmodels 0
    Enable player agents (0 = enabled, 1 = use map models per team, 2 = SAS & Phoenix).

invsim_autorefresh_interval 10
    Seconds between checks for changed loadouts, which are then applied without !ws. 0 turns the checks off. Needs invsim_apikey and a server that answers GET /api/equipped/changed.

sm_ws
    Refreshes player inventory from the Inventory Simulator service and displays the configured URL.

sm_wslogin
    Authenticates the player with Inventory Simulator and displays their login URL.

sm_spray
    Applies the player's equipped graffiti spray to the aimed surface.

sm_alt
    Swaps a weapon bought this round for the other loadout weapon of its slot.
