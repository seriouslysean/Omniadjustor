-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- Every chat line as a noise and a report; the library prints "Boltgrip's Omniadjustor <noise>. <report>".
-- The noise has no end mark; each beat of the report ends in "!".
ns.voice = {
	-- The first time the takeover starts, said once. The noise is the Servo robot's (creature 2922, broadcast text 899).
	takeover = { noise = L["clicks and whirs"],
		report = L["Servo-balancers tuned! Augmenting visual acuity of usable items! Preparing optimal tool routines!"] },
}
