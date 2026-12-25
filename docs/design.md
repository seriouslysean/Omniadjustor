# Design

Rules and choices, each with its test or source. What the game does in general: the kit's [game.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/game.md). Read in Blizzard's UI source for Forever 1.60.1 (`Gethe/wow-ui-source`, `forever` d9c22e3) unless a line says it was seen in game.

## Departs from Blizzard

- A, during the controller takeover. Blizzard's bags give A to pick-up through their footer (`PromptedBindingFooter.lua`), and Omniadjustor binds A over it at the same priority, taken back after each footer refresh. A footer prompt or binding group of ours would write Blizzard's tables (kit game.md, D5). Approved with the takeover design (`cairn:yj29s`). Seen on the Deck. A clicks our button during the takeover and Blizzard's after it.
- X and Y, during the controller takeover. Blizzard's footer gives them Use, Sell and More Actions on an item, and collapse and Manage Bag on a bag button. In the takeover they click our marks button with a name it ignores, so a dimmed slot answers no button. Approved 2026-12-19 after X on a dimmed catfish tried to eat it (`cairn:yj29s`). Outside the takeover they stay Blizzard's.
- Blizzard's bag highlight (`BagIndicator`) is hidden during the takeover by its alpha, and shown again as the takeover ends. Blizzard draws it larger than the slot, over the dim and the glow. Approved 2026-12-21 (`cairn:yj29s`).
- The proc glow is drawn at 1.6 times the slot, not Blizzard's 1.4, so the item's quality border stays in view. Seen on the Mac, build 71427. Approved 2026-12-21 (`cairn:yj29s`).
- The glow and the covers are our own frames, not textures on Blizzard's button (toolkit decision 0138). The glow is Blizzard's animated frame template, and a cover takes the click. Approved 2026-12-21 (`cairn:yj29s`).
- Open bags are read from the frames (`ContainerFrameCombinedBags:IsShown`, `ContainerFrameContainer.ContainerFrames`), never through `IsAnyBagOpen` or `ContainerFrameUtil_*`. Those build Blizzard's shared bag frame list under the caller's taint, and the gamepad bindings made from it later block (kit game.md, D20, confirmed on the Deck). A return needs a Deck test that the query builds clean.

Waiting for item data uses `GET_ITEM_INFO_RECEIVED`, only for an item the marks refused as not loaded (spec: "reads the bags again only for an item the marks wait for"), as Blizzard's own item buttons, merchant and trade frames do (`ItemButtonTemplate.lua`, `MerchantFrame.lua`, `TradeFrame.lua`). `Item:ContinueOnItemLoad` also calls back on a failed load, and reading again would ask again in a loop.

## Keys

