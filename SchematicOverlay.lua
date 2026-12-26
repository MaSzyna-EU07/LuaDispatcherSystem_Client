local Class = require("lua.core.class")
local PathMode = require("lua.core.Enums.PathMode")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local Protocol = require("lua.core.Protocol")
local TrainStatusView = require("TrainStatusView")

---What is shown over the picture of a schematic: the frames of the tiles (the trains marked, the selection, the targets of a route), the tools of
---the editor, the highlights and the test path. It is drawn straight in the window, so it stays sharp at any zoom, and only reads the schematic.
---@class SchematicOverlay : Class
---@overload fun(schematic: Schematic): SchematicOverlay
local SchematicOverlay = Class:derive("SchematicOverlay")

---Creates the overlay of a schematic.
---@param schematic Schematic The schematic it is shown over.
function SchematicOverlay:new(schematic)
	self.schematic = schematic
	---The frames of the tiles, collected again each time the overlay is drawn, see `:collectFrames()`.
	---@type table<Tile, TileColorEntry>
	self.frames = {}
	---The time the frames of the trains marked pulse by, in seconds, see `:addTrainFrames()`.
	self.pulseTime = 0
end

---Updates what changes with time.
---@param dt number Time delta in seconds.
function SchematicOverlay:update(dt)
	self.pulseTime = self.pulseTime + dt
end

---Sets the frame of the given tile, in the place of the one it has had.
---@param tile Tile The tile.
---@param color TileColorEntry The colors of the frame.
function SchematicOverlay:setFrame(tile, color)
	self.frames[tile] = color
end

---Returns the frame of the given tile, or `nil` if it has none.
---@param tile Tile The tile.
---@return TileColorEntry?
function SchematicOverlay:getFrame(tile)
	return self.frames[tile]
end

---Collects the frames of the tiles as they are now. A tile has one frame, the one set last.
function SchematicOverlay:collectFrames()
	_Utils.emptyTable(self.frames)
	-- The trains marked first, so that the frames of the editor go over them.
	self:addTrainFrames()
	self:addHoverFrame()
	self:addSelectionFrames()
	self:addActiveFrame()
	self:addTargetFrames()
	self.schematic.railTool:addFrames(self)
end

---Adds the frames of the tracks of the trains marked (see `TrainStatusView.getMarkedTracks()`): the color of the status of the train,
---the red one pulsing slowly, once in two seconds, so that a problem is seen.
---@private
function SchematicOverlay:addTrainFrames()
	local marked = TrainStatusView.getMarkedTracks()
	if not next(marked) then
		return
	end
	local pulse = 0.2 + 0.15 * math.cos(self.pulseTime * math.pi)
	self.schematic:forEachTile(function(tile)
		local color = tile.trackID and marked[_Utils.deviceKey(tile.trackID)]
		if color then
			local alpha = color == TrainStatusView.COLORS.PROBLEM and pulse or 0.2
			self:setFrame(tile, {border = color, fill = {color[1], color[2], color[3], alpha}})
		end
	end)
end

---Adds the frame of the tile under the mouse, in the modes which change single tiles.
---@private
function SchematicOverlay:addHoverFrame()
	local tile = self.schematic:getHoveredTile()
	if tile and (_Picker.mode == PickerMode.TILE or _Picker.mode == PickerMode.PROPERTIES or _Picker.mode == PickerMode.ELECTRIFY or _Picker.mode == PickerMode.DEELECTRIFY) then
		self:setFrame(tile, TileFrameColor.HOVER)
	end
end

---Adds the frames of the selected tiles.
---@private
function SchematicOverlay:addSelectionFrames()
	for i, tile in ipairs(self.schematic.selectedTiles:getItems()) do
		self:setFrame(tile, TileFrameColor.SELECTION)
	end
end

