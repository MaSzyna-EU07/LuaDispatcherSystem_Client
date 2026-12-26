local TileGrid = require("lua.core.TileGrid")
local Tile = require("lua.core.Tile")
local TileList = require("TileList")
local SchematicView = require("SchematicView")
local Tooltip = require("Tooltip")
local RailTool = require("PickerModes.RailTool")
local Pathfinder = require("lua.core.Pathfinder.Pathfinder")
local PathMode = require("lua.core.Enums.PathMode")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local TimetableStopState = require("lua.core.Enums.TimetableStopState")
local Protocol = require("lua.core.Protocol")
local LineQueueView = require("LineQueueView")
local TrainStatusView = require("TrainStatusView")
local TrackHoldView = require("TrackHoldView")

---Colors of the station timetable rows, depending on the state of the train's stop at that station.
---@type table<TimetableStopState, [number, number, number]>
local TIMETABLE_STOP_STATE_COLORS = {
	[TimetableStopState.PENDING] = {1, 1, 1},
	[TimetableStopState.CURRENT] = {1, 1, 0},
	[TimetableStopState.SERVED] = {0.6, 0.6, 0.6},
	[TimetableStopState.SKIPPED] = {1, 0.5, 0}
}
---Color of a time in the station timetable if the train has arrived or departed according to the plan.
local TIMETABLE_ON_TIME_COLOR = {0, 1, 0}
---Color of a time in the station timetable if the train has arrived or departed late.
local TIMETABLE_LATE_COLOR = {1, 0.3, 0.3}
---Color of a time in the station timetable if the train has arrived or departed early.
local TIMETABLE_EARLY_COLOR = {0, 1, 1}

---A schematic in the editor, comprised of tiles (see `TileGrid`).
---@class Schematic : TileGrid
---@overload fun(name, shortcut): Schematic
local Schematic = TileGrid:derive("Schematic")

function Schematic:new(name, shortcut)
	TileGrid.new(self, shortcut)
	---Where this schematic is on the screen and how much it is zoomed. Kept until the program is closed.
	self.view = SchematicView()
	self.TILE_SIZE = 14
	---For how many seconds a tile with a problem with a route is highlighted, see `:highlightTile()`.
	self.PROBLEM_HIGHLIGHT_TIME = 3
	self.CANVAS_MARGIN = 2

	if type(name) == "table" then
		self:deserialize(name)
	else
		self.name = name
		-- Populate the schematic with empty tiles.
		self:fill()
	end

	self.synced = true

	self.hoverX, self.hoverY = nil, nil
	self.hoverPartX, self.hoverPartY = nil, nil
	self.hoverLineX, self.hoverLineY = nil, nil
	self.selectedTiles = TileList()
	---How many calls of `:changeSelection()` are going on: the UI is told about the selection only when the outermost one ends.
	self.selectionBatch = 0
	---Whether the selection has changed during `:changeSelection()`.
	self.selectionChanged = false
	self.dragX, self.dragY = nil, nil
	self.railTool = RailTool(self)
	self.activeX, self.activeY = nil, nil
	self.activeMode = PathMode.TRAIN
	self.activeW24 = true
	---Whether the substitute signal (Sz) is to be lit by hand on the semaphore chosen (Ctrl), instead of setting a route, see `:clickSemaphore()`.
	self.activeSubstitute = false
	---@alias TileHighlight {x: integer, y: integer, type: integer, t: number, duration: number, delQueue: boolean?}
	---@type TileHighlight[]
	self.tileHighlights = {}
	---@type table<Tile, TileColorEntry>
	self.tileFrameColors = {}
	---The time the frames of the trains marked pulse by, in seconds, see `:drawFrameTrains()`.
	self.markPulseTime = 0
	---@type table<Tile, Tooltip>
	self.tileTooltips = {}
	self.tileTooltipsEnabled = false
	---@type Path?
	self.pathTest = nil
	---@type Pathfinder?
	self.pathfinderTest = nil

	self.canvas = nil
	self:generateCanvas()
end

---Generates a new canvas for all of the tiles to be drawn on.
---This should be called each time the schematic size changes.
---@private
function Schematic:generateCanvas()
	local w, h = self.TILE_SIZE * self.w + self.CANVAS_MARGIN * 2, self.TILE_SIZE * self.h + self.CANVAS_MARGIN * 2
	self.canvas = love.graphics.newCanvas(w, h)
	self.view:setSize(w, h)
end

---Updates the Schematic's logic.
---@param dt number Time delta in seconds.
function Schematic:update(dt)
	self.view:update(_MouseX, _MouseY)
	self.hoverX, self.hoverY = nil, nil
	self.hoverPartX, self.hoverPartY = nil, nil
	self.hoverLineX, self.hoverLineY = nil, nil
	if not _UI:isMouseInUI() and SchematicView.isInArea(_MouseX, _MouseY) then
		self.hoverX, self.hoverY = self:posToCoords(_MouseX, _MouseY)
		self.hoverPartX, self.hoverPartY = self:posToPartCoords(_MouseX, _MouseY)
		if self.hoverX and self.hoverY and self.hoverPartX and self.hoverPartY then
			-- The grid line closest to the mouse cursor, used when adding rows and columns.
			self.hoverLineX, self.hoverLineY = self.hoverX + math.floor(self.hoverPartX * 2), self.hoverY + math.floor(self.hoverPartY * 2)
		end
	end
	self.railTool:update(dt)
	self.markPulseTime = self.markPulseTime + dt

	-- Update the tooltip.
	local hoveredTile = self:getHoveredTile()
	if hoveredTile then
		local text = self:getTileTooltip(hoveredTile)
		if text then
			_Tooltip:setText(text)
			_Tooltip:setPos(self:coordsToPos(hoveredTile.x + 0.5, hoveredTile.y))
			_Tooltip:setAnchor(0.5, 1)
		end
	end

	-- Update the pathfinder test.
	if self.pathfinderTest then
		local tile = self.pathfinderTest:getNextUnexploredTile()
		self.pathTest = tile and self.pathfinderTest:getPath(tile)
		local result = self.pathfinderTest:findPathStep()
		if result ~= nil then
			if result then
				self.pathfinderTest:extendPath(self.pathTest)
				local itineraries = self.pathfinderTest:getItineraries(self.pathTest)
				for i, itinerary in ipairs(itineraries) do
					itinerary:examine()
				end
			end
			self.pathfinderTest = nil
			print(result and "SUCCESS" or "FAILURE")
		end
	end
end

---Updates the highlights of the tiles (see `:highlightTile()`) and removes the ones which have gone out.
---@param dt number Time delta in seconds.
function Schematic:updateTileHighlights(dt)
	for i, highlight in ipairs(self.tileHighlights) do
		highlight.t = highlight.t + dt
		if highlight.t >= highlight.duration then
			highlight.delQueue = true
		end
	end
	_Utils.removeDeadObjects(self.tileHighlights)
end

---Returns the full display name of this schematic.
---@return string
function Schematic:getFullName()
	return string.format("%s [%s]", self.name, self.shortcut)
end

---Returns the coordinates of the tile based on the global onscreen position, including fractions.
---If there is no tile (out of bounds), returns `nil`.
---@param x number Global X position within the window.
---@param y number Global Y position within the window.
---@return number?, number?
function Schematic:posToFullCoords(x, y)
	local canvasX, canvasY = self.view:fromWindow(x, y)
	local tileX = (canvasX - self.CANVAS_MARGIN) / self.TILE_SIZE + 1
	local tileY = (canvasY - self.CANVAS_MARGIN) / self.TILE_SIZE + 1
	if tileX >= 1 and tileY >= 1 and tileX < self.w + 1 and tileY < self.h + 1 then
		return tileX, tileY
	end
end

---Returns the coordinates of the tile based on the global onscreen position.
---If there is no tile (out of bounds), returns `nil`.
---@param x number Global X position within the window.
---@param y number Global Y position within the window.
---@return integer?, integer?
function Schematic:posToCoords(x, y)
	local tileX, tileY = self:posToFullCoords(x, y)
	if tileX and tileY then
		return math.floor(tileX), math.floor(tileY)
	end
end

---Returns the partial coordinates within the hovered tile, from 0 to 1.
---If there is no tile (out of bounds), returns `nil`.
---@param x number Global X position within the window.
---@param y number Global Y position within the window.
---@return number?, number?
function Schematic:posToPartCoords(x, y)
	local tileX, tileY = self:posToFullCoords(x, y)
	if tileX and tileY then
		return tileX % 1, tileY % 1
	end
end