- One key acts, its action set by the item: Disenchant, Pick Lock, a lockbox key or Comprehend Scroll. A second key turns the marks on and off. Specs: `tests/usekey_spec.lua`.
- The use key acts only while the marks are on, so a stray press never casts on an unmarked item. Spec: "does nothing while the marks are off".
- Every cast is a player key press on a secure button (`SecureActionButtonTemplate`). PreClick sets `type`, the spell or item, and `target-bag`/`target-slot`, out of combat only, and PostClick clears them. A spell that waits for an item target then takes the slot (`SecureTemplates.lua`, `OnActionButtonClick`). `type = item` uses a key on a box the same way.
- A press while a spell waits for its target (`SpellIsTargeting`) cancels the wait and casts nothing (`SecureTemplates.lua`, `SECURE_ACTIONS.stop`). A sharpening stone, poison or enchant could be waiting for the very weapon the press would disenchant. Our own spell could be left waiting on an item the game refused, and the next press acts again. Spec: "cancels a spell that waits for its target, and casts nothing". Not seen in game.
- The button registers `AnyDown` and `AnyUp` so it follows the player's Cast on Key Down setting. Only one of the two acts (`SecureActionButton_OnClick`), and the log's `press` line is written for that one. Spec: "logs one line a press".
- The takeover, on a controller. With the bags open, the right stick press starts and ends it, and A acts on the selected item while it lasts. The gamepad bags' footer binds A, B, X, Y, the shoulders and Back (`ContainerFrameCombinedBagsMixin:SetupGamepad`), and Y on an item is More Actions, Destroy among them. `FrameControlsManager` binds both triggers. The bags bind neither stick press. Outside the bags the right stick press is ping and the left is auto-run (`GamepadPersistentInputLegend.lua`), and the left stick is the one a player navigates with. Spec: "pad keys".
  - The footer binds A again on each cursor move, bag update and item click (`PromptedBindingFooter.lua`, Refresh; `ContainerFrameCombinedBagsMixin:Update`, `Gamepad_OnItemClicked`), at the same priority. A hook on the footer's `Refresh` takes the pad keys back after it. Spec: "are taken back after the bags' footer binds its own".
  - The pad keys are ours only while the cursor is in the bags (`SmartNavigation:GetCurrentButtonContext`), so a window beside the bags keeps its own right stick press. In the takeover A, X and Y are ours on every slot and bag button. A acts on a glowing item, X and Y do nothing, so a dimmed slot answers no button. Outside it they stay Blizzard's. Specs: "take every face button on a bag button in the takeover", "leave a bag button to Blizzard outside the takeover", "leave both to Blizzard outside the bags".
  - A vendor's bags are for selling. From `MERCHANT_SHOW` to `MERCHANT_CLOSED` there is no takeover on either device and no pad key of ours, and an open vendor ends one that was on (`cairn:zk2en`). Specs: "leave every key to Blizzard while a vendor is open", "stays out while a vendor is open", "ends as a vendor opens".
  - A switch of interface style ends the takeover, since each style starts and ends it its own way. Spec: "ends the takeover".
  - The mouse's secure clicker is placed only in keyboard and mouse style. The gamepad cursor sends the bags' enter events too. Spec: "stays hidden on a controller".
  - The bag frame's portrait button, with Blizzard's cleanup and bag settings, stays Blizzard's in the takeover and is never dimmed. Spec: "leave the bag frame's portrait to Blizzard in the takeover".
  - Blizzard lights a bag's items while the cursor rests on its button (`SetItemsMatchingBagHighlighted`, the item's `BagIndicator`), larger than the slot. The takeover sets that texture's alpha to 0 on each item it paints, collapsed bags included. It sets each back to 1 as it ends. Blizzard only shows and hides it, so the alpha is ours alone. Specs: "hides Blizzard's bag highlight on every item in the takeover", "shows Blizzard's bag highlight again as the takeover ends".
  - Blizzard's footer still shows its own prompts for A, X and Y during the takeover. Its buttons are Blizzard's and stay unchanged.
  - The bags' own bag buttons, laid among the items (`GamepadBagBar:GetBagButton`), dim with the other slots. Spec: "dims the bags' own buttons".
  - A collapsed bag stays collapsed. Expanding it would mean writing Blizzard's `isCollapsed` and rebuilding the frame (`cairn:fm1fk`).
- The takeover, on keyboard and mouse. With a bag open and out of combat, holding Alt hands the bags to Omniadjustor. Valid items keep their colored marks; every other slot, grey items and empty slots included, is dimmed and takes no mouse click. A left click on a valid item acts on it. Alt already held as the bags open starts it. After a fight it waits for a fresh Alt press. Specs: "bags opened with Alt held". Alt does nothing when no item in the open bags has an action, on any class. It stays through each action and ends as Alt is released, the bags close or a fight starts. Marks the marks key had on stay after it. Specs: "takeover", "takeover look".
  - Press to Toggle (off by default). Ctrl and Alt pressed together start and end it instead. The label and the hold default are Blizzard's own for its HUD Modifier (`GAMEPAD_MODIFIER_TOGGLE`, `Blizzard_SettingsDefinitions_Shared/Gamepad.lua`). Holding both switches it once, and both must be let go before the next switch.
  - Blizzard binds nothing to Alt or Ctrl+Alt on a bag item. Its click reads Shift and Ctrl only (`ContainerFrame.lua`, `OnModifiedClick`; `Bindings_Camelot.xml`, the `ModifiedClick` defaults), and Alt's `SELFCAST` and `SHOWITEMFLYOUT` belong to action buttons and the character frame.
  - A click on Blizzard's item button cannot cast for an addon, so our own secure button lies over the valid item under the mouse. The dimmed slots are covered by plain frames of ours that hold the mouse, never by changes to Blizzard's buttons. The state snippet below hides the secure button as a fight starts.
  - A click acts only on the slot our button's item button shows at that moment. A bag closed or redrawn under a held Alt leaves it casting nothing. Specs: "a click after the bag closes casts nothing", "a click after the button moves to another slot casts nothing".
  - Not seen in game: the tooltip appearing as our button takes the mouse, a right click or drag on a valid item during the takeover (our button takes them, and does nothing), and the full glow staying on the item under our button.
