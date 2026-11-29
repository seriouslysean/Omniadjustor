# Using Omniadjustor

Disenchant, pick locks and read scrolls straight from your bags, with a controller or a keyboard.

- Open your bags and press the marks key: every item you can act on lights up with the pet bar's autocast corners. Purple for Disenchant, the rogue color for Pick Lock and keys, the mage color for Comprehend Scroll.
- The item you have selected, or are pointing at, gets the circling lights. With the marks on, press the use key to act on it; with them off, the use key does nothing.
- Items in your equipment sets are never touched.
- Grey corners mark a weapon or armor piece the use key won't disenchant: a quest item, one outside the item levels the game disenchants, or an epic or item set piece your options don't allow. An item that has not loaded yet shows grey until it does. The use key does nothing on it.
- Grey corners also mark a lockbox or scroll your skill is too low for, once you know Pick Lock or Comprehend Scroll. A lockbox you hold a usable key for shows the key's color instead.
- Allow Epics and Allow Item Sets, off until you check them, let the use key disenchant epics and pieces of item sets. Each character has its own. An epic in an item set needs both. Legendaries are never disenchanted.

## Setup

On a controller, nothing to set up: with your bags open, press the left stick to show marks and the right stick to use the marked item.

On a keyboard, bind both keys under Settings → AddOns → Jig Boltgrip's Toolkit → Omniadjustor, or under Keybindings → Jig Boltgrip's Toolkit.

## Commands

`/omniadjustor` (or `/boltgrip omniadjustor`) opens the options. `/omniadjustor help` lists every command.

## Reporting a problem

Omniadjustor logs data while you play that can be sent with any bug reports to help fix any issues. It is in `WTF\Account\<account>\SavedVariables\Omniadjustor.lua`, in the game's Forever folder, written when you log out or reload. Your characters are numbered in it, not named; the text of a game error can still hold another player's name.

- A friend testing a beta: send the file to whoever gave you the addon, on Discord or by text.
- Everyone else: attach it to an [issue](https://github.com/seriouslysean/Omniadjustor/issues).
