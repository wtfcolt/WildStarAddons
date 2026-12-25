# WildStar Addons

Addons patched to work with the last WildStar client. Each folder is one addon.

## Install

Copy the addon folders into `%APPDATA%\NCSOFT\WildStar\Addons\`.
On Linux/Proton the folder is in your prefix at `drive_c/users/steamuser/AppData/Roaming/NCSOFT/WildStar/Addons/`.

If an addon doesn't show up, turn on "Load Out of Date Addons" in the in-game addon list.

## Addons

| Addon | Folders | Changes |
| --- | --- | --- |
| PratLite (chat) | `PratLite`, `PratLiteLink`, `PratLitePanel`, `PratLiteSocial`, `PratLite_Whisper` | API 16 (was 12). Fixes `PratLite.lua:1378: table index is nil`. The addon expects chat channels (Advice, German/French zone and advice) that this client doesn't have, so it now skips any channel the client lacks. |
| NexusPanel | `NexusPanel` | API 16 (was 9); uses `Apollo.GetDisplaySize()` in place of the deprecated `Apollo.GetScreenSize()`. Adds an "Auto-hide after X seconds" option (in the panel's options under Show Options, or `/np autohide <seconds>` / `/np autohide off`). The panel fades out after that many seconds without the mouse over it, and hovering brings it back. |
| AMPFinder | `AMPFinder` | API 16 (was 9). Uses `Apollo.GetDisplaySize()` in place of the deprecated `Apollo.GetScreenSize()`. Fixes `AMPFinder.lua:1624: attempt to index local 'tEldanAugmentationData' (a boolean value)`: the client returns `false` until AMP data has loaded. |
| Builder | `Builder` | API 16 (was 15). No code changes needed. |
| GuildBankTools | `GuildBankTools` | API 16 (was 14). No code changes needed. |
| Interruptor | `Interruptor` | API 16 (was 11). No code changes needed. |
| JunkIt | `JunkIt` | API 16 (was 11). No code changes needed. |
| KuronaSachel | `KuronaSachel` | API 16 (was 15). No code changes needed. |
| KuronaSalvage | `KuronaSalvage` | API 16 (was 15). No code changes needed. |
| Protostar Multifunction Tool | `protostar-multifunction-tool` | API 16 (was 11). No code changes needed. |
| RareTracker | `raretracker` | API 16 (was 14). No code changes needed. |
| tLoot | `tLoot` | API 16 (was 15). Uses `Apollo.GetDisplaySize()` in place of the deprecated `Apollo.GetScreenSize()`. |
| VortexMeter | `VortexMeter` | API 16 (was 11). Fixes `VortexMeter.lua:688: attempt to concatenate a nil value`: this client sometimes reports spells with no id or name, which crashed the combat handler; they are now tracked by name or as "Unknown". |
| RaidCore | `RaidCore` | Already API 16; checked, no changes needed. |
| Threat | `Threat` | Already API 16; checked, no changes needed. |
| KuronaBags | `KuronaBags` | API 16 (was 15). Fixes `/kb test` erroring on a removed `OnLootedMoney` function. |
| Healie | `Healie` | API 16 (was 11). No code changes needed. |
| KuronaLoot | `KuronaLoot` | API 16 (was 15). No code changes needed. |
| RuneMaster | `RuneMaster` | API 16 (was 12). Uses `Apollo.GetDisplaySize()` in place of the deprecated `Apollo.GetScreenSize()`. |
| Catalog | `Catalog` | API 16 (was 9). The wishlist loot alert works again: `LootedItem` no longer exists, so it now listens for `ChannelUpdate_Loot` (your own loot only). |
| BijiPlates | `BijiPlates` | API 16 (was 9). The per-frame nameplate redraw now uses `NextFrame` (the documented event Carbine's UI uses) instead of the undocumented `VarChange_FrameCount`. Removed a call to the removed `Challenge:ShouldCollectReward` that errored on challenge reward icons. |
| ViragsSocial | `ViragsSocial` | API 16 (was 12). No code changes needed. |
| CombatProficiencyTheory | `CombatProficiencyTheory` | API 16 (was 9). Mana calls changed to Focus (`GetMaxFocus` etc.). Inspect scores attach to the Character addon's inspect window (API 16 has no separate Inspect addon, so inspecting errored). The character sheet score no longer stacks a new copy each time you open it. Removed an ICComm broadcast that used the removed channel API and that nothing received. |
| TapThat | `TapThat` | API 16 (was 11). No code changes needed. Newly installed. |
| ViragsAutoCircuit | `ViragsAutoCircuit` | **Rewritten** for API 16 (was 9). The old addon drove the microchip circuit boards, which this client no longer has. The new version records the craft you make in the normal crafting window (power core, socket properties and charges, AP/SP split) and repeats it N times, or runs a saved queue of crafts. It stops cleanly when materials, power cores, money, bag space or the station run out. `/vac` opens it. The old desired-core/special and rune-slot options are gone (nothing is random any more). |
| Greedy | `Greedy` | Sigils became runes: detects rune drops by item category and `Item.CodeEnumRuneType` (the old sigil enum is gone and errored at load). Equipment quality rule now matches its label (selected and lower); Disabled equipment no longer falls through to Misc; no longer stops at the first roll when the default loot window is missing; restores settings safely. |
| Ayth_Quest | `Ayth_Quest` | Reads unit reward info by `eType` (the `strType` field it relied on is deprecated, so quest targets would not be found); removed the gone `Challenge:ShouldCollectReward()`; path detection uses the `PlayerPathType_*` constants instead of hardcoded numbers; guards public events with no event. |
| ChallengeIgnore | `ChallengeIgnore` | **New addon.** Ignore challenges (for ones broken on the server that keep retriggering): abandons them when they start and hides their tracker, popups, sounds and map icons. `/chignore` opens the list; `/chignore last` ignores the one that just started. |
| ForgeUI (UI overhaul) | `ForgeUI` and the 15 `ForgeUI_*` module folders | API 16 (was 15). No code changes needed. Checked against this client: every function, event and enum it uses exists, and the Carbine addons it replaces or hooks (FloatText, ToolTips, TaxiMap, PlayerPath and so on) still have the functions it relies on. Its `Medic` replacement is ignored (this client has no Medic addon). Install `ForgeUI` plus whichever modules you want; `/forgeui` opens the options. |
| AMP Class Icons | `AmpClassIcons` | API 16 (was 8). The old version replaced the guild bank's item drawing with a copy that no longer matches this client, which would leave every slot without an icon. It now lets the guild bank draw the item and only swaps the icon on class AMPs. Matches by item type id, so it works in any language. Guild bank only, as before. |
| Accountability (interrupt tracker) | `Accountability` | API 16 (was 9). Group messages rewritten for the current addon channel API (strings on a Group channel; the old table messages no longer work). Sends only when an interrupt is used or comes back, and everyone counts cooldowns down locally. Interrupt armor values updated to this client (Kick, Stagger and Arcane Shock destroy 2 from tier 4; Grapple and Gate destroy 1 but can hold two charges, which are now counted). Adds the Medic's Magnetic Lockdown. Fixes errors at login. Everyone in the group needs this version. `/acc` toggles the window. |
| ArmorSwap | `ArmorSwap` | API 16 (was 9). Saves gear by slot and item id instead of by name, so it works in any language and no longer mixes up items that share a name. Counts the matching bag items directly instead of guessing from the sort. Default set names on a new character. Sets have to be saved again. |
| TaxiMute | `TaxiMute` | API 16 (was 9). No code changes needed. |

Each addon is first committed as downloaded, so `git log -p <folder>` shows exactly what was changed.
