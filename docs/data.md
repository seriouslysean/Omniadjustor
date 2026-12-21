# Data

`OmniadjustorCharDB`, per character, holds the schema number and the options (`allowEpics`, `allowItemSets`, read by Disenchant Epics and Disenchant Item Sets, and `takeoverToggle`, read by Press to Toggle). A working build adds `testMarks`, read by Test Marks. `character` is the toolkit's number for the character.

`OmniadjustorDB` holds the schema number, the told flag (`takeoverTold`: the takeover line was said once), `onceKeys` (the toolkit's list of those flags, so its Once-Only Lines reset can clear them), the toolkit's log, and `characters`, how many character numbers it has given. The log keeps the last 20 sessions, up to 2 MB, one text each. What it holds depends on the build (`docs/dev.md`, "Development commands").

Nothing is sent to other players.