---Returns the global onscreen position of the top left corner of the specified tile.
---@param tileX integer Tile X coordinate.
---@param tileY integer Tile Y coordinate.
---@return number, number
function Schematic:coordsToPos(tileX, tileY)
	return self.view:toWindow(self:coordsToCanvasPos(tileX, tileY))
end

---Returns the on-canvas position of the top left corner of the specified tile.
---@param tileX integer Tile X coordinate.
---@param tileY integer Tile Y coordinate.
---@return number, number
function Schematic:coordsToCanvasPos(tileX, tileY)
	return (tileX - 1) * self.TILE_SIZE + self.CANVAS_MARGIN, (tileY - 1) * self.TILE_SIZE + self.CANVAS_MARGIN
end

---Returns the specified position snapped to the tile edge or center.
---@param x number X coordinate.
---@param y number Y coordinate.
---@param margin number Number in range [0, 0.5]. The margin of edge attraction at the cost of attraction to the center, in tiles.
---@return number, number
function Schematic:coordsSnapToCenterAndEdges(x, y, margin)
	if x % 1 >= 1 - margin then
		x = math.ceil(x)
	elseif x % 1 >= margin then
		x = math.floor(x) + 0.5
	else
		x = math.floor(x)
	end
	if y % 1 >= 1 - margin then
		y = math.ceil(y)
	elseif y % 1 >= margin then
		y = math.floor(y) + 0.5
	else
		y = math.floor(y)
	end
	return x, y
end

---Tells the UI that the selection of tiles has changed, so that the right pane shows the values of the tiles selected now:
---at once, or at the end of `:changeSelection()` if it is going on.
---@private
function Schematic:onSelectionChanged()
	if self.selectionBatch > 0 then
		self.selectionChanged = true
		return
	end
	_UI:onSelectedTilesChanged(self.selectedTiles)
end

---Does the given changes of the tiles or of their selection, and tells the UI about the selection once at the end, if it has changed
---(see `:onSelectionChanged()`), as rebuilding the right pane for each tile would freeze the editor with many tiles selected.
---@private
---@param f fun() The changes.
---@param always boolean? Whether the UI is told at the end anyway, e.g. as the selected tiles have moved, which the right pane shows.
function Schematic:changeSelection(f, always)
	self.selectionBatch = self.selectionBatch + 1
	f()
	self.selectionBatch = self.selectionBatch - 1
	if always then
		self.selectionChanged = true
	end
	if self.selectionBatch == 0 and self.selectionChanged then
		self.selectionChanged = false
		_UI:onSelectedTilesChanged(self.selectedTiles)
	end
end

---Destroys a tile at provided coordinates. Note that it is not replaced!
---Use `:setTile()` instead.
---@param x integer X coordinate of the tile.
---@param y integer Y coordinate of the tile.
function Schematic:destroyTile(x, y)
	self:unselectTile(x, y)
	-- Unmark the destroyed tile.
	if self.activeX == x and self.activeY == y then
		self.activeX, self.activeY = nil, nil
	end
	if self.dragX == x and self.dragY == y then
		self.dragX, self.dragY = nil, nil
	end
end

---Sets a tile at provided coordinates. This destroys the tile that was there previously.
---If a tile is specified that was previously somewhere on the schematic, it will be replaced with an empty tile to prevent duplication.
---@param x integer X coordinate of the tile.
---@param y integer Y coordinate of the tile.
---@param tile Tile? The tile to be set at position. If not specified, an empty Tile will be placed instead.
---@param move boolean? If `true`, the `tile` will be moved there, and its previous position will be replaced by an empty tile.
function Schematic:setTile(x, y, tile, move)
	self:destroyTile(x, y)
	self.tiles[x][y] = tile or Tile(self, x, y)
	if tile then
		if move then
			-- Replace the previous position with an empty tile.
			self.tiles[tile.x][tile.y] = Tile(self, tile.x, tile.y)
		end
		tile.x, tile.y = x, y
	end
end

---Recalculates tiles' internal X and Y coordinates to make sure they align with the schematic's layout.
---@private
function Schematic:recalculateTilePositions()
	self:forEachTile(function(tile, x, y)
		tile.x, tile.y = x, y
	end)
end

---Returns the currently hovered tile, if any.
---@return Tile?
function Schematic:getHoveredTile()
	return self:getTile(self.hoverX, self.hoverY)
end

---Returns the currently hovered tile, or throws an error if no tile is hovered.
---@return Tile
function Schematic:assertGetHoveredTile()
	return self:assertGetTile(self.hoverX, self.hoverY)
end

---Returns the currently active tile, if any.
---@return Tile?
function Schematic:getActiveTile()
	return self:getTile(self.activeX, self.activeY)
end

---Returns the currently active tile, or throws an error if no tile is active.
---@return Tile
function Schematic:assertGetActiveTile()
	return self:assertGetTile(self.activeX, self.activeY)
end

---Returns whether the tile at provided coordinates is currently selected.
---@param x integer X coordinate of the tile.
---@param y integer Y coordinate of the tile.
---@return boolean
function Schematic:isTileSelected(x, y)
	return self.selectedTiles:contains(self:assertGetTile(x, y))
end

---Returns whether exactly one tile is selected.
---@return boolean
function Schematic:isSingleSelecting()
	return self.selectedTiles:size() == 1
end

---Selects a tile at provided coordinates, if it is not selected yet.
---@param x integer X coordinate of the tile.
---@param y integer Y coordinate of the tile.
function Schematic:selectTile(x, y)
	local added = self.selectedTiles:insertOnce(self:assertGetTile(x, y))
	if added then
		self:onSelectionChanged()
	end
end

---Unselects a tile at provided coordinates, if it is currently selected.
---@param x integer X coordinate of the tile.
---@param y integer Y coordinate of the tile.
function Schematic:unselectTile(x, y)
	local removed = self.selectedTiles:removeFirst(self:assertGetTile(x, y))
	if removed then
		self:onSelectionChanged()
	end
end

---Selects a rectangle of tiles at provided coordinates.
---@param x integer X coordinate of the tile at the top left corner.
---@param y integer Y coordinate of the tile at the top left corner.
---@param w integer Width of the selection, in tiles.
---@param h integer Height of the selection, in tiles.
function Schematic:selectRectTiles(x, y, w, h)
	local changed = false
	for ox = 0, w - 1 do
		for oy = 0, h - 1 do
			local added = self.selectedTiles:insertOnce(self:assertGetTile(x + ox, y + oy))
			changed = changed or added
		end
	end
	if changed then
		self:onSelectionChanged()
	end
end

---Unselects a rectangle of tiles at provided coordinates.
---@param x integer X coordinate of the tile at the top left corner.
---@param y integer Y coordinate of the tile at the top left corner.
---@param w integer Width of the selection, in tiles.
---@param h integer Height of the selection, in tiles.
function Schematic:unselectRectTiles(x, y, w, h)
	local changed = false
	for ox = 0, w - 1 do
		for oy = 0, h - 1 do
			local removed = self.selectedTiles:removeFirst(self:assertGetTile(x + ox, y + oy))
			changed = changed or removed ~= nil
		end
	end
	if changed then
		self:onSelectionChanged()
	end
end

---Unselects all tiles.
function Schematic:unselectAllTiles()
	if self.selectedTiles:isEmpty() then
		return
	end
	self.selectedTiles:empty()
	self:onSelectionChanged()
end

---Clears all selected tiles and replaces them with empty ones.
function Schematic:clearSelectedTiles()
	self:changeSelection(function()
		for i = self.selectedTiles:size(), 1, -1 do
			local tile = assert(self.selectedTiles:get(i))
			self:setTile(tile.x, tile.y)
		end
	end)
end

---Moves a single tile selection by provided amount of tiles.
---@param dx integer Amount of tiles to move horizontally.
---@param dy integer Amount of tiles to move vertically.
function Schematic:moveSingleSelection(dx, dy)
	if not self:isSingleSelecting() then
		return
	end
	local tile = assert(self.selectedTiles:get(1))
	local x, y = tile.x + dx, tile.y + dy
	if self:getTile(x, y) then
		self:changeSelection(function()
			self:unselectTile(tile.x, tile.y)
			self:selectTile(x, y)
		end)
	end
end

local TILE_SORT_FUNCTIONS = {
	xInc = function(a, b) return a.x < b.x end,
	xDec = function(a, b) return a.x > b.x end,
	yInc = function(a, b) return a.y < b.y end,
	yDec = function(a, b) return a.y > b.y end
}

