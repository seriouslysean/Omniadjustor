# Development

## Setup

- Copy the working build into the Mac's game with `scripts/deploy-mac`, then `/reload`. Never link the repository into the game folder.
- Turn on the pre-push hook once per clone with `git config core.hooksPath .githooks`, unless the machine's own pre-push hook already runs `scripts/check`.
- Run checks on PUC Lua 5.1, built by the toolkit's `tools/setup-lua.sh`.

## Checks

- `scripts/check` runs the toolkit's shared module check. The pre-push hook and CI run the same.
- The steps are the toolkit's `module-check.sh`: syntax, shell, XML (`Bindings.xml` included), file modes, luacheck, conformance (as each class the code names, as a beta and as a release), and the specs.
- Add a global to `.luacheckrc` when the code first uses it.
- Casting runs only in the client. The specs check what the use key chooses, not the cast.

## Testing on the Steam Deck

- Run `scripts/deploy-deck` to check and copy the working build to the Deck.

## Embedded libraries

- LibStub, AceLocale-3.0 and the toolkit under `Libs/`, loaded in TOC order.
- `Libs/JigBoltgripToolkit`: change it in the toolkit, raise its version (`MINOR`), then bring it in with the toolkit's `tools/sync-modules.sh`.

## Development commands

- They live in `Troubleshooting.lua`, which only a checkout or a test copy loads (`Omniadjustor.toc`, `.pkgmeta`). `/omniadjustor help` lists them.
- `/boltgrip log` shows each addon's log for this session, `log all` adds the saved sessions, and `log clear` empties them.
- A beta logs each press with its action and reason, marks changes and the takeover. A working build adds the pad keys, timings, and the cast and the game's error lines that follow a press within 10 seconds. A release logs only what the toolkit writes.
- Check Test Marks, under Working Build in the options, to give each item with no action a stand-in by item class. Weapons and armor take Disenchant, miscellaneous items Pick Lock, consumables and recipes Comprehend. Quest items show grey. A stand-in shows the action's icon and tooltip line, casts nothing, and its press is logged.

## Tools

- `tools/seed.py`: builds `Data/Seed.lua` from wago.tools CSV exports (its docstring; design.md, "Seed tables"): `python3 -I tools/seed.py <folder> <build> [--allow-changes]`.

## Translations

- Every player string is in `Locales/enUS.lua` (AceLocale, keyed by the English text). Add a language as one more file in `Locales/`, listed in the TOC after `enUS.lua`, using Blizzard's own terms.

## Release

- A tag `v*` releases through the toolkit's `module-release.yml`. A tag with "beta" in it is a beta, and any other is a release (toolkit decision 0135).
- `CHANGELOG.md` is the players' changelog.
