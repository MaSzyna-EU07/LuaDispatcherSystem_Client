-- What is shown over the picture of a schematic (`SchematicOverlay`): which frame a tile gets, and where the overlay is drawn in the window.
local T = dofile("tests/helper.lua")
local Schematic = require("Schematic")
local SchematicView = require("SchematicView")
local PathMode = require("lua.core.Enums.PathMode")

---Returns a schematic of 4x3 empty tiles, shown from the point (100, 60) of the window at the scale 2.
local function newSchematic()
	SchematicView.setArea(100, 60, 1000, 800)
	local st = Schematic("Test", "T")
	st.w, st.h = 4, 3
	st:fill()
	st.view.x, st.view.y, st.view.scale = 0, 0, 2
	return st
end

T.test("a tile has the frame of the most important thing, and loses it once it ends", function()
	_Picker.mode = PickerMode.PROPERTIES
	local st = newSchematic()
	st.hoverX, st.hoverY = 1, 1
	st.overlay:collectFrames()
	assert(st.overlay:getFrame(st:assertGetTile(1, 1)) == TileFrameColor.HOVER and st.overlay:getFrame(st:assertGetTile(2, 1)) == nil)
	st:selectTile(1, 1)
	st:selectTile(2, 1)
	st.overlay:collectFrames()
	assert(st.overlay:getFrame(st:assertGetTile(1, 1)) == TileFrameColor.SELECTION, "over the one under the mouse")
	assert(st.overlay:getFrame(st:assertGetTile(2, 1)) == TileFrameColor.SELECTION)
	st:unselectAllTiles()
	st.hoverX, st.hoverY = nil, nil
	st.overlay:collectFrames()
	assert(next(st.overlay.frames) == nil)
end)

T.test("a route being set marks its start by its mode, and the tiles it can lead to", function()
	local st = newSchematic()
	st.isRouteTarget = function(_, tile) return tile.x == 4 end
	st.overlay:collectFrames()
	assert(next(st.overlay.frames) == nil, "no route being set")
	st.activeX, st.activeY = 2, 2
	st.overlay:collectFrames()
	assert(st.overlay:getFrame(st:assertGetTile(2, 2)) == TileFrameColor.ACTIVE)
	assert(st.overlay:getFrame(st:assertGetTile(4, 1)) == TileFrameColor.CLICKABLE and st.overlay:getFrame(st:assertGetTile(3, 1)) == nil)
	st.activeMode = PathMode.SHUNT
	st.overlay:collectFrames()
	assert(st.overlay:getFrame(st:assertGetTile(2, 2)) == TileFrameColor.ACTIVE_SHUNT)
	st.activeSubstitute = true
	st.overlay:collectFrames()
	assert(st.overlay:getFrame(st:assertGetTile(2, 2)) == TileFrameColor.ACTIVE_SUBSTITUTE)
end)

T.test("the overlay is drawn in the window over the tiles, and leaves no transformation behind", function()
	_Picker.mode = PickerMode.PROPERTIES
	local st = newSchematic()
	st:selectTile(3, 2)
	local depth, x, y, scale, rects = 0, 0, 0, 1, {}
	local previous = {}
	local stubs = {
		push = function() depth = depth + 1 end,
		pop = function() depth = depth - 1 end,
		translate = function(dx, dy) x, y = x + dx, y + dy end,
		scale = function(s) scale = scale * s end,
		rectangle = function(mode, rx, ry, w) table.insert(rects, {mode = mode, x = x + rx * scale, y = y + ry * scale, w = w * scale}) end,
	}
	for name, stub in pairs(stubs) do
		previous[name] = rawget(love.graphics, name)
		love.graphics[name] = stub
	end
	st.overlay:draw()
	for name in pairs(stubs) do
		love.graphics[name] = previous[name]
	end
	assert(depth == 0 and #rects == 2, #rects)
	local tileX, tileY = st:coordsToPos(3, 2)
	assert(rects[1].mode == "fill" and rects[1].x == tileX and rects[1].y == tileY and rects[1].w == 28, rects[1].x .. "," .. rects[1].y)
	assert(rects[2].mode == "line" and rects[2].x == tileX + 1 and rects[2].w == 26, "within the tile")
end)

T.finish()