---Moves all selected tiles by specified offset.
---If tiles are moving onto another tile, that tile is destroyed.
---If any of the moving tiles move outside of the schematic, they are destroyed.
---All empty spaces are replaced with empty tiles.
---@param tiles TileList The list of tiles to be moved.
---@param dx integer Amount of tiles to move horizontally.
---@param dy integer Amount of tiles to move vertically.
function Schematic:moveTiles(tiles, dx, dy)
	-- The tiles are moving, so the pending route start could point to a different tile.
	self.activeX, self.activeY = nil, nil
	-- Copy and sort the list.
	tiles = tiles:copy()
	tiles:sort(TILE_SORT_FUNCTIONS[dx > 0 and "xDec" or (dx < 0 and "xInc" or (dy > 0 and "yDec" or "yInc"))])
	-- Move each tile and replace the starting tile with an empty tile.
	self:changeSelection(function()
		for i, tile in ipairs(tiles:getItems()) do
			local x, y = tile.x, tile.y
			if self:isTileInBounds(x + dx, y + dy) then
				self:setTile(x + dx, y + dy, tile, true)
			else
				self:setTile(x, y)
			end
		end
	end, true)
end

---Returns whether just a single tile is selected in the current rectangle selection.
---@return boolean
function Schematic:rectSelectIsSingleTile()
	return self.dragX and self.dragY and self.hoverX == self.dragX and self.hoverY == self.dragY or false
end

---Executes a function for each selected tile.
---@param f fun(tile: Tile) The function to be executed.
function Schematic:forEachSelectedTile(f)
	self.selectedTiles:forEachItem(f)
end

---Briefly highlights the given tile.
---@param x integer X coordinate of the tile that should be highlighted.
---@param y integer Y coordinate of the tile that should be highlighted.
---@param type integer The highlight type, see `Protocol.HighlightType`: a problem with a route is shown for longer.
function Schematic:highlightTile(x, y, type)
	local duration = type == Protocol.HighlightType.PROBLEM and self.PROBLEM_HIGHLIGHT_TIME or 1
	table.insert(self.tileHighlights, {x = x, y = y, t = 0, type = type, duration = duration})
end

---Adds a new column at the specified position and fills it with empty tiles.
---@param x integer? The column index at which the new column will be placed. If not specified, a new column will be created on the right side.
function Schematic:addColumn(x)
	self.w = self.w + 1
	x = x or self.w
	table.insert(self.tiles, x, {})
	for y = 1, self.h do
		self.tiles[x][y] = Tile(self, x, y)
	end
	self:afterSizeChange()
end

---Adds a new row at the specified position and fills it with empty tiles.
---@param y integer? The row index at which the new row will be placed. If not specified, a new row will be created at the bottom.
function Schematic:addRow(y)
	self.h = self.h + 1
	y = y or self.h
	for x = 1, self.w do
		table.insert(self.tiles[x], y, Tile(self, x, y))
	end
	self:afterSizeChange()
end

---Removes a column at the specified index. All tiles belonging to that column will be IRRETRIEVABLY deleted.
---@param x integer? The column index which will be removed. If not specified, the rightmost column will be deleted.
function Schematic:deleteColumn(x)
	-- Avoid having 0 size.
	if self.w == 1 then
		return
	end
	x = x or self.w
	self:changeSelection(function()
		for y, tile in ipairs(self.tiles[x]) do
			self:destroyTile(x, y)
		end
	end)
	table.remove(self.tiles, x)
	self.w = self.w - 1
	self:afterSizeChange()
end

---Removes a row at the specified index. All tiles belonging to that row will be IRRETRIEVABLY deleted.
---@param y integer? The row index which will be removed. If not specified, the bottommost row will be deleted.
function Schematic:deleteRow(y)
	-- Avoid having 0 size.
	if self.h == 1 then
		return
	end
	y = y or self.h
	self:changeSelection(function()
		for x = 1, self.w do
			self:destroyTile(x, y)
			table.remove(self.tiles[x], y)
		end
	end)
	self.h = self.h - 1
	self:afterSizeChange()
end

---Does stuff after changing the schematic size to make sure internally cached values are right.
---@private
function Schematic:afterSizeChange()
	-- The tiles have moved, so the pending route start would point to a different tile.
	self.activeX, self.activeY = nil, nil
	self:recalculateTilePositions()
	self:generateCanvas()
end

---Zooms the schematic in or out. The schematics opened for the first time afterwards are shown at the same zoom (see `:open()`).
---@param steps number Positive values increase the zoom, negative ones decrease it.
---@param x number? The point of the window which still shows the same place, the center of the view by default.
---@param y number?
function Schematic:zoom(steps, x, y)
	self.view:zoom(steps, x, y)
	_Settings.scale = self.view.scale
end

---Prepares this schematic for being shown: for the first time at the zoom used last, or at a smaller one if it would not fit.
function Schematic:open()
	self.view:open(_Settings.scale)
end

---Ends what is being done with the keys and the mouse held, when this schematic stops being shown or the window loses the focus:
---their release goes elsewhere then.
function Schematic:releaseInput()
	self.tileTooltipsEnabled = false
	self.view:endDrag()
end

---Moves the view of this schematic to the given tile, unless it can be seen already.
---@param x integer The X coordinate of the tile.
---@param y integer The Y coordinate of the tile.
function Schematic:showTile(x, y)
	local canvasX, canvasY = self:coordsToCanvasPos(x, y)
	self.view:show(canvasX, canvasY, self.TILE_SIZE, self.TILE_SIZE)
end

---Returns the first found tile with the specified warp ID on this schematic.
---If none of the tiles have this ID, returns `nil`.
---TODO: When schematics are brought over here from the server, use the index from there.
---@param warpID string? The warp ID to be looked for. If `nil`, returns `nil`.
---@return Tile?
function Schematic:getTileWithWarpID(warpID)
	if not warpID then
		return
	end
	return self:findTile(function(tile) return tile.warpID == warpID end)
end

---Returns another schematic of this project, or `nil` if there is none with that shortcut.
---The shared `Tile` code resolves warps through this function.
---@param shortcut string The schematic shortcut.
---@return Schematic?
function Schematic:findSchematic(shortcut)
	return _Project:getSchematic(shortcut)
end

---Returns the exit point tile with the given ID on this schematic, or `nil` if there is none.
---The shared `Tile` code resolves warps through this function.
---@param exitID string The exit point ID.
---@return Tile?
function Schematic:getExitTile(exitID)
	return self:getTileWithWarpID(exitID)
end

---Returns the tooltip text for the specified tile, if any.
---@param tile Tile The tile to generate tooltip for.
---@return string?
function Schematic:getTileTooltip(tile)
	local lines = {}
	if tile.stationName then
		local str = "Stacja: " .. tile.stationName
		if tile.stationTrack then
			str = str .. " t" .. tile.stationTrack
		end
		if tile.stationPlatform then
			str = str .. " p" .. tile.stationPlatform
		end
		table.insert(lines, str)
	end
	-- The length of a station track: its usable length given in the editor, or the length of its isolated circuit, which may be longer.
	if tile.stationTrack then
		local track = tile:getTrack()
		if tile.trackLength then
			table.insert(lines, string.format("Długość: %d m", tile.trackLength))
		elseif track and track.simLength then
			table.insert(lines, string.format("Długość: %d m (obwód)", track.simLength))
		end
	end
	if tile:isSwitch() and tile.switchID then
		table.insert(lines, "Rozjazd: " .. tile.switchID)
	end
	if tile:isSemaphore() and tile.semaphoreID then
		table.insert(lines, "Semafor: " .. tile.semaphoreID)
		local semaphore = tile:getSemaphore()
		if semaphore and semaphore.w24 then
			table.insert(lines, "    W24")
		end
		if semaphore and semaphore.w26 ~= nil then
			table.insert(lines, "    W26: " .. (semaphore.w26 and "podmiejskie" or "dalekobieżne"))
		end
	end
	if tile:isBlockadeGenerator() and tile.blockadeID then
		table.insert(lines, "Blokada: " .. tile.blockadeID)
		local blockade = tile:getBlockade()
		if blockade then
			if blockade.direction == BlockadeDirection.FORWARD then
				table.insert(lines, "    Kierunek: P")
			elseif blockade.direction == BlockadeDirection.BACKWARD then
				table.insert(lines, "    Kierunek: N")
			else
				table.insert(lines, "    Kierunek: X")
			end
			if blockade.closed then
				table.insert(lines, "    Tor zamknięty")
			end
			if #blockade.admitted > 0 then
				table.insert(lines, "    Dopuszczone poc.: " .. table.concat(blockade.admitted, ", "))
			end
			if #blockade.queue > 0 then
				table.insert(lines, "    Czekają na wjazd:")
				for i, entry in ipairs(blockade.queue) do
					table.insert(lines, "      - " .. LineQueueView.getEntryText(entry))
				end
			end
		end
	end
	if tile.warp then
		local schematic = _Project:getSchematic(tile.warp)
		table.insert(lines, string.format("-> %s (%s) [%s] -> [%s]", schematic and schematic.name or "<Nieznany schemat>", tile.warp, tile.warpID or "???", tile.warpTargetID or "???"))
	end
	if tile:isTrack() and tile.trackID then
		table.insert(lines, "Tor: " .. tile.trackID)
		if tile:isTrackOccupied() then
			table.insert(lines, "    Zajęty")
		end
		if tile:isTrackReserved() then
			local track = tile:getTrack()
			if track and track.semaphore then
				table.insert(lines, "    Zarezerwowany (" .. track.semaphore.id .. ")")
			else
				table.insert(lines, "    Zarezerwowany")
			end
		end
		local hold = tile:getTrackHold()
		if hold then
			table.insert(lines, "    " .. TrackHoldView.getText(hold))
		end
		local track = tile:getTrack()
		if track and not _Utils.tableIsEmpty(track.vehicles) then
			table.insert(lines, "Pojazdy:")
			for i, id in ipairs(_Utils.tableGetSortedKeys(track.vehicles)) do
				local vehicle = _Obj:getVehicle(id)
				table.insert(lines, string.format("  - %s (%s)", vehicle and vehicle:getDisplayName() or id, track.vehicles[id]))
			end
			for i, line in ipairs(self:getConsistLines(_Utils.tableGetSortedKeys(track.vehicles))) do
				table.insert(lines, line)
			end
			for i, timetableID in ipairs(self:getTrainsOnTrack(track)) do
				for j, line in ipairs(TrainStatusView.getTooltipLines(timetableID)) do
					table.insert(lines, line)
				end
			end
		end
	end
	if _Debug then
		local warpExitDirection = tile:getWarpExitDirection()
		if warpExitDirection then
			table.insert(lines, string.format("Warp Exit: %s", warpExitDirection))
		end
	end
	return #lines > 0 and _Utils.strJoin(lines, "\n") or nil
