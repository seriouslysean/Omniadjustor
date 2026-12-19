# Voice

The Omniadjustor is a multi-tool that augments the player. It finds the right tool for each item and makes the choice easy.

Voiced lines show the Omniadjustor at work. Each opens "Boltgrip's Omniadjustor", then a noise, then a report.

## Lines

Every line lives in `Voice.lua`, keyed in `Locales/enUS.lua`.

- "Boltgrip's Omniadjustor clicks and whirs. Servo-balancers tuned! Augmenting visual acuity of usable items! Preparing optimal tool routines!": the first time the takeover starts.

## Rules

- Each line is said once ever, through the kit's `SayOnce`; its flag is listed for Once-Only Lines' reset at load (`RememberOnce`).
- Lines say what changed for the player, never a key, a button or where to turn it off.
- Lines say what the device does in the world, never what the screen shows: no bags, glows, dimming or keys.
- Nothing else speaks: casts, refusals and marks are silent, and diagnostics go to the log.
