-- The view of a schematic (`SchematicView`): zooming around a point, fitting into the window, moving with the mouse, and what the schematic
-- does with it.
local T = dofile("tests/helper.lua")
local SchematicView = require("SchematicView")
local Schematic = require("Schematic")
local Project = require("Project")

---Returns a view of the given size, shown at the given scale in an area of 1000x800 pixels at (0, 60), with a pane of 200x400 in its corner.
local function viewOf(w, h, scale)
	SchematicView.setArea(0, 60, 1000, 800, 200, 400)
	local view = SchematicView()
	view:setSize(w, h)
	view.scale = scale
	return view
end

T.test("zooming keeps the place under the mouse, and stops at the limits", function()
	local view = viewOf(800, 300, 1)
	local x, y = view:fromWindow(405, 260)
	view:zoom(2, 405, 260)
	assert(view.scale == 1.5)
	local newX, newY = view:fromWindow(405, 260)
	assert(math.abs(newX - x) <= 1 and math.abs(newY - y) <= 1, newX .. "," .. newY)
	view:zoom(100, 405, 260)
	assert(view.scale == 4)
	view:zoom(-100)
	assert(view.scale == 0.5)
end)

T.test("a point goes to the window and back", function()
	local view = viewOf(800, 300, 2)
	view.x, view.y = -100, 40
	local x, y = view:toWindow(70, 30)
	assert(x == 40 and y == 160, x .. "," .. y)
	x, y = view:fromWindow(x, y)
	assert(x == 70 and y == 30)
end)

T.test("fitting shows the whole in the center, without going under the pane in the corner", function()
	-- A wide one goes above the pane: 1000x400.
	local view = viewOf(800, 200, 4)
	view:fit()
	assert(view.scale == 1.25 and view.x == 0 and view.y == 75, view.scale .. ": " .. view.x .. "," .. view.y)
	-- A tall one goes on the left of it: 800x800.
	view = viewOf(300, 390, 1)
	view:fit()
	assert(view.scale == 2 and view.x == 100 and view.y == 10, view.scale .. ": " .. view.x .. "," .. view.y)
	-- One too large even for the smallest scale, and a tiny one.
	view = viewOf(5000, 5000, 1)
	view:fit()
	assert(view.scale == 0.5)
	view = viewOf(10, 10, 1)
	view:fit()
	assert(view.scale == 4)
end)

T.test("a view shown for the first time takes the given scale, or a smaller one if it would not fit, and keeps its own later", function()
	local view = viewOf(100, 100, 1)
	view:open(1.5)
	assert(view.scale == 1.5)
	view:open(3)
	assert(view.scale == 1.5, "shown already")
	view = viewOf(800, 200, 1)
	view:open(3)
	assert(view.scale == 1.25)
end)

T.test("dragging moves the view, a press without a move is a click, and a part always stays in the area", function()
	local view = viewOf(400, 300, 1)
	view.x, view.y = 10, 10
	view:startDrag(500, 500)
	view:update(502, 501)
	assert(view.x == 10 and view:endDrag(), "a click")
	view:startDrag(500, 500)
	view:update(530, 480)
	assert(view.x == 40 and view.y == -10)
	view:update(501, 500)
	assert(view.x == 11 and view.y == 10, "also back to where it started")
	-- Zoomed while moved: the next move goes on from there.
	view:zoom(1, 501, 500)
	local x, y = view.x, view.y
	view:update(511, 500)
	assert(math.abs(view.x - x - 10) < 0.001 and math.abs(view.y - y) < 0.001, view.x .. "," .. view.y)
	assert(not view:endDrag())
	assert(not view:endDrag(), "not pressed")
	view.scale = 1
	view:startDrag(0, 0)
	view:update(-5000, 5000)
	assert(view.x == 60 - 400 and view.y == 800 - 60, view.x .. "," .. view.y)
end)

T.test("a place out of sight or under the pane is moved to the center, one which can be seen is left", function()
	local view = viewOf(2000, 1000, 1)
	view.x, view.y = 0, 0
	view:show(500, 300, 14, 14)
	assert(view.x == 0 and view.y == 0)
	view:show(900, 700, 14, 14)
	assert(view.x == 500 - 907 and view.y == 400 - 707, "under the pane")
	view.x, view.y = 0, 0
	view:show(1500, 300, 14, 14)
	assert(view.x == 500 - 1507 and view.y == 400 - 307, "out of sight")
end)

T.test("each schematic keeps its own zoom, and the ones opened later take the one used last", function()
	SchematicView.setArea(0, 60, 1000, 800)
	local scale = _Settings.scale
	_Settings.scale = 1
	local p = setmetatable({schematicIndex = {}, schematics = {}}, {__index = Project})
	for _, id in ipairs({"A", "B", "C"}) do
		p.schematics[id] = Schematic(id, id)
	end
	p:setCurrentSchematic("A")
	p:setCurrentSchematic("B")
	p.schematics.B:zoom(2)
	p:setCurrentSchematic("A")
	assert(p.schematics.A.view.scale == 1 and p.schematics.B.view.scale == 1.5)
	p:setCurrentSchematic("C")
	assert(p.schematics.C.view.scale == 1.5)
	_Settings.scale = scale
end)

T.test("the middle button picks the tile when it is clicked and moves the schematic when it is dragged", function()
	SchematicView.setArea(0, 60, 1000, 800)
	local st = Schematic("Test", "T")
	local picked = {}
	local previousPicker, isMouseInUI = _Picker, _UI.isMouseInUI
	---@diagnostic disable-next-line: assign-type-mismatch, missing-fields
	_Picker = {mode = PickerMode.PROPERTIES, isMouseInUI = function() return false end, pickTile = function(_, tile) table.insert(picked, tile) end}
	---@diagnostic disable-next-line: duplicate-set-field
	_UI.isMouseInUI = function() return false end
	_MouseX, _MouseY = st:coordsToPos(2, 2)
	_MouseX, _MouseY = _MouseX + 5, _MouseY + 5
	st:mousepressed(_MouseX, _MouseY, 3)
	st:update(0)
	st:mousereleased(_MouseX, _MouseY, 3)
	assert(#picked == 1 and picked[1] == st:getTile(2, 2))
	local x = st.view.x
	st:mousepressed(_MouseX, _MouseY, 3)
	_MouseX = _MouseX + 50
	st:update(0)
	st:mousereleased(_MouseX, _MouseY, 3)
	assert(#picked == 1 and st.view.x == x + 50)
	assert(st.hoverX == 2 and st.hoverY == 2, "the same tile is still under the mouse")
	-- Over the picker, above the area, nothing is under the mouse, even with the schematic moved there.
	st.view.y = -20
	_MouseY = 50
	st:update(0)
	assert(st.hoverX == nil and st.hoverY == nil)
	_MouseX, _MouseY = 0, 0
	_Picker, _UI.isMouseInUI = previousPicker, isMouseInUI
end)

T.finish()