end

---Returns the stops of the trains at the station named like this schematic, in the order of their times, see `Objects:getStationStops()`.
---@return StationStop[]
function Schematic:getStationStops()
	-- TODO: Rework this so that stations and schematics are separate; stations can have different names to schematics
	-- and there can be multiple stations on a single schematic.
	return _Obj:getStationStops(self.name)
end

---Marks this Schematic as unsynced.
function Schematic:markUnsaved()
	self.synced = false
	_Project:markUnsaved()
end

---Synchronizes this Schematic and the entire project with the server to make sure pathfinding works correctly.
---@param force boolean? Whether the schematic should be resynced even if it is already marked as synced.
function Schematic:sync(force)
	if self.synced and not force then
		return
	end
	_Project:sync()
	-- Synchronized only once the server has been told to load it again: a command which has not been sent is sent the next time.
	local sent = _Com:sendCommand("r " .. self.shortcut)
	if sent then
		self.synced = true
	end
end

---Summons a test pathfinder from the active tile to the hovered tile.
function Schematic:pathfindTest()
	local hoveredTile = self:getHoveredTile()
	local activeTile = self:getActiveTile()
	if not hoveredTile or not activeTile then
		return
	end
	local pathfinder = Pathfinder(activeTile, hoveredTile)
	pathfinder:setMode(self.activeMode)
	local route = pathfinder:findRoute()
	if not route then
		self.pathTest = nil
		return
	end
	route:examine()
	self.pathTest = pathfinder:getPath(hoveredTile)
end

---Summons a test pathfinder from the active tile to the hovered tile.
---One exploration is done per frame, instead of calculating everything instantly.
function Schematic:slowPathfindTest()
	local hoveredTile = self:getHoveredTile()
	local activeTile = self:getActiveTile()
	if not hoveredTile or not activeTile then
		return
	end
	self.pathfinderTest = Pathfinder(activeTile, hoveredTile)
	self.pathfinderTest:setMode(self.activeMode)
end

---Handles the left click action.
---@private
function Schematic:handleLeftClick()
	-- Left click: action dependant on the current mode
	if self.hoverX and self.hoverY then
		if _Picker.mode == PickerMode.TILE then
			-- Change the tile, keeping its properties.
			local tile = self:getTile(self.hoverX, self.hoverY)
			if tile then
				_Picker:augmentTile(tile)
				self:markUnsaved()
			end
		elseif _Picker.mode == PickerMode.ADD_COLUMN then
			if self.hoverLineX then
				self:addColumn(self.hoverLineX)
				self:markUnsaved()
			end
		elseif _Picker.mode == PickerMode.ADD_ROW then
			if self.hoverLineY then
				self:addRow(self.hoverLineY)
				self:markUnsaved()
			end
		elseif _Picker.mode == PickerMode.DEL_COLUMN then
			-- A schematic cannot have zero columns.
			if self.w > 1 then
				self:deleteColumn(self.hoverX)
				self:markUnsaved()
			end
		elseif _Picker.mode == PickerMode.DEL_ROW then
			-- A schematic cannot have zero rows.
			if self.h > 1 then
				self:deleteRow(self.hoverY)
				self:markUnsaved()
			end
		elseif _Picker.mode == PickerMode.PROPERTIES then
			if not _Utils.isShiftPressed() and not _Utils.isCtrlPressed() then
				self:unselectAllTiles()
			end
			if not self:isTileSelected(self.hoverX, self.hoverY) then
				self:selectTile(self.hoverX, self.hoverY)
			else
				self:unselectTile(self.hoverX, self.hoverY)
			end
			self.dragX, self.dragY = self.hoverX, self.hoverY
		elseif _Picker.mode == PickerMode.ELECTRIFY or _Picker.mode == PickerMode.DEELECTRIFY then
			self.dragX, self.dragY = self.hoverX, self.hoverY
		elseif _Picker.mode == PickerMode.RAILS then
			self.railTool:handleLeftClick()
		end
	else
		if _Picker.mode == PickerMode.PROPERTIES then
			self:unselectAllTiles()
		end
	end
end

---Handles the left click release action.
---@private
function Schematic:handleLeftUnclick()
	if _Picker.mode == PickerMode.PROPERTIES then
		if self.dragX and self.dragY then
			if self.hoverX and self.hoverY and not self:rectSelectIsSingleTile() then
				local x1, y1 = assert(math.min(self.dragX, self.hoverX)), assert(math.min(self.dragY, self.hoverY))
				local x2, y2 = assert(math.max(self.dragX, self.hoverX)), assert(math.max(self.dragY, self.hoverY))
				if _Utils.isCtrlPressed() then
					self:unselectRectTiles(x1, y1, x2 - x1 + 1, y2 - y1 + 1)
				else
					self:selectRectTiles(x1, y1, x2 - x1 + 1, y2 - y1 + 1)
				end
			end
			self.dragX, self.dragY = nil, nil
		end
	elseif _Picker.mode == PickerMode.ELECTRIFY or _Picker.mode == PickerMode.DEELECTRIFY then
		if self.dragX and self.dragY then
			if self.hoverX and self.hoverY then
				for x = math.min(self.dragX, self.hoverX), math.max(self.dragX, self.hoverX) do
					for y = math.min(self.dragY, self.hoverY), math.max(self.dragY, self.hoverY) do
						local tile = self:getTile(x, y)
						tile.electrified = _Picker.mode == PickerMode.ELECTRIFY
					end
				end
				self:markUnsaved()
			end
			self.dragX, self.dragY = nil, nil
		end
	elseif _Picker.mode == PickerMode.RAILS then
		self.railTool:handleLeftUnclick()
	end
end

---Handles the right click action.
---@private
function Schematic:handleRightClick()
	-- Right click: remove a tile, flip selection or switch a switch
	if not (self.hoverX and self.hoverY) then
		if _Picker.mode == PickerMode.PROPERTIES then
			self.activeX, self.activeY = nil, nil
		end
		return
	end
	if _Picker.mode == PickerMode.TILE then
		local tile = self:assertGetHoveredTile()
		if tile.id == "" then
			_Picker:flipSelection()
		else
			self:setTile(self.hoverX, self.hoverY)
			self:markUnsaved()
		end
	elseif _Picker.mode == PickerMode.PROPERTIES then
		self:clickTile(self:assertGetHoveredTile())
	elseif _Picker.mode == PickerMode.RAILS then
		self.railTool:handleRightClick()
	end
end

