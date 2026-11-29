-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- Every chat line as a noise and a report; the library prints "Boltgrip's Omniadjustor <noise>. <report>".
-- The noise has no end mark; each beat of the report ends in "!".
ns.voice = {
	-- The first time each stick press is borrowed while the bags are open, said once.
	marksStick = { noise = L["clicks into place"],
		report = L["Servo-balancers tuned! Marking usable items while the bags are open!"] },
	actStick = { noise = L["whirs into place"],
		report = L["Servo-balancers calibrated! Using the selected item while the bags are open!"] },
}