- The pad keys are priority override bindings owned by our own `SecureHandlerStateTemplate` frame, set only in its snippets. Addon code cannot clear them in combat. The frame's `[combat]` state snippet runs `self:ClearBindings()` (`RestrictedFrames.lua`), and `PLAYER_REGEN_ENABLED` sets them again.
- Keys are applied again on `INPUT_DEVICE_INTERFACE_TRANSITION`. Blizzard's `InputUtil.lua` switches interface style without a reload, so a reload cannot be relied on.
- The target is the gamepad cursor's item (`SmartNavigation:GetCurrentButton()`), else the item under the mouse, announced on `EventRegistry` as "ContainerFrameItemButton.EnterButton" and "ExitButton" (`ContainerFrameItemButtonMixin`). `GameTooltip:SetBagItem` is not used. An item button sets its tooltip again on every update. A bag item is known by the `buttonContext` Blizzard's footer reads (`ContainerFrame.xml`), after `IsForbidden`. The trade window's buttons are forbidden to addons. Specs: "target slot".

## Marks

- While Blizzard's colorblind mode is on (`colorblindMode`, read with `C_CVar.GetCVarBool` and watched by `CVAR_UPDATE`), each mark shows its action's icon in the slot's top left, 20 pixels of a 37 pixel slot with a 1 pixel dark edge. The stack count is at the bottom right, and another toolkit module's mark can be at the top right. Kit rules.md asks for a second signal at least while that mode is on. `CVarCallbackRegistry` is not used. It is one of the gamepad tables the kit scans for taint (kit game.md). Specs: "shows the action's icon on a mark in colorblind mode", "shows no icon outside colorblind mode".
- During the takeover, on either device, a valid item's tooltip ends with Blizzard's green instruction line. With the mouse it reads `<Click to Disenchant>` (`GameTooltip_AddInstructionLine`, the form of `ITEM_OPENABLE`). On a controller it is the button's icon and `Disenchant` (`GameTooltip_AddLineWithInputIcon`, as `QuestMapFrame.lua` does). A key's line reads `Use` and the key's name. The line goes through `TooltipDataProcessor.AddTooltipPostCall`, which runs each time the game rebuilds the tooltip, so it stays (kit game.md, "Tooltips"). A grey mark gets no line. Specs: "takeover tooltip".
- Marks are the action bar's spell-proc glow (`ActionButtonSpellAlertTemplate`), loop only, tinted per action, on every item the use key can act on. Glows away from the selected item are at 30%, the selected one is full. The glow is 1.6 times the slot, not Blizzard's 1.4, so the item's quality border stays in view. It is sized from the item button each time a mark is drawn, never from our overlay. On the Deck, build 71619, every glow was gone from the second takeover on, after the bags had closed during the first, and stayed gone under the cursor. A size of zero, read as Blizzard takes the buttons down, fits that and is not proven. The working log's `glow` line tells it from a stopped loop. Spec: "keeps the glow's size after the bags close in the takeover". A colored border was tried and dropped, since a purple border reads as an epic item. Seen on the Mac, build 71427.
- Marks, covers and our secure button use the HIGH strata. Blizzard's bag frames are toplevel and are raised over everything in MEDIUM, so a higher level in MEDIUM still draws under the items (`ContainerFrame.xml`, `ContainerFrameCombinedBags.CountContainer` is HIGH). Covers use Blizzard's 0.8 dim and reach the bag's 37x38 quest border (`IconQuestTexture`). Seen on the Mac, build 71427.
- Our secure button acts on the left button's release, as Blizzard's bag buttons do (`ContainerFrame.lua`), so sliding off the item cancels the click. Its `useOnKeyDown` attribute is false, so Cast on Key Down does not move it to the press (`SecureActionButton_ShouldUseOnKeyDown`). Spec: "a click acts on release, whatever Cast on Key Down says".
- The marks go for a fight, where the use key does nothing, and come back after it. The marks key does nothing in a fight (toolkit decision 0083). Spec: "hides the marks for a fight and shows them after it".
- The overlays are our own frames, anchored to Blizzard's item buttons, never their children, so gamepad navigation never finds them.
- Colors: the epic color for Disenchant, the rogue class color for Pick Lock and keys, the mage class color for Comprehend Scroll, the disabled grey for an item the game, the skill or the options refuse.
- An item's action is cached per bag slot until the bags, spells, skills, equipment sets or item locks change, read once per burst of events (`Coalesce`). The item's ID is asked first, which rules out most items before a call that makes a table. The player's spells, ranks and usable keys are read once a pass. The hover, the takeover's button and its tooltip line use the marks' answer. The press reads the item again, so an old answer is never acted on. An item whose data has not loaded is read again as it comes. Specs: "waits for an item whose quality has not loaded", "reads the bags again only for an item the marks wait for". A rebuilt bag hands its buttons to other slots (`ContainerFrame_GenerateFrame`), so nothing is kept by button. Spec: "moves the glow with the slot".
- A pass paints only the buttons whose mark changed, and clears the ones it did not reach. A cursor move changes the strength of two glows and nothing else. A bag opened reads every item again, once for all the bags that open together. A collapsed or expanded bag has no event, so the marks repaint when the combined bag's `shownSlots` changes, asked after each footer refresh.
- No container frame method is hooked. Whether a hook on `UpdateItems` taints is untested. The Deck runs that had it also called `IsAnyBagOpen` (kit game.md, D20).
- A collapsed bag's item buttons stay shown but out of the layout (`UpdateItemLayout`), so they get no mark and start no takeover. Spec: "marks nothing in a collapsed bag".
- `ContainerFrame.CloseBag` fires from each container frame's `OnHide`, also when another window hides the bags. Closing the last bag turns the marks off a frame later.
- A level-up alone does not repaint the marks. The use key reads the item fresh on each press.