---Handles a right click on the given tile in the properties mode, which acts on what the tile is:
---a switch, a semaphore, a blockade generator, the end of a route from the semaphore chosen before, an exit or a custom command.
---@private
---@param tile Tile The hovered tile.
function Schematic:clickTile(tile)
	if tile:isSwitch() then
		self:toggleSwitch(tile)
	elseif tile:isSemaphore() then
		self:clickSemaphore(tile)
	elseif tile:isBlockadeGenerator() then
		self:toggleBlockade(tile)
	elseif self.activeX and self.activeY then
		self:requestRoute(tile)
	elseif tile.warp then
		self:followWarp(tile)
	elseif tile.command then
		tile:sendCustomCommand()
	end
end

---Releases the given switch if it is forced, or switches it the other way. With Shift, the second half of a double switch is switched.
---@private
---@param tile Tile The tile of the switch.
function Schematic:toggleSwitch(tile)
	if tile:isSwitchForced() then
		tile:sendSwitchUnforce()
		return
	end
	local suffix = nil
	if tile:isDoubleSwitch() then
		suffix = _Utils.isShiftPressed() and "cd" or "ab"
	end
	local switch = tile:getSwitch(suffix)
	if switch then
		-- Sync first, so that the server knows about a switch ID which has just been edited.
		self:sync()
		tile:sendSwitchState(not switch.state, suffix)
	end
end

---Cancels the route from the given semaphore if it is reserved, or stops it if it displays a signal other than stop,
---or else chooses it as the start of a route, which the next click on a target ends (see `:requestRoute()`): with Shift, a shunting route,
---and with Ctrl, the way for the substitute signal (Sz) lit by hand, to the targets of a train route.
---@private
---@param tile Tile The tile of the semaphore.
function Schematic:clickSemaphore(tile)
	local allowTrain = tile.semaphoreAllowTrain or tile.semaphoreAllowSz
	local allowShunt = tile.semaphoreAllowShunt
	if not (allowTrain or allowShunt) then
		return
	end
	-- A route, or a way past a substitute signal (see `Tile:isTrackOnRoute()`), is canceled with its tracks.
	if tile:isTrackOnRoute() then
		tile:sendSemaphoreUnreserve()
	elseif tile:isSemaphoreStop() == false then
		tile:sendSemaphoreStop()
	else
		self.activeX, self.activeY = self.hoverX, self.hoverY
		-- If only one mode is available, select it. Otherwise, Shift will force shunting mode.
		self.activeMode = PathMode.TRAIN
		self.activeSubstitute = tile.semaphoreAllowSz and _Utils.isCtrlPressed() or false
		if not allowTrain or (allowShunt and _Utils.isShiftPressed() and not self.activeSubstitute) then
			self.activeMode = PathMode.SHUNT
		end
		self.activeW24 = not tile.semaphoreNoW24
	end
end

---Turns the blockade of the given generator the other way, or with Shift, switches it off or on, or with Ctrl, closes or opens its track.
---@private
---@param tile Tile The tile of the blockade generator.
function Schematic:toggleBlockade(tile)
	local blockade = tile:getBlockade()
	if not blockade then
		return
	end
	if _Utils.isCtrlPressed() then
		tile:sendBlockadeClosed(not blockade.closed)
	elseif _Utils.isShiftPressed() then
		tile:sendBlockadeDirection(blockade.direction == BlockadeDirection.OFF and BlockadeDirection.BACKWARD or BlockadeDirection.OFF)
	else
		tile:sendBlockadeDirection(blockade.direction == BlockadeDirection.FORWARD and BlockadeDirection.BACKWARD or BlockadeDirection.FORWARD)
	end
end

---Returns whether a route can be asked for from the semaphore chosen before to the given tile: it is a target for the chosen mode,
---and it does not need the W24 sign if that semaphore has none (see `Tile.semaphoreNoW24`), as the server does not lead a route there.
---@private
---@param tile Tile The tile.
---@return boolean
function Schematic:isRouteTarget(tile)
	return tile:isTargetForMode(self.activeMode) and tile:isTargetForW24(self.activeW24)
end

---Asks the server for a route from the semaphore chosen before to the given tile, if it can be a target of that route (see `:isRouteTarget()`).
---The chosen semaphore is forgotten in any case.
---@private
---@param tile Tile The target tile.
function Schematic:requestRoute(tile)
	if self:isRouteTarget(tile) then
		local track1 = self:assertGetActiveTile():getSemaphorePrevTrackID()
		local track2 = tile.trackID
		self:sync()
		local sent
		if self.activeSubstitute then
			-- The substitute signal lit by hand, by the coordinates of the semaphore and the target.
			sent = _Com:sendCommand("sz " .. self.shortcut .. " " .. self.activeX .. " " .. self.activeY .. " " .. tile.x .. " " .. tile.y)
		elseif track1 and track2 then
			-- Pathfind by two tracks. Fancy!
			sent = _Com:sendCommand("p " .. self.shortcut .. " " .. track1 .. " " .. track2 .. " " .. Protocol.Command.encodePathMode(self.activeMode))
		else
			-- Pathfind the old way, by coordinates.
			sent = _Com:sendCommand("pm " .. self.shortcut .. " " .. self.activeX .. " " .. self.activeY .. " " .. tile.x .. " " .. tile.y .. " " .. Protocol.Command.encodePathMode(self.activeMode))
		end
		if sent then
			_Notifications:post(self.activeSubstitute and "Wysłano żądanie sygnału zastępczego." or "Wysłano żądanie przebiegu.", NotificationColor.GRAY)
		end
	end
	self.activeX, self.activeY = nil, nil
	self.activeSubstitute = false
end

---Shows the schematic the given exit leads to, with the exit at the other end selected.
---@private
---@param tile Tile The tile of the exit.
function Schematic:followWarp(tile)
	local schematic = _Project:getSchematic(tile.warp)
	if not schematic then
		return
	end
	_Project:setCurrentSchematic(tile.warp)
	schematic:unselectAllTiles()
	local targetTile = schematic:getTileWithWarpID(tile.warpTargetID)
	if targetTile then
		schematic:selectTile(targetTile.x, targetTile.y)
		schematic:showTile(targetTile.x, targetTile.y)
	else
		_Notifications:post(string.format("Nie znaleziono punktu końcowego: %s:%s", tile.warp, tile.warpTargetID), NotificationColor.RED)
	end
end

---Handles the right click release action.
---@private
function Schematic:handleRightUnclick()
	if _Picker.mode == PickerMode.RAILS then
		self.railTool:handleRightUnclick()
	end
end

---Handles the middle click action.
---@private
function Schematic:handleMiddleClick()
	-- Middle click: tile pick
	local tile = self:getHoveredTile()
	if tile then
		_Picker:pickTile(tile)
	end
end

---Executed when a key is pressed.
---@param key string The key code.
function Schematic:keypressed(key)
	if _UI:getFocus() then
		return
	end
	if _Utils.isShiftPressed() then
		local dx, dy = 0, 0
		if key == "left" then
			dx = -1
		elseif key == "right" then
			dx = 1
		elseif key == "up" then
			dy = -1
		elseif key == "down" then
			dy = 1
		end
		if (dx ~= 0 or dy ~= 0) and not self.selectedTiles:isEmpty() then
			self:moveTiles(self.selectedTiles, dx, dy)
			self:markUnsaved()
		elseif key == "p" and _Debug then
			-- Debugging only: shows the pathfinder working step by step.
			self:slowPathfindTest()
		end
	else
		if key == "left" then
			self:moveSingleSelection(-1, 0)
		elseif key == "right" then
			self:moveSingleSelection(1, 0)
		elseif key == "up" then
			self:moveSingleSelection(0, -1)
		elseif key == "down" then
			self:moveSingleSelection(0, 1)
		elseif key == "kp+" then
			self:zoom(1)
		elseif key == "kp-" then
			self:zoom(-1)
		elseif key == "home" then
			self.view:fit()
		elseif key == "delete" then
			if not self.selectedTiles:isEmpty() then
				self:clearSelectedTiles()
				self:markUnsaved()
			end
		elseif key == "p" and _Debug then
			-- Debugging only.
			self:pathfindTest()
		end
	end
	if key == "tab" then
		self.tileTooltipsEnabled = true
	end
end

---Executed when a key is released.
---@param key string The key code.
function Schematic:keyreleased(key)
	if key == "tab" then
		self.tileTooltipsEnabled = false
	end
end