---Adds the frame of the tile the route being set starts from.
---@private
function SchematicOverlay:addActiveFrame()
	local schematic = self.schematic
	if not schematic.activeX or not schematic.activeY then
		return
	end
	local color = schematic.activeMode == PathMode.SHUNT and TileFrameColor.ACTIVE_SHUNT or TileFrameColor.ACTIVE
	if schematic.activeSubstitute then
		color = TileFrameColor.ACTIVE_SUBSTITUTE
	end
	self:setFrame(schematic:assertGetActiveTile(), color)
end

---Adds the frames of the tiles the route being set can lead to.
---@private
function SchematicOverlay:addTargetFrames()
	local schematic = self.schematic
	if not schematic.activeX or not schematic.activeY then
		return
	end
	schematic:forEachTile(function(tile)
		if schematic:isRouteTarget(tile) then
			self:setFrame(tile, TileFrameColor.CLICKABLE)
		end
	end)
end

---Draws the overlay in the window, where the view of the schematic is.
function SchematicOverlay:draw()
	self:collectFrames()
	local view = self.schematic.view
	love.graphics.push()
	love.graphics.translate(view:getPos())
	love.graphics.scale(view.scale)
	self:drawFrames()
	self:drawRectSelection()
	self:drawSizeTool()
	self.schematic.railTool:drawHover()
	self:drawTileGhost()
	self:drawHighlights()
	self:drawPathTest()
	love.graphics.pop()
end

---Draws the frames of the tiles: the insides of all of them first, so that they do not cover the borders.
---@private
function SchematicOverlay:drawFrames()
	if _Utils.tableIsEmpty(self.frames) then
		return
	end
	self.schematic:forEachTile(function(tile)
		local color = self:getFrame(tile)
		if color and color.fill then
			local x, y = self.schematic:getTilePos(tile)
			love.graphics.setColor(color.fill)
			love.graphics.rectangle("fill", x, y, tile.size, tile.size)
		end
	end)
	love.graphics.setLineWidth(1)
	self.schematic:forEachTile(function(tile)
		local color = self:getFrame(tile)
		if color and color.border then
			local x, y = self.schematic:getTilePos(tile)
			love.graphics.setColor(color.border)
			love.graphics.rectangle("line", x + 0.5, y + 0.5, tile.size - 1, tile.size - 1)
		end
	end)
end

---Draws the frame of the rectangle being selected.
---@private
function SchematicOverlay:drawRectSelection()
	local schematic = self.schematic
	if not schematic.dragX or not schematic.dragY or not schematic.hoverX or not schematic.hoverY then
		return
	end
	local x1, y1 = assert(math.min(schematic.dragX, schematic.hoverX)), assert(math.min(schematic.dragY, schematic.hoverY))
	local x2, y2 = assert(math.max(schematic.dragX, schematic.hoverX)) + 1, assert(math.max(schematic.dragY, schematic.hoverY)) + 1
	x1, y1 = schematic:coordsToCanvasPos(x1, y1)
	x2, y2 = schematic:coordsToCanvasPos(x2, y2)
	love.graphics.setColor(0, 1, 0)
	love.graphics.setLineWidth(2)
	love.graphics.rectangle("line", x1, y1, x2 - x1, y2 - y1)
end

---Draws the row or the column which would be added or removed.
---@private
function SchematicOverlay:drawSizeTool()
	local schematic = self.schematic
	if not schematic.hoverX or not schematic.hoverY or not schematic.hoverLineX or not schematic.hoverLineY then
		return
	end
	if _Picker.mode == PickerMode.ADD_COLUMN then
		local x1, y1 = schematic:coordsToCanvasPos(schematic.hoverLineX, 1)
		local x2, y2 = schematic:coordsToCanvasPos(schematic.hoverLineX, schematic.h + 1)
		love.graphics.setColor(0, 1, 0)
		love.graphics.setLineWidth(2)
		love.graphics.line(x1, y1, x2, y2)
	elseif _Picker.mode == PickerMode.ADD_ROW then
		local x1, y1 = schematic:coordsToCanvasPos(1, schematic.hoverLineY)
		local x2, y2 = schematic:coordsToCanvasPos(schematic.w + 1, schematic.hoverLineY)
		love.graphics.setColor(0, 1, 0)
		love.graphics.setLineWidth(2)
		love.graphics.line(x1, y1, x2, y2)
	elseif _Picker.mode == PickerMode.DEL_COLUMN then
		local x, y = schematic:coordsToCanvasPos(schematic.hoverX, 1)
		self:drawRemovedRect(x, y, schematic.TILE_SIZE, schematic.TILE_SIZE * schematic.h)
	elseif _Picker.mode == PickerMode.DEL_ROW then
		local x, y = schematic:coordsToCanvasPos(1, schematic.hoverY)
		self:drawRemovedRect(x, y, schematic.TILE_SIZE * schematic.w, schematic.TILE_SIZE)
	end
