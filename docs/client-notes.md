# Client notes

Read in Blizzard's UI source for Forever 1.60.1 (`Gethe/wow-ui-source`, `forever` d9c22e3). Nothing here has been seen in game yet.

- Forever loads Mainline `ContainerFrame.lua` with Camelot overrides (`Blizzard_UIPanels_Game.toc`). The gamepad UI forces the combined bags.
- The gamepad bags' footer binds A, B, X, Y, the shoulders and Back (`ContainerFrameCombinedBagsMixin:SetupGamepad`); SmartNavigation binds the D-pad, A, B and the right stick; `FrameControlsManager` binds both triggers. The stick presses are left free.
- `SmartNavigation:GetCurrentButton()` returns the focused frame; `SelectedButtonUpdated` fires when it changes.
- A bag item button announces the mouse on `EventRegistry`: "ContainerFrameItemButton.EnterButton" and "ExitButton", with the button (`ContainerFrameItemButtonMixin:OnEnter`, `OnLeave`). `GameTooltip:SetBagItem` is a poor hover signal: the button's `UpdateTooltip` is its `OnUpdate`, which sets the tooltip again on every tooltip refresh.
- `ContainerFrame.CloseBag` fires from each container frame's `OnHide`, so it also fires when another window hides the bags.
- Override bindings set from addon code cannot be cleared in combat, except by restricted code on a secure owner: `self:ClearBindings()` in a `SecureHandlerStateTemplate` state snippet (`RestrictedFrames.lua`). The owner here does it on `[combat]`.
- `INPUT_DEVICE_INTERFACE_TRANSITION (newMode, oldMode)` is documented for this client (`InputDocumentation.lua`), and Blizzard's `InputUtil.lua` handles it by tearing down one interface style and setting up the other without a reload. The toolkit's client notes say a style change reloads the UI; the source says it need not. The module reapplies its keys on the event either way.
- A secure button with `type = spell` and `target-bag`/`target-slot` casts, then uses the slot if the spell waits for an item target (`SecureTemplates.lua`, `OnActionButtonClick`). `type = item` with the same targets uses a key on a box.
- Container frames copy `ContainerFrameMixin` when made (`CreateFromMixins`), so a hook on the mixin misses them; hook each frame's `UpdateItems`.
- `AutoCastOverlayTemplate` (`Blizzard_UIPanelTemplates/Mainline/AutoCastTemplates.xml`) is a standalone frame: `Corners` always, `Shine` rotating when `ShowAutoCastEnabled(true)`.
- `C_Container.GetContainerItemEquipmentSetInfo(bag, slot)` returns whether the slot's item is in an equipment set.
- Lockbox peek, Forever hotfix of 2026-11-22: with auto-loot off, a picked box could be opened, closed with its loot still inside, and traded or mailed, and its contents could reroll. Blizzard made opening a box loot everything into the bags "as a temporary measure", and is working on a fix that "restores the ability to peek and partially loot lockboxes" ([Wowhead](https://www.wowhead.com/forever/news/blizzard-announces-lockbox-change-is-temporary-and-peeking-inside-lockboxes-will-383963), [exploit](https://www.wowhead.com/forever/news/players-can-no-longer-peek-inside-lockboxes-due-to-reroll-exploit-383956)). The module's rule holds under both behaviors: a picked box (`hasLoot`) is never picked again, and opening it stays the player's own right-click. Peek or not changes only what happens after that click.

## Untested in game

- Whether `C_Item.GetItemInfo` gives a `setID` for an item set piece, and `GET_ITEM_INFO_RECEIVED` turns a grey unloaded item to its action.
- Whether the options page's two checkboxes are reachable with the d-pad and repaint the marks when changed.
- Whether the marks overlays, our own frames anchored to Blizzard's item buttons at the button's strata and five levels above it, draw over the item and stay put as bag frames are raised.
- Whether the combat state driver drops the stick keys at the first moment of a fight with the bags open, and `PLAYER_REGEN_ENABLED` brings them back.

- Whether our priority overrides on the stick presses win while the gamepad bags hold focus.
- Whether `ContainerItemInfo.hasLoot` is false on a locked box and true once picked.
- Whether `IsAnyBagOpen()` is already false inside `ContainerFrame.CloseBag` (we wait a frame).
- Whether Disenchant, Pick Lock and Comprehend Scroll leave `SpellCanTargetItem()` true after the cast, which the secure button needs before it uses `target-bag`/`target-slot`.
- Whether a stick press still arrives as a key binding while SmartNavigation has turned off the gamepad cursor (`SetGamePadCursorControl(false)`).
- Whether `CURRENT_SPELL_CAST_CHANGED`, which opens or closes bags on item targeting, interrupts the cast before the slot is used.
