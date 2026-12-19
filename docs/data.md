# Data

`OmniadjustorCharDB`, per character, holds the schema number and the options (`allowEpics`, `allowItemSets`, read by Disenchant Epics and Disenchant Item Sets, and `takeoverToggle`, read by Press to Toggle). A working build adds `testMarks`, read by Test Marks, and `character`, the toolkit's number for the character, which a tester build (every release is one) gives it.

`OmniadjustorDB` holds the schema number, the told flag (`takeoverTold`: the takeover line was said once), `onceKeys` (the toolkit's list of those flags, so its Once-Only Lines reset can clear them), the log (`devLog`), and `characters`, how many character numbers a tester build has given. Every release is a tester build. Its log keeps only the toolkit's lines and the lines in `ns.module.testerKeep`, at most 4,000, and names no character. A working build's log keeps everything, character names included.

Nothing is sent to other players.
