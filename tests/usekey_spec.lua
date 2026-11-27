-- Offline specs: the addon's real files on the kit's stand-in client. Each case names the bug it guards.
-- busted's own names are kept before this file switches to the client's real globals, which the addon
-- files read and busted's private spec environment would hide.
local describe, it, assert = describe, it, assert
setfenv(1, getfenv(0))
local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")

local ADDON = "AutoOmniadjustor"

local function load()
	client.ClearFrames()
	local ns = {}
	client.unset[ADDON .. "DB"] = true
	for line in io.lines(ADDON .. ".toc") do
		if line ~= "" and not line:find("^##") then
			assert(loadfile((line:gsub("\\", "/"))))(ADDON, ns)
		end
	end
	client.unset[ADDON .. "DB"] = nil
	return ns
end

-- The secure button as the client keeps it: attributes are recorded, scripts read back.
local function press(ns, marksOn)
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return marksOn end
	ns.TargetSlot = function() return 0, 1 end
	ns.ActionFor = function() return ns.ACTIONS.disenchant end
	rawset(_G, "InCombatLockdown", function() return false end)
	ns.button:GetScript("PreClick")(ns.button)
	return attributes
end

describe("use key", function()
	-- Owner, 2026-11-27: a stray right stick press with the bags open started Disenchant on an unmarked item.
	it("does nothing while the marks are off", function()
		local attributes = press(load(), false)
		assert.is_nil(attributes.type)
		assert.is_nil(attributes.spell)
	end)
	it("casts the marked item's action while the marks are on", function()
		local ns = load()
		local attributes = press(ns, true)
		assert.equals("spell", attributes.type)
		assert.equals(ns.ACTIONS.disenchant.value, attributes.spell)
	end)
end)