## Items

- Items are matched by ID and game data, never names or tooltip text. Lockboxes, keys, scrolls, item levels and not-disenchantable items come from `Data/Seed.lua` ("Seed tables" below). Quality, class and item set from the game.
- Items in an equipment set are never acted on (`C_Container.GetContainerItemEquipmentSetInfo`). Spec: "refuses an equipment set item with both options on".
- Disenchant takes uncommon to epic weapons and armor in the game's item level range. Epics and item set pieces only while the Disenchant Epics or Disenchant Item Sets option is on. An epic set piece needs both. Never a legendary. Quest items, items that start a quest and items whose data has not loaded are grey. Disenchanting cannot be undone. Specs: the "Disenchant" rows.
- A lockbox is picked when the character knows Pick Lock at the lock's skill. Otherwise the key that opens the lowest lock it still beats, so a better key is kept for harder locks. A key's own skill, level and class requirements are checked. A box with loot (`hasLoot`) was picked already and is left for the player's own right-click. Specs: "keys", "skill too low".
- A lockbox or scroll above the character's skill is grey only when the character knows Pick Lock or Comprehend Scroll. Without the spell it is unmarked.
- Lockbox peek (Forever hotfix of 2026-11-22). Opening a picked box loots it all for now. The rule above holds either way, since opening stays the player's own click.

## Seed tables

`tools/seed.py` builds `Data/Seed.lua` from wago.tools CSV exports of Blizzard's data tables for one build, named in the file's first line. It refuses to drop or change an entry unless given `--allow-changes`.

