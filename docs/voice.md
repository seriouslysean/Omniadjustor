# Voice

Voiced lines show the Omniadjustor at work. Each opens "Boltgrip's Omniadjustor", then a noise, then a report.

## Lines

Every line lives in `Voice.lua`, keyed in `Locales/enUS.lua`.

- "Boltgrip's Omniadjustor clicks into place. Servo-balancers tuned! Marking usable items while the bags are open!": the first time the left stick press is taken while the bags are open.
- "Boltgrip's Omniadjustor whirs into place. Servo-balancers calibrated! Using the selected item while the bags are open!": the first time the right stick press is taken.

## Rules

- Each line is said once ever, through the kit's `SayOnce`; its flag is listed for Once-Only Lines' reset at load (`RememberOnce`).
- Lines say what changed for the player, never a key, a button or where to turn it off.
- Nothing else speaks: casts, refusals and marks are silent, and diagnostics go to the log.
