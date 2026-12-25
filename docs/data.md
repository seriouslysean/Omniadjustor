# Data

Options save on the account, in `OmniadjustorDB`. A character with Character Specific Settings on uses its own, in `OmniadjustorCharDB`.

- `OmniadjustorDB.allowEpics`, `allowItemSets`, `takeoverToggle`: `false` by default, read by Disenchant Epics, Disenchant Item Sets and Press to Toggle.
- `OmniadjustorDB.refused`: items the game refused to disenchant, item ID to the client build that refused it. Missing until the first one. An entry from another build is ignored.
- `OmniadjustorDB.testMarks`: a working build's Test Marks, always the account's.
- `OmniadjustorCharDB.characterSettings`: `false` by default. On uses this character's `settings`.
- `OmniadjustorCharDB.settings`: the same options as the account's. It is missing until Character Specific Settings is first turned on, and stays when it is turned off.
- `OmniadjustorCharDB.character`: the toolkit's number for the character.

`OmniadjustorDB` also holds the schema number, the told flag (`takeoverTold`: the takeover line was said once), `onceKeys` (the toolkit's list of those flags, so its Once-Only Lines reset can clear them), the toolkit's log, and `characters`, how many character numbers it has given. The log keeps the last 20 sessions, up to 2 MB, one text each. What it holds depends on the build (`docs/dev.md`, "Development commands").

Nothing is sent to other players.
