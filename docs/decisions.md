# Decisions

Auto-Omniadjustor's own choices, grouped by kind, so each can be revisited with its reasons in hand. Choices that hold for every toolkit module are in the toolkit's [docs/decisions.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/decisions.md). Each entry gives the decision, why (with its data), what was rejected and what would reopen it. The owner's words are recorded on `cairn:2hf49`.

## Scope

- **Three actions: Disenchant, Pick Lock and keys, Comprehend Scroll** (2026-11-25):
  - **Decision:** the module acts on bag items with Disenchant (13262), Pick Lock (1804) or a key that opens the lock, and Comprehend Scroll (1296017). Nothing else.
  - **Why:** the owner asked for "anything that happens on items in the inventory from a profession, maybe mage comprehension". These three are the Forever 1.60.1 spells that take a bag item as their target ([data.md](data.md)).
  - **Rejected:** Scrap Item. Owner: "Research scrap, I don't know about it, but o expect skip to start".
  - **Reopen if:** the owner asks for another on-item spell, or Scrap Item turns out to fit.

## Safety

- **The use key acts only while the marks are on** (2026-11-27, `154ccec`):
  - **Decision:** with the marks off, the use key does nothing, and the working log says "marks off". With them on, it acts on the selected or hovered item, which always carries the circling lights.
  - **Why:** the Fable review (finding 4) showed one stray right stick press with the bags open would start Disenchant on an unmarked item. The only gate was equipment sets. Owner: "Only with marks on".
  - **Rejected:** acting with the marks off (the first flow). An ignore list, and a quality cap: both are deferred, and not needed once the mark gate holds.
  - **Reopen if:** the extra press each bag open is felt as friction in play.
- **Equipment set items are never acted on; no other gate yet** (2026-11-25): owner: "TBD, for now no gate other than equipment sets". The game itself refuses a disenchant above the player's skill, with its own error. Reopen if a wrong item is ever acted on.

## Keys and marks

- **Two keys: marks, then use** (2026-11-26):
  - **Decision:** the marks key shows every item the use key can act on, and the use key acts on the selected item. On a controller, with the bags open and no key of the player's own, the left stick press is the marks key and the right stick press is the use key.
  - **Why:** owner: "With bags open I want a key to show me all eligible items"; "2: L3 toggles, R3 acts". The gamepad bags leave both stick presses free ([client-notes.md](client-notes.md)).
  - **Rejected:** hover-to-reveal, as another addon does it. Owner: "Molina makes me hover and I hate it".
  - **Reopen if:** the stick press overrides lose to the gamepad bags' focus on the Deck.
- **Marks: autocast corners, a color per action** (2026-11-26): corners on every usable item, circling lights on the selected one. Disenchant uses the epic purple, Pick Lock and keys the rogue color, Comprehend Scroll the mage color. Owner: "Maybe a slightly different color per thing". Reopen with the open questions on color-blind players and on purple against epic borders (the Grok and Fable reviews).
- **Overlays are our own frames, anchored over Blizzard's buttons** (2026-11-27, `adc5296`): the toolkit's Gamepad UI rule puts nothing of ours on Blizzard's frames. The first version made each mark a child of the item button. Reopen if the marks don't sit on top or follow a raised bag on the Deck.

## Chat

- **One line, once ever, per borrowed stick press; no Announce checkbox** (2026-11-27, `adc5296`, `f43f5b1`): the toolkit's Game settings rule asks for one line the first time a module changes something the player didn't set. Owner: "Keep the draft". Once-ever lines need no Announce checkbox (toolkit options.md, 55318d0).

## Name

- **Auto-Omniadjustor** (2026-11-26): owner: "In game gnomish engineering terms", then "AutoOmniadjustor". The spelling matches the in-game Gyromatic Micro-Adjustor.
  - **Rejected:** Octo-names, Omnispanner, Discombobulator, Decombobulator, Auto-Omnitool.

## Open

- **Deck taint: SetPreferredGamepadInteractTarget blocked** (2026-11-27):
  - **Seen:** "blocked because of taint from AutoOmniadjustor" at login, on the first Options open, when the game menu closed, and when a radial opened (Deck `Logs/taint.log`, 07:02 and 07:06). The owner disabled the addon.
  - **Known:** the blocked call is `MainActionBarFrame.lua:373` `UpdateInteractIcons`, reached through `InputBindingManager` `CheckCoreBindingActive`. Auto-Omniadjustor loads first alphabetically, so its embedded toolkit copy ran for every module. The log shows Tackletron's options built by `AutoOmniadjustor/Libs/JigBoltgripToolkit`, so the blame can belong to shared toolkit code.
  - **Ruled out:**
    - callback registrations: `CallbackRegistry` has a taint barrier for event keys
    - the binding-name reads in the log: only the Settings panels read them
    - the combat binding owner: a probe by the toolkit session
    - the autocast overlay mixin
  - **Next:** with Auto-Omniadjustor disabled, open and close Options and the game menu, then open a radial. An error naming another addon means the toolkit. No error means this module.