---Executed when a mouse button is pressed.
---@param x integer The X coordinate of mouse position.
---@param y integer The Y coordinate of mouse position.
---@param button integer The mouse button. The middle one moves the view when the mouse is dragged, and picks the tile when it is only clicked.
function Schematic:mousepressed(x, y, button)
	if _UI:isMouseInUI() or _Picker:isMouseInUI() then
		return
	end
	if button == 1 then
		self:handleLeftClick()
	elseif button == 2 then
		self:handleRightClick()
	elseif button == 3 and SchematicView.isInArea(x, y) then
		self.view:startDrag(x, y)
	end
end

---Executed when a mouse button is released.
---@param x integer The X coordinate of mouse position.
---@param y integer The Y coordinate of mouse position.
---@param button integer The mouse button.
function Schematic:mousereleased(x, y, button)
	if button == 1 then
		self:handleLeftUnclick()
	elseif button == 2 then
		self:handleRightUnclick()
	elseif button == 3 and self.view:endDrag() then
		self:handleMiddleClick()
	end
end

---Executed when the mouse wheel is scrolled.
---@param x integer The X movement.
---@param y integer The Y movement.
function Schematic:wheelmoved(x, y)
	if _Utils.isCtrlPressed() and not _UI:isMouseInUI() and SchematicView.isInArea(_MouseX, _MouseY) then
		self:zoom(y, _MouseX, _MouseY)
	end
end

--##########################################--
---------------- D R A W I N G ---------------
--##########################################--

---Draws the Schematic's components.
function Schematic:draw()
	self:resetTileFrameColors()
	-- The trains marked first, so that the frames of the editor go over them.
	self:drawFrameTrains()
	self:drawFrameHover()
	self:drawFrameSelection()
	self:drawFrameActive()
	self:drawFrameClickable()
	self.railTool:setTileFrameColors()
	love.graphics.setCanvas(self.canvas)
	self:drawBackground()
	self:drawTileBackgrounds()
	self:drawTiles()
	self:drawTileFrameBackgrounds()
	self:drawTileFrames()
	self:drawRectSelection()
	self:drawSizeToolHover()
	self.railTool:drawHover()
	self:drawTileGhost()
	self:drawTileHighlights()
	self:drawTilePathTest()
	love.graphics.setCanvas()
	love.graphics.setColor(1, 1, 1)
	local area = SchematicView.area
	local x, y = self.view:getPos()
	love.graphics.setScissor(area.x, area.y, area.w, area.h)
	love.graphics.draw(self.canvas, x, y, 0, self.view.scale)
	love.graphics.setScissor()
	self:updateTileTooltips()
	self:drawTileTabTooltips()
	self:drawTimetable()
end

---Draws the Schematic's background.
function Schematic:drawBackground()
	love.graphics.setColor(0, 1, 1)
	if not self.synced then
		love.graphics.setColor(1, 1, 0)
	end
	love.graphics.rectangle("fill", 0, 0, self.canvas:getWidth(), self.canvas:getHeight())
end

---Draws the Schematic's tile backgrounds.
---@private
function Schematic:drawTileBackgrounds()
	self:forEachTile(function(tile) self:drawTileBackground(tile) end)
end

---Draws the Schematic's tile frames.
---@private
function Schematic:drawTileFrames()
	self:forEachTile(function(tile) self:drawTileFrame(tile) end)
end

---Draws the Schematic's tile frame backgrounds.
---@private
function Schematic:drawTileFrameBackgrounds()
	self:forEachTile(function(tile) self:drawTileFrameBackground(tile) end)
end

---Draws the Schematic's tracks.
---@private
function Schematic:drawTiles()
	self:forEachTile(function(tile) self:drawTile(tile) end)
end

---Draws the picker's tile ghost.
---@private
function Schematic:drawTileGhost()
	if _Picker.mode ~= PickerMode.TILE or not self.hoverX or not self.hoverY then
		return
	end
	local x, y = self:coordsToCanvasPos(self.hoverX, self.hoverY)
	local category = _Picker:getSelectedCategory()
	local image = category.display and category.display.image or "s1"
	_Draw.drawTile(x, y, _Picker:getSelectedTileID(), _Picker.electrified, false, false, false, 0, image, BlockadeDirection.FORWARD, 1, 0.5)
end

---Draws hover helpers when adding/removing rows.
---@private
function Schematic:drawSizeToolHover()
	if not self.hoverX or not self.hoverY or not self.hoverLineX or not self.hoverLineY then
		return
	end
	if _Picker.mode == PickerMode.ADD_COLUMN then
		local x1, y1 = self:coordsToCanvasPos(self.hoverLineX, 1)
		local x2, y2 = self:coordsToCanvasPos(self.hoverLineX, self.h + 1)
		love.graphics.setColor(0, 1, 0)
		love.graphics.setLineWidth(2)
		love.graphics.line(x1, y1, x2, y2)
	elseif _Picker.mode == PickerMode.ADD_ROW then
		local x1, y1 = self:coordsToCanvasPos(1, self.hoverLineY)
		local x2, y2 = self:coordsToCanvasPos(self.w + 1, self.hoverLineY)
		love.graphics.setColor(0, 1, 0)
		love.graphics.setLineWidth(2)
		love.graphics.line(x1, y1, x2, y2)
	elseif _Picker.mode == PickerMode.DEL_COLUMN then
		local x, y = self:coordsToCanvasPos(self.hoverX, 1)
		local w, h = self.TILE_SIZE, self.TILE_SIZE * self.h
		love.graphics.setColor(1, 0, 0, 0.5)
		love.graphics.rectangle("fill", x, y, w, h)
		love.graphics.setColor(1, 0, 0)
		love.graphics.setLineWidth(2)
		love.graphics.rectangle("line", x, y, w, h)
	elseif _Picker.mode == PickerMode.DEL_ROW then
		local x, y = self:coordsToCanvasPos(1, self.hoverY)
		local w, h = self.TILE_SIZE * self.w, self.TILE_SIZE
		love.graphics.setColor(1, 0, 0, 0.5)
		love.graphics.rectangle("fill", x, y, w, h)
		love.graphics.setColor(1, 0, 0)
		love.graphics.setLineWidth(2)
		love.graphics.rectangle("line", x, y, w, h)
	end
end

---Draws the rectangular selection frame.
---@private
function Schematic:drawRectSelection()
	if not self.dragX or not self.dragY or not self.hoverX or not self.hoverY then
		return
	end
	local x1, y1 = assert(math.min(self.dragX, self.hoverX)), assert(math.min(self.dragY, self.hoverY))
	local x2, y2 = assert(math.max(self.dragX, self.hoverX)) + 1, assert(math.max(self.dragY, self.hoverY)) + 1
	x1, y1 = self:coordsToCanvasPos(x1, y1)
	x2, y2 = self:coordsToCanvasPos(x2, y2)
	love.graphics.setColor(0, 1, 0)
	love.graphics.setLineWidth(2)
	love.graphics.rectangle("line", x1, y1, x2 - x1, y2 - y1)
end

---Draws the currently active tile highlights.
---@private
function Schematic:drawTileHighlights()
	for i, highlight in ipairs(self.tileHighlights) do
		local x, y = self:coordsToCanvasPos(highlight.x, highlight.y)
		if highlight.type == Protocol.HighlightType.PROBLEM then
			-- A problem with a route pulses in red, twice a second.
			love.graphics.setColor(1, 0, 0, 0.3 + 0.3 * math.cos(highlight.t * math.pi * 4))
		else
			love.graphics.setColor(1, 1, 1, _Utils.mapc(1, 0, 0, 0.4, highlight.t))
		end
		love.graphics.rectangle("fill", x, y, self.TILE_SIZE, self.TILE_SIZE)
	end
end

---Draws the test path, if it exists.
---@private
function Schematic:drawTilePathTest()
	if not self.pathTest then
		return
	end
	love.graphics.setColor(1, 0, 0)
	love.graphics.setLineWidth(2)
	for i, node in ipairs(self.pathTest) do
		if node.tile.schematic == self then
			local x, y = self:coordsToCanvasPos(node.tile.x + 0.5, node.tile.y + 0.5)
			if node.dir1 then
				local x1, y1 = self:coordsToCanvasPos(node.tile.x + 0.5 + _Dir.DIRS[node.dir1].x * 0.5, node.tile.y + 0.5 + _Dir.DIRS[node.dir1].y * 0.5)
				love.graphics.line(x1, y1, x, y)
			end
			if node.dir2 then
				local x2, y2 = self:coordsToCanvasPos(node.tile.x + 0.5 + _Dir.DIRS[node.dir2].x * 0.5, node.tile.y + 0.5 + _Dir.DIRS[node.dir2].y * 0.5)
				love.graphics.line(x, y, x2, y2)
			end
		end
	end
