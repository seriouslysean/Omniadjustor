-- Offline specs: the addon's real files on the kit's stand-in client. Each case names the bug it guards.
-- busted's own names are kept before this file switches to the client's real globals, which the addon
-- files read and busted's private spec environment would hide.
local describe, it, assert = describe, it, assert
setfenv(1, getfenv(0))
local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")

local ADDON = "Omniadjustor"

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
	-- A stray right stick press with the bags open started Disenchant on an unmarked item.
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

describe("stick keys", function()
	local ACT, MARKS = "CLICK OmniadjustorButton:LeftButton", "CLICK OmniadjustorMarksButton:LeftButton"
	local cases = {
		{ name = "borrow both stick presses with no keys of the player's own", bound = {},
			want = { PADRSTICK = "OmniadjustorButton", PADLSTICK = "OmniadjustorMarksButton" } },
		-- A stick bound to one command was taken for the other, which had no key.
		{ name = "leave the right stick to the marks when the player bound it to them", bound = { PADRSTICK = MARKS }, want = {} },
		{ name = "leave the left stick to the use key when the player bound it to it", bound = { PADLSTICK = ACT }, want = {} },
	}
	for _, case in ipairs(cases) do
		it(case.name, function()
			local ns = load()
			local taken = {}
			ns.toolkit.IsGamepadUI = function() return true end
			ns.BagsOpen = function() return true end
			ns.db = ns.db or {}
			rawset(_G, "InCombatLockdown", function() return false end)
			rawset(_G, "GetBindingKey", function(action)
				for key, bound in pairs(case.bound) do if bound == action then return key end end
			end)
			rawset(_G, "GetBindingAction", function(key) return case.bound[key] or "" end)
			rawset(_G, "SetOverrideBindingClick", function(_, _, key, button) taken[key] = button end)
			ns.ApplyBindings()
			assert.are.same(case.want, taken)
		end)
	end
end)
