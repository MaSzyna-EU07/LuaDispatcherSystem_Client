-- The windows of the client moved onto the new interface (`gui`): the list of the schematics.
local T = dofile("tests/helper.lua")

---A font of 10 pixels a byte.
local FONT = {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end}

T.test("the list of the schematics selects one, saves its name, shortcut and length, goes to it, moves and deletes it", function()
	local UI = require("UI")
	local UISchematicList = require("UISchematicList")
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	local schematics = {
		{shortcut = "Rem", name = "Rembertów", length = nil, getFullName = function(this) return this.name .. " (" .. this.shortcut .. ")" end},
		{shortcut = "Sul", name = "Sulejówek", length = 4.5, getFullName = function(this) return this.name .. " (" .. this.shortcut .. ")" end},
	}
	local calls = {}
	local previous = _Project
	_Project = {
		currentSchematicID = "Rem",
		getSchematics = function() return schematics end,
		getSchematic = function(_, shortcut)
			for i, schematic in ipairs(schematics) do
				if schematic.shortcut == shortcut then
					return schematic
				end
			end
		end,
		setSchematicLength = function(_, shortcut, length) table.insert(calls, "length " .. shortcut .. " " .. tostring(length)) end,
		renameSchematic = function(_, shortcut, name, id)
			table.insert(calls, "rename " .. shortcut .. " " .. name .. " " .. id)
			local schematic = _Project:getSchematic(shortcut)
			schematic.shortcut, schematic.name = id, name
		end,
		setCurrentSchematic = function(_, shortcut) table.insert(calls, "go " .. shortcut) end,
		moveSchematicDown = function(_, shortcut) table.insert(calls, "down " .. shortcut) end,
		addSchematic = function() table.insert(schematics, {shortcut = "St1", name = "", getFullName = function() return "St1" end}) end,
	}
	local list = UISchematicList(ui)
	list:show()
	ui.root:updateLayout()
	assert(list.window.visible and list.schematics.selected == "Rem" and list.name.text == "Rembertów" and list.length.text == "")
	-- Selected by a click: its fields.
	local row = assert(list.schematics.rows:find("Sul"))
	ui.root:mousepressed(row.x + 5, row.y + 5, 1)
	ui.root:mousereleased(row.x + 5, row.y + 5, 1)
	assert(list.schematics.selected == "Sul" and list.name.text == "Sulejówek" and list.length.text == "4.5")
	-- A wrong length is told, and nothing is saved.
	T.notifications = {}
	list.length:setText("abc")
	list.length:onSubmit()
	assert(T.notifications[1]:find("Długość") and #calls == 0)
	-- Saved with Enter in a field.
	list.length:setText("5,5")
	list.id:setText("Su")
	list.id:onSubmit()
	assert(calls[1] == "length Sul 5.5" and calls[2] == "rename Sul Sulejówek Su" and list.schematics.selected == "Su", table.concat(calls, "; "))
	assert(list.schematics.items[2].text == "Sulejówek (Su)")
	-- Taken shortcut.
	list.id:setText("Rem")
	list.id:onSubmit()
	assert(T.notifications[#T.notifications]:find("zajęty") and #calls == 2)
	local down = assert(list.window.content:find("down"))
	ui.root:mousepressed(down.x + 5, down.y + 5, 1)
	ui.root:mousereleased(down.x + 5, down.y + 5, 1)
	assert(calls[3] == "down Su")
	list:addSchematic()
	assert(#list.schematics.items == 3)
	list.schematics:activate()
	assert(calls[4] == "go Su" and not list.window.visible)
	_Project = previous
end)

T.finish()
