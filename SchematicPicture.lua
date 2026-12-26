local Class = require("lua.core.class")

---The picture of a schematic: its tiles with the state of the tracks, the switches, the semaphores and the blockades, kept on a canvas.
---It remembers what each tile has been drawn from (see `TileLook`) and draws again only the tiles which look different now,
---so nothing has to tell it about the changes.
---@class SchematicPicture : Class
---@overload fun(schematic: Schematic): SchematicPicture
local SchematicPicture = Class:derive("SchematicPicture")

---The width of the edge around the tiles, which tells whether the schematic is synchronized with the server, in pixels.
SchematicPicture.MARGIN = 2

---Creates the picture of a schematic.
---@param schematic Schematic The schematic shown.
function SchematicPicture:new(schematic)
	self.schematic = schematic
	---Whether everything has to be drawn again.
	self.whole = true
	---Whether the schematic was synchronized with the server when the edge was drawn.
	self.synced = true
	---What each tile has been drawn from, by its column and row.
	---@type TileLook[][]
	self.looks = {}
	---The looks of the tiles to be drawn now, see `:update()`.
	---@type TileLook[]
	self.changed = {}
	self:resize()
end

---Makes a new canvas for the size of the schematic. To be called each time that size changes.
function SchematicPicture:resize()
	local schematic = self.schematic
	self.canvas = love.graphics.newCanvas(self:getSize())
	self.looks = {}
	for x = 1, schematic.w do
		self.looks[x] = {}
		for y = 1, schematic.h do
			local look = _Draw.newLook("")
			look.x, look.y = schematic:coordsToCanvasPos(x, y)
			self.looks[x][y] = look
		end
	end
	self:invalidate()
end

---Returns the size of the picture at the scale 1.
---@return integer, integer
function SchematicPicture:getSize()
	local schematic = self.schematic
	return schematic.TILE_SIZE * schematic.w + self.MARGIN * 2, schematic.TILE_SIZE * schematic.h + self.MARGIN * 2
end

---Makes everything be drawn again by the next `:update()`.
function SchematicPicture:invalidate()
	self.whole = true
end

---Draws on the canvas the tiles which look different than when they were drawn, or everything if needed.
---@return integer drawn How many tiles have been drawn.
function SchematicPicture:update()
	local schematic = self.schematic
	if self.synced ~= schematic.synced then
		self.synced = schematic.synced
		self.whole = true
	end
	_Utils.emptyTable(self.changed)
	for x, column in ipairs(self.looks) do
		local tiles = schematic.tiles[x]
		for y, look in ipairs(column) do
			if self:updateLook(look, tiles[y]) or self.whole then
				table.insert(self.changed, look)
			end
		end
	end
	if #self.changed == 0 then
		return 0
	end
	love.graphics.setCanvas(self.canvas)
	if self.whole then
		self:drawEdge()
		self.whole = false
	end
	for i, look in ipairs(self.changed) do
		self:drawTileBackground(look)
		_Draw.drawTile(look.x, look.y, look)
	end
	love.graphics.setCanvas()
	return #self.changed
end

---Draws the picture in the window.
---@param x number The position of its top left corner.
---@param y number
---@param scale number
function SchematicPicture:draw(x, y, scale)
	love.graphics.setColor(1, 1, 1)
	love.graphics.draw(self.canvas, x, y, 0, scale)
end

---Changes the given look to how the given tile looks now. Returns whether it is different.
---Everything the drawing depends on has to be in the look: the drawing reads nothing else.
---@private
---@param look TileLook The look to be changed.
---@param tile Tile The tile.
---@return boolean
function SchematicPicture:updateLook(look, tile)
	local data = tile:getData()
	local dimmedDirs = 0
	if data.tracks then
		for i = 1, 8 do
			if not tile:hasTraversibleTrackInDirection(i) then
				dimmedDirs = dimmedDirs + 2 ^ (i - 1)
			end
		end
	end
	local visible = not tile:isDimmedBySwitch()
	local occupied = visible and tile:isTrackOccupied()
	local reserved = visible and tile:isTrackReserved()
	local held = visible and tile:getTrackHold() ~= nil
	local forced = tile:isSwitchForced()
	local trackColor = _Draw.getTrackColor(tile.electrified, occupied, reserved, forced, held)
	-- The track of a forced switch flashes.
	local trackDark = forced and _T % 0.4 >= 0.2 or false
	local light1, light2 = nil, nil
	if data.semaphore then
		local semaphore = tile:getSemaphore()
		light1, light2 = _Draw.getSemaphoreLights(semaphore and semaphore.image)
	end
	local blockadeColor = _Draw.getBlockadeColor(data.blockade and tile:getBlockade())
	local background = self:getBackgroundColor(tile)

	local changed = look.id ~= tile.id or look.dimmedDirs ~= dimmedDirs or look.trackColor ~= trackColor or look.trackDark ~= trackDark
		or look.light1 ~= light1 or look.light2 ~= light2 or look.blockadeColor ~= blockadeColor or look.background ~= background
	look.id, look.dimmedDirs, look.trackColor, look.trackDark = tile.id, dimmedDirs, trackColor, trackDark
	look.light1, look.light2, look.blockadeColor, look.background = light1, light2, blockadeColor, background
	return changed
end

---Returns the background color of the given tile, which depends on what is highlighted now (see `Picker.highlightMode`).
---@param tile Tile The tile.
---@return TileColorEntry
function SchematicPicture:getBackgroundColor(tile)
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

---Draws the edge around the tiles, yellow if the schematic is not synchronized with the server.
---@private
function SchematicPicture:drawEdge()
	if self.synced then
		love.graphics.setColor(0, 1, 1)
	else
		love.graphics.setColor(1, 1, 0)
	end
	love.graphics.rectangle("fill", 0, 0, self:getSize())
end

---Draws the background of a tile.
---@private
---@param look TileLook What the tile is drawn from.
function SchematicPicture:drawTileBackground(look)
	local color, size = look.background, self.schematic.TILE_SIZE
	if color.fill then
		love.graphics.setColor(color.fill)
		love.graphics.rectangle("fill", look.x, look.y, size, size)
	end
	if color.border then
		love.graphics.setColor(color.border)
		love.graphics.setLineWidth(1)
		love.graphics.rectangle("line", look.x + 0.5, look.y + 0.5, size - 1, size - 1)
	end
	if not color.fill and not color.border then
		_Draw.drawTileBackground(look.x, look.y)
	end
end

return SchematicPicture