end

---Draws the rectangle of a row or a column which would be removed.
---@private
---@param x number
---@param y number
---@param w number
---@param h number
function SchematicOverlay:drawRemovedRect(x, y, w, h)
	love.graphics.setColor(1, 0, 0, 0.5)
	love.graphics.rectangle("fill", x, y, w, h)
	love.graphics.setColor(1, 0, 0)
	love.graphics.setLineWidth(2)
	love.graphics.rectangle("line", x, y, w, h)
end

---Draws the tile chosen in the picker, half transparent, where it would be put.
---@private
function SchematicOverlay:drawTileGhost()
	local schematic = self.schematic
	if _Picker.mode ~= PickerMode.TILE or not schematic.hoverX or not schematic.hoverY then
		return
	end
	local x, y = schematic:coordsToCanvasPos(schematic.hoverX, schematic.hoverY)
	local category = _Picker:getSelectedCategory()
	local image = category.display and category.display.image or "s1"
	_Draw.drawTile(x, y, _Picker:getSelectedTileID(), _Picker.electrified, false, false, false, 0, image, BlockadeDirection.FORWARD, 1, 0.5)
end

---Draws the highlights of the tiles, see `Schematic:highlightTile()`.
---@private
function SchematicOverlay:drawHighlights()
	local size = self.schematic.TILE_SIZE
	for i, highlight in ipairs(self.schematic.tileHighlights) do
		local x, y = self.schematic:coordsToCanvasPos(highlight.x, highlight.y)
		if highlight.type == Protocol.HighlightType.PROBLEM then
			-- A problem with a route pulses in red, twice a second.
			love.graphics.setColor(1, 0, 0, 0.3 + 0.3 * math.cos(highlight.t * math.pi * 4))
		else
			love.graphics.setColor(1, 1, 1, _Utils.mapc(1, 0, 0, 0.4, highlight.t / highlight.duration))
		end
		love.graphics.rectangle("fill", x, y, size, size)
	end
end

---Draws the test path, if there is one, see `Schematic:pathfindTest()`.
---@private
function SchematicOverlay:drawPathTest()
	local schematic = self.schematic
	if not schematic.pathTest then
		return
	end
	love.graphics.setColor(1, 0, 0)
	love.graphics.setLineWidth(2)
	for i, node in ipairs(schematic.pathTest) do
		if node.tile.schematic == schematic then
			local x, y = schematic:coordsToCanvasPos(node.tile.x + 0.5, node.tile.y + 0.5)
			if node.dir1 then
				local x1, y1 = schematic:coordsToCanvasPos(node.tile.x + 0.5 + _Dir.DIRS[node.dir1].x * 0.5, node.tile.y + 0.5 + _Dir.DIRS[node.dir1].y * 0.5)
				love.graphics.line(x1, y1, x, y)
			end
			if node.dir2 then
				local x2, y2 = schematic:coordsToCanvasPos(node.tile.x + 0.5 + _Dir.DIRS[node.dir2].x * 0.5, node.tile.y + 0.5 + _Dir.DIRS[node.dir2].y * 0.5)
				love.graphics.line(x, y, x2, y2)
			end
		end
	end
end

return SchematicOverlay