| Table | Source | Rule |
|---|---|---|
| `LOCKBOXES` | `ItemSparse.LockID` → `Lock` | A lock slot with `Type_n = 2` (lock type) and `_Index_n = 1` (Lockpicking). The value is `Skill_n` |
| `KEYS` | `ItemXItemEffect` → `ItemEffect` (on use, `TriggerType = 0`) → `SpellEffect` | `Effect = 33` (open lock) with `EffectMiscValue_0 = 1`. The value is the highest lock it opens, with what its user needs from `ItemSparse`: `RequiredSkill` and `RequiredSkillRank`, `RequiredLevel`, `AllowableClass`. Any other requirement is refused |
| `SCROLLS` | `ItemSparse` | `RequiredSkill = 3012` (Comprehension). The value is `RequiredSkillRank` |
| `NO_DISENCHANT` | `ItemSparse`, `Item` | Weapon or armor (`ClassID` 2, 4), quality 2 to 4, with `Flags_0 & 0x8000`. Kept as runs of IDs, first and last, since most are neighbours |
| `DISENCHANT_LEVELS` | `ItemDisenchantLoot` | Per class and quality 2 to 4, the lowest `MinLevel` and highest `MaxLevel`. A skill, a subclass row or a gap is refused. On 1.60.1.71542 every row needs skill 0 (greens and blues 5 to 99, epics 40 to 99) |

- The `ItemSparse` export is incomplete. On 1.60.1.71542, 11,157 of 19,083 weapon and armor rows in `Item` have no `ItemSparse` row, the Wailing Caverns "of the Fang" set (10410 to 10413, 6473) among them. A missing `NO_DISENCHANT` item glows until its first press. The game refuses the cast, and `UI_ERROR_MESSAGE` brings the client's own text (`SPELL_FAILED_CANT_BE_DISENCHANTED`, in GlobalStrings for 1.60.1.71619). The item is kept in `OmniadjustorDB.refused` and loses its glow. Spec: "learns an item the game refuses to disenchant".
- Unobtainable rows (test and deprecated items) cost nothing. No player holds them.
- Spells on Forever 1.60.1: Disenchant 13262, Pick Lock 1804 (skill line 633), Comprehend Scroll 1296017 (skill line 3012).

What the game can say at run time, read from its API documentation and data tables for 1.60.1.71619:

| Table | Can the game say it? | So |
|---|---|---|
| `LOCKBOXES` | No. The API has no lock or lock skill. A box is class 15 subclass 0, shared with other junk. Only the tooltip's text names them, and text is never read | Stays |
| `KEYS`, the lock each opens | No. The spell on the item has no public lock value | Stays |
| `KEYS`, what its user needs | Perhaps, as `C_Item.IsUsableItem`. Unproven | Stays until a key is seen to answer it |
| `SCROLLS` | No. A scroll is class 0 subclass 4, shared with every other scroll, and has no spell to read | Stays |
| `NO_DISENCHANT` | Only by a refused press | Learned from presses, on top of the table. The table goes once a refusal is seen in game |
| `DISENCHANT_LEVELS` | Only by a refused press | Stays. Its six ranges cost nothing, and spare a press on each low item |

## Not seen in game

- Whether a refused Disenchant sends `SPELL_FAILED_CANT_BE_DISENCHANTED`. Test: press a green item the seed marks as not disenchantable, with its row taken out of a test build. The log says `disenchant refused` with the item, and its glow goes.

- Whether `C_Item.GetItemInfo` gives a `setID` for an item set piece, and `GET_ITEM_INFO_RECEIVED` turns a grey unloaded item to its action.
- Whether `ItemDisenchantLoot`'s levels are item levels. Guides for this client disagree between item level and required level.
- Whether the options page's two checkboxes and two key rows take the d-pad, and the checkboxes repaint the marks.
- Whether the overlays draw over the item and stay put as bag frames are raised.
- Whether the state driver drops the pad keys at the first moment of a fight with the bags open, and `PLAYER_REGEN_ENABLED` brings them back.
- Whether `hasLoot` is false on a locked box and true once picked.
- Whether Pick Lock and Comprehend Scroll leave `SpellCanTargetItem()` true after the cast, and `CURRENT_SPELL_CAST_CHANGED`, which opens or closes bags on item targeting, leaves the cast alone.
- Whether Alt let go outside the game window ends the hold takeover. With no `MODIFIER_STATE_CHANGED` for it, the bags stay dimmed until the next Alt or Ctrl change, a bag close, a fight or a click on a valid item. That click casts nothing and ends the takeover, if `IsAltKeyDown` is right by then. Spec: "a click with Alt let go unseen casts nothing". Test: hold Alt with the bags open, Alt+Tab away, let go, and come back.
- Whether `UnitClassBase("player")` is readable while unit identity is restricted (documented `SecretWhenUnitIdentityRestricted`). It is read only for a character holding a class-bound key.