end

---Updates the list of tooltips to be displayed. Also shows and hides them depending on `self.tileTooltipsEnabled`.
function Schematic:updateTileTooltips()
	_Utils.emptyTable(self.tileTooltips)
	if not self.tileTooltipsEnabled then
		return
	end
	self:forEachTile(function(tile, x, y)
		local posX, posY = self:coordsToPos(x + 0.5, y + 0.5)
		-- A tooltip is always drawn within the window, so the ones of the semaphores out of sight would pile up at its edges.
		if tile:isSemaphore() and tile.semaphoreID and SchematicView.isInArea(posX, posY) then
			local tooltip = Tooltip()
			local id = _Utils.strSplit(tile.semaphoreID, "_")
			tooltip:setPos(posX, posY)
			tooltip:setAnchor(0.5, 0.5)
			tooltip:setMargin(2, 1)
			tooltip:setText(id[#id])
			self.tileTooltips[tile] = tooltip
		end
	end)
end

---Draws tile tooltip when the Tab key is held down.
---@private
function Schematic:drawTileTabTooltips()
	for tile, tooltip in pairs(self.tileTooltips) do
		tooltip:draw()
	end
end

---Draws timetable text for the station named like this schematic.
---@private
function Schematic:drawTimetable()
	love.graphics.setFont(_Font)
	love.graphics.setColor(1, 1, 1)
	love.graphics.print("Rozkład jazdy dla stacji " .. self.name, 200, 520)
	love.graphics.print("Pociąg", 200, 540)
	love.graphics.print("Ze stacji", 300, 540)
	love.graphics.print("Do stacji", 500, 540)
	love.graphics.print("Przyj.", 700, 540)
	love.graphics.print("Odj.", 800, 540)
	love.graphics.print("Tor", 900, 540)
	love.graphics.print("Peron", 930, 540)
	local platforms = self:getStationPlatforms(self.name)
	-- One row for each stop: a train which goes through the station more than once has a row for each time.
	for i, stop in ipairs(self:getStationStops()) do
		local timetable = stop.timetable
		local entry = timetable.stations[stop.index]
		local y = 560 + (i - 1) * 15
		-- The row color shows the state of the train's stop at this station.
		local rowColor = TIMETABLE_STOP_STATE_COLORS[timetable:getStopState(stop.index)]
		love.graphics.setColor(rowColor)
		love.graphics.print(timetable.id, 200, y)
		love.graphics.print(timetable:getFirstStationName(), 300, y)
		love.graphics.print(timetable:getFinalStationName(), 500, y)
		local arrivalText, arrivalColor = self:getTimetableTimeDisplay(entry.arrival, entry.arrivalAct, rowColor)
		love.graphics.setColor(arrivalColor)
		love.graphics.print(arrivalText, 700, y)
		local departureText, departureColor = self:getTimetableTimeDisplay(entry.departure, entry.departureAct, rowColor)
		love.graphics.setColor(departureColor)
		love.graphics.print(departureText, 800, y)
		love.graphics.setColor(rowColor)
		love.graphics.print(entry.track or "", 900, y)
		love.graphics.print(entry.track and platforms[entry.track] or "", 930, y)
	end
end

---Returns the lines of the tooltip of a track with the consists of the trains the given vehicles are a part of (see `Objects.trainConsists`):
---for each train its number, the count of its vehicles and its length, and its vehicles in their order from the front of the train, the ones
---on the track marked with `*` and the ones turned the other way with `(odwr.)`, with their driver's cabs towards the front (`<`) and
---the rear (`>`) of the train and the cab the driver sits in, if the server has told them (see `Schematic:getCabsText()`).
---No lines if the server has not told any of these consists.
---@private
---@param vehicleIDs string[] The vehicles on the track.
---@return string[]
function Schematic:getConsistLines(vehicleIDs)
	local onTrack = {}
	local trains, listed = {}, {}
	for i, id in ipairs(vehicleIDs) do
		onTrack[id] = true
		for j, timetableID in ipairs(_Obj:getTrainsOfVehicle(id)) do
			if not listed[timetableID] then
				listed[timetableID] = true
				table.insert(trains, timetableID)
			end
		end
	end
	local lines = {}
	for i, timetableID in ipairs(trains) do
		local consist = _Obj.trainConsists[timetableID]
		local length = consist.length and string.format(", %.1f m", consist.length) or ""
		table.insert(lines, string.format("Skład %s (%d poj.%s):", timetableID, #consist.vehicles, length))
		for j, entry in ipairs(consist.vehicles) do
			local vehicle = _Obj:getVehicle(entry.id)
			local name = vehicle and vehicle:getDisplayName() or entry.id
			local cabs = vehicle and self:getCabsText(vehicle, entry.reversed) or ""
			table.insert(lines, string.format("  %s%d. %s%s%s", onTrack[entry.id] and "*" or " ", j, name, entry.reversed and " (odwr.)" or "", cabs))
		end
	end
	return lines
end

---Returns the timetable IDs of the trains with vehicles on the given track, in alphabetical order: the train of each vehicle with a driver,
---and the trains whose consists hold the other vehicles (see `Objects:getTrainsOfVehicle()`).
---@private
---@param track Track The track.
---@return string[]
function Schematic:getTrainsOnTrack(track)
	local found = {}
	for vehicleID, _ in pairs(track.vehicles) do
		local vehicle = _Obj:getVehicle(vehicleID)
		if vehicle and vehicle.timetableID then
			found[vehicle.timetableID] = true
		end
		for i, timetableID in ipairs(_Obj:getTrainsOfVehicle(vehicleID)) do
			found[timetableID] = true
		end
	end
	return _Utils.tableGetSortedKeys(found)
end

---Returns the text of the driver's cabs of the given vehicle of a consist, towards the front (`<`) and the rear (`>`) of the train,
---and of the cab its driver sits in, e.g. ` [kabiny: <, >; obsada: <]`. Empty if the vehicle has no cab or the server has not told them.
---@private
---@param vehicle Vehicle The vehicle.
---@param reversed boolean Whether the vehicle is turned the other way in the consist, so that its rear end faces the front of the train.
---@return string
function Schematic:getCabsText(vehicle, reversed)
	local cabs = vehicle.cabs
	if not cabs or not (cabs.front or cabs.rear) then
		return ""
	end
	-- The ends of the vehicle facing the front and the rear of the train.
	local towardsFront, towardsRear = cabs.front, cabs.rear
	local occupiedFront = cabs.occupied == 0
	if reversed then
		towardsFront, towardsRear = cabs.rear, cabs.front
		occupiedFront = cabs.occupied == 1
	end
	local names = {}
	if towardsFront then
		table.insert(names, "<")
	end
	if towardsRear then
		table.insert(names, ">")
	end
	local text = " [kabiny: " .. table.concat(names, ", ")
	if cabs.occupied then
		text = text .. "; obsada: " .. (occupiedFront and "<" or ">")
	end
	return text .. "]"
end

---Returns the platform of each track of the given station on this schematic, keyed by the track number: the platform written
---on a tile of that track (`Tile.stationPlatform`), as the server finds it. A track without a platform is left out.
---@param stationName string The name of the station.
---@return table<string, string>
function Schematic:getStationPlatforms(stationName)
	local platforms = {}
	self:forEachTile(function(tile)
		if tile.stationName == stationName and tile.stationTrack and tile.stationPlatform and not platforms[tile.stationTrack] then
			platforms[tile.stationTrack] = tile.stationPlatform
		end
	end)
	return platforms
end

---Returns the text and the color of a planned time in the station timetable.
---If the actual time is known, the time is green when it matches the plan, or the difference in minutes is added,
---for example `09:45 (+13)` for 13 minutes of delay or `09:45 (-2)` for being 2 minutes early.
---@private
---@param planned Time? The planned time. If absent, an empty text is returned.
---@param actual Time? The actual time, if the train has already arrived or departed.
---@param defaultColor [number, number, number] The color to be used if the actual time is not known.
---@return string, [number, number, number]
function Schematic:getTimetableTimeDisplay(planned, actual, defaultColor)
	if not planned then
		return "", defaultColor
	end
	local text = _Time.timeToStr(planned, true)
	if not actual then
		return text, defaultColor
	end
	-- Count only full minutes, so that half a minute late is still on time.
	local difference = (actual - planned):getInt()
	local minutes = difference >= 0 and math.floor(difference / 60) or -math.floor(-difference / 60)
	if minutes == 0 then
		return text, TIMETABLE_ON_TIME_COLOR
	end
	return string.format("%s (%s%d)", text, minutes > 0 and "+" or "", minutes), minutes > 0 and TIMETABLE_LATE_COLOR or TIMETABLE_EARLY_COLOR
end

--####################################################--
---------------- T I L E   D R A W I N G ---------------
--####################################################--

---Returns the position of the top left corner of the specified tile on the schematic canvas.
---@param tile Tile The tile to be drawn.
---@return number, number
function Schematic:getTilePos(tile)
	return self:coordsToCanvasPos(tile.x, tile.y)
end

---Returns the background color to be used for the specified Tile.
---@param tile Tile The tile to be drawn.
---@return TileColorEntry
function Schematic:getTileBackgroundColor(tile)
	if _Picker.highlightMode == TileHighlightMode.OFF then
		return (tile.x + tile.y) % 2 == 0 and TileBackgroundColor.REGULAR or TileBackgroundColor.REGULAR_ODD
	end
	local trackWarning = tile.trackID and (not tile:isTrack() and not tile:isBlockadeGenerator() and not tile:isExitPoint())
	local switchWarning = tile.switchID and not tile:isSwitch()
	local semaphoreWarning = tile.semaphoreID and (not tile:isSemaphore() and not tile:isExitPoint())
	if trackWarning or switchWarning or semaphoreWarning then
		return TileBackgroundColor.WARNING
	end
	if _Picker.highlightMode == TileHighlightMode.TRACK then
		if tile.trackID then
			-- No train is ever seen on a track without an isolated circuit in the scenery, e.g. drawn with a wrong ID.
			local track = tile:getTrack()
			if track and track.simCircuit == false then
				return TileBackgroundColor.NO_CIRCUIT
			end
			return TileBackgroundColor.OK
		elseif tile:isTrack() then
			return TileBackgroundColor.MISSING
		end
	elseif _Picker.highlightMode == TileHighlightMode.SWITCH then
		if tile.switchID then
			return TileBackgroundColor.OK
		elseif tile:isSwitch() then
			return TileBackgroundColor.MISSING
		end
	elseif _Picker.highlightMode == TileHighlightMode.SEMAPHORE then
		if tile.semaphoreID then
			-- A semaphore without any event in the scenery for a signal to go on, e.g. drawn with a wrong ID, cannot let the trains go there.
			local semaphore = _Obj:getSemaphore(tile.semaphoreID)
			if semaphore and semaphore:canShowProceed(tile.semaphoreShape) == false then
				return TileBackgroundColor.NO_CIRCUIT
			end
			return TileBackgroundColor.OK
		elseif tile:isSemaphore() then
			return TileBackgroundColor.MISSING
		end
	end
	return (tile.x + tile.y) % 2 == 0 and TileBackgroundColor.REGULAR or TileBackgroundColor.REGULAR_ODD
end

---Sets the frame color for the specified tile.
---@param tile Tile The tile for which to change the frame color.
---@param color TileColorEntry The frame color to be applied.
function Schematic:setTileFrameColor(tile, color)
	self.tileFrameColors[tile] = color
end

---Returns the frame color for the specified tile, or `nil` if the tile has no frame.
---@param tile Tile The tile for which to change the frame color.
---@return TileColorEntry?
function Schematic:getTileFrameColor(tile)
	return self.tileFrameColors[tile]
end

---Resets the tile frame colors.
function Schematic:resetTileFrameColors()
	_Utils.emptyTable(self.tileFrameColors)
end

---Sets the frame color for all selected tiles.
---@private
function Schematic:drawFrameSelection()
	for i, tile in ipairs(self.selectedTiles:getItems()) do
		self:setTileFrameColor(tile, TileFrameColor.SELECTION)
	end
end

---Sets the frame color for the currently active tile.
---@private
function Schematic:drawFrameActive()
	if not self.activeX or not self.activeY then
		return
	end
	local color = self.activeMode == PathMode.SHUNT and TileFrameColor.ACTIVE_SHUNT or TileFrameColor.ACTIVE
	if self.activeSubstitute then
		color = TileFrameColor.ACTIVE_SUBSTITUTE
	end
	self:setTileFrameColor(self:assertGetActiveTile(), color)
end

---Sets the frame color for the clickable tiles.
---@private
function Schematic:drawFrameClickable()
	if self.activeX and self.activeY then
		for i, column in ipairs(self.tiles) do
			for j, tile in ipairs(column) do
				if self:isRouteTarget(tile) then
					self:setTileFrameColor(tile, TileFrameColor.CLICKABLE)
				end
			end
		end
	end
end

---Sets the frame color for the tiles of the tracks of the trains marked (see `TrainStatusView.getMarkedTracks()`): the color of the status
---of the train, the red one pulsing slowly, once in two seconds, so that a problem is seen.
---@private
function Schematic:drawFrameTrains()
	local marked = TrainStatusView.getMarkedTracks()
	if not next(marked) then
		return
	end
	local pulse = 0.2 + 0.15 * math.cos(self.markPulseTime * math.pi)
	self:forEachTile(function(tile)
		local color = tile.trackID and marked[_Utils.deviceKey(tile.trackID)]
		if color then
			local alpha = color == TrainStatusView.COLORS.PROBLEM and pulse or 0.2
			self:setTileFrameColor(tile, {border = color, fill = {color[1], color[2], color[3], alpha}})
		end
	end)
end

---Sets the frame color for the currently hovered tile.
---@private
function Schematic:drawFrameHover()
	local hoveredTile = self:getHoveredTile()
	if hoveredTile and (_Picker.mode == PickerMode.TILE or _Picker.mode == PickerMode.PROPERTIES or _Picker.mode == PickerMode.ELECTRIFY or _Picker.mode == PickerMode.DEELECTRIFY) then
		self:setTileFrameColor(hoveredTile, TileFrameColor.HOVER)
	end
end

---Draws the specified Tile at the specified position.
---@param tile Tile The tile to be drawn.
function Schematic:drawTile(tile)
	local data = tile:getData()
	local x, y = self:getTilePos(tile)
	-- Calculate switch dim bits
	local switchDimBits = 0
	if data.tracks then
		for i = 1, 8 do
			if not tile:hasTraversibleTrackInDirection(i) then
				switchDimBits = switchDimBits + 2 ^ (i - 1)
			end
		end
	end
	local visible = not tile:isDimmedBySwitch()
	local occupied = visible and tile:isTrackOccupied()
	local reserved = visible and tile:isTrackReserved()
	local held = visible and tile:getTrackHold() ~= nil
	local forced = tile:isSwitchForced()
	local semaphore = tile:getSemaphore()
	local blockade = tile:getBlockade()
	_Draw.drawTile(x + tile.offset, y + tile.offset, tile.id, tile.electrified, occupied, reserved, forced, switchDimBits, semaphore, blockade, nil, nil, held)
end

---Draws the specified Tile's background.
---@param tile Tile The tile to be drawn.
function Schematic:drawTileBackground(tile)
	local x, y = self:getTilePos(tile)
	local color = self:getTileBackgroundColor(tile)
	if color.fill then
		love.graphics.setColor(color.fill)
		love.graphics.rectangle("fill", x, y, tile.size, tile.size)
	end
	if color.border then
		love.graphics.setColor(color.border)
		love.graphics.setLineWidth(1)
		love.graphics.rectangle("line", x + 0.5, y + 0.5, tile.size - 1, tile.size - 1)
	end
	if not color.fill and not color.border then
		_Draw.drawTileBackground(x, y)
	end
end

---Draws the specified Tile's frame.
---@param tile Tile The tile to be drawn.
function Schematic:drawTileFrame(tile)
	local x, y = self:getTilePos(tile)
	local color = self:getTileFrameColor(tile)
	if color and color.border then
		love.graphics.setColor(color.border)
		love.graphics.setLineWidth(1)
		love.graphics.rectangle("line", x + 0.5, y + 0.5, tile.size - 1, tile.size - 1)
	end
end

---Draws the specified Tile's frame background.
---@param tile Tile The tile to be drawn.
function Schematic:drawTileFrameBackground(tile)
	local x, y = self:getTilePos(tile)
	local color = self:getTileFrameColor(tile)
	if color and color.fill then
		love.graphics.setColor(color.fill)
		love.graphics.rectangle("fill", x, y, tile.size, tile.size)
	end
end

--####################################--
---------------- D A T A ---------------
--####################################--

---Restores the Schematic from the data saved to a file (see `TileGrid:deserialize()`), with its shortcut, which the editor can change.
---@param t table The saved data.
function Schematic:deserialize(t)
	self.shortcut = t.shortcut
	TileGrid.deserialize(self, t)
end

return Schematic
