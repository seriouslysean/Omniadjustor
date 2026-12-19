# Development

## Setup

- Link the repository into the client and `/reload` after each change: `ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/Omniadjustor"`, and set `git config core.fileMode false` in that clone.
- Run checks on PUC Lua 5.1, built by the toolkit's `tools/setup-lua.sh`.

## Checks

- Run `scripts/check`: the pre-push hook and CI run the same. Turn the hook on once per clone: `git config core.hooksPath .githooks`.
- The steps are the toolkit's `module-check.sh`: syntax, shell, XML (`Bindings.xml` included), file modes, luacheck, conformance, the release build, and the specs on both builds.
- Add a global to `.luacheckrc` when the code first uses it.
- Casting runs only in the client: the specs check what the use key chooses, not the cast.

## Testing on the Steam Deck

- Run `scripts/deploy-deck` to check and copy the working build to the Deck.

## Embedded libraries

- LibStub, AceLocale-3.0 and the toolkit under `Libs/`, loaded in TOC order.
- `Libs/JigBoltgripToolkit`: change it in the toolkit, raise `MINOR`, copy the two files and the shared `tests/` files.

## Development commands

- `/omniadjustor help` lists them, and a tagged build has none.
- `/boltgrip log` shows each addon's run, `log all` the last lines, and `log clear` empties them.
- A working build logs each press with its action and reason, marks changes, the takeover and its pad keys, the game's error lines and casts.
- Check Test Marks, under Working Build in the options, to give each item with no action a stand-in by item class. Weapons and armor take Disenchant, miscellaneous items Pick Lock, consumables and recipes Comprehend. Quest items show grey. A stand-in casts nothing, and its press is logged.

## Tools

- `tools/seed.py`: builds `Data/Seed.lua` from wago.tools CSV exports (its docstring; design.md, "Seed tables"): `python3 -I tools/seed.py <folder> <build> [--allow-changes]`.

## Translations

- Every player string is in `Locales/enUS.lua` (AceLocale, keyed by the English text). Add a language as one more file in `Locales/`, listed in the TOC after `enUS.lua`, using Blizzard's own terms.

## Release

- A tag `v*` releases through the toolkit's `module-release.yml`; every tagged build is a tester build.
- `CHANGELOG.md` is the players' changelog.
