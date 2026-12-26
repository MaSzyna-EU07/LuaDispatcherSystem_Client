local Tileset = require("Tileset")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")

---Functions for dealing with tile drawing.
local DrawUtils = {}

DrawUtils.tracks = Tileset("data/tracks.png", 18, 10, 14, 14)

---Turns the track flags into the track color to be displayed on the tile.
---@param electrified boolean? Whether the track is electrified.
---@param occupied boolean? Whether the track is occupied.
---@param reserved boolean? Whether the track is reserved.
---@param alarm boolean? Whether the track should flash red (for example when a switch is forced).
---@param held boolean? Whether the dispatcher of the server holds the track without a route (see `TrackHold`).
---@return TrackColor
function DrawUtils.getTrackColor(electrified, occupied, reserved, alarm, held)
	if alarm or occupied then
		return TrackColor.OCCUPIED
	elseif reserved then
		return TrackColor.RESERVED
	elseif held then
		return TrackColor.HELD
	elseif electrified then
		return TrackColor.ELECTRIFIED
	end
	return TrackColor.BASE
end

---Turns the blockade state into the blockade color to be displayed on the tile: a closed track has its own color, whatever the direction.
---@param blockadeState Blockade|BlockadeDirection? The blockade state to be displayed.
---@return BlockadeColor
function DrawUtils.getBlockadeColor(blockadeState)
	if not blockadeState then
		return BlockadeColor.NONE
	end
	if type(blockadeState) == "table" and blockadeState.closed then
		return BlockadeColor.CLOSED
	end
	local direction = type(blockadeState) == "table" and blockadeState.direction or blockadeState
	if direction == BlockadeDirection.BACKWARD then
		return BlockadeColor.BACKWARD
	elseif direction == BlockadeDirection.FORWARD then
		return BlockadeColor.FORWARD
	end
	return BlockadeColor.OFF
end

---Returns the colors of both lights of a semaphore showing the given image, `nil` for a light which is off, also when it is blinking.
---@param image string? The image of the semaphore, or `nil` if it is not known.
---@return SemaphoreColor? light1
---@return SemaphoreColor? light2
function DrawUtils.getSemaphoreLights(image)
	local data = image and SemaphoreImage[image]
	if not data then
		return nil, nil
	end
	local lit = _T % 1 < 0.5
	return (lit or not data.blink1) and data.color1 or nil, (lit or not data.blink2) and data.color2 or nil
end

---What a tile is drawn from, see `DrawUtils.drawTile()`:
--- - `id`: the ID of the tile in the database,
--- - `dimmedDirs`: the bitmask of the directions in which its track is dark,
--- - `trackColor`, `trackDark`: the color of the track, and whether it is dark now in all directions, as it flashes,
--- - `light1`, `light2`: the colors of the lights of the semaphore, `nil` for the ones which are off,
--- - `blockadeColor`: the color of the blockade generator,
--- - `background`: the color of the background, drawn by `SchematicPicture`,
--- - `x`, `y`: the position of the tile on the picture of the schematic.
---@alias TileLook {id: string, dimmedDirs: integer, trackColor: TrackColor, trackDark: boolean, light1: SemaphoreColor?, light2: SemaphoreColor?, blockadeColor: BlockadeColor, background: TileColorEntry, x: number, y: number}

---Returns the look of a tile which is not a part of a schematic, e.g. in the picker: with a clear track and a blockade set forward.
---@param id string The ID of the tile in the database.
---@param electrified boolean? Whether the track is electrified.
---@param image string? The image of the semaphore.
---@return TileLook
function DrawUtils.newLook(id, electrified, image)
	local light1, light2 = DrawUtils.getSemaphoreLights(image)
	return {
		id = id, dimmedDirs = 0, trackColor = DrawUtils.getTrackColor(electrified), trackDark = false, light1 = light1, light2 = light2,
		blockadeColor = BlockadeColor.FORWARD, background = TileBackgroundColor.REGULAR, x = 0, y = 0
	}
end

---Draws a tile without its background. It depends only on the given look, so that `SchematicPicture` knows when to draw it again.
---@param x number Top left corner X screen coordinate.
---@param y number Top left corner Y screen coordinate.
---@param look TileLook What the tile is drawn from.
---@param scale number? Tile scale.
---@param opacity number? Tile opacity, from 0 to 1.
function DrawUtils.drawTile(x, y, look, scale, opacity)
	local data = _TileDB:getTile(look.id)
	-- Background
	love.graphics.setColor(1, 1, 1, opacity)
	if data.background then
		DrawUtils.tracks:drawTile(data.background, 1, x, y, scale)
	end
	if data.backgroundXY then
		DrawUtils.tracks:drawTile(data.backgroundXY[1], data.backgroundXY[2], x, y, scale)
	end
	if data.tracks and not data.exit and not data.blockade then
		for i = 1, 8 do
			if _Utils.getBit(data.tracks, i) then
				DrawUtils.tracks:drawTile(i, 1, x, y, scale)
			end
		end
	end
	if data.buffer then
		DrawUtils.tracks:drawTile(data.buffer, 3, x, y, scale)
	end
	if data.blockade then
		DrawUtils.tracks:drawTile(data.blockade, 9, x, y, scale)
	end
	-- Blockade
	if data.blockade then
		local blockadeColor = look.blockadeColor
		love.graphics.setColor(blockadeColor[1], blockadeColor[2], blockadeColor[3], opacity)
		DrawUtils.tracks:drawTile(data.blockade, 10, x, y, scale)
	end
	-- Track
	local color = look.trackColor
	love.graphics.setColor(color[1], color[2], color[3], opacity)
	if data.tracks and not data.exit and not data.blockade and not look.trackDark then
		for i = 1, 8 do
			if _Utils.getBit(data.tracks, i) and not _Utils.getBit(look.dimmedDirs, i) then
				DrawUtils.tracks:drawTile(i, 2, x, y, scale)
			end
		end
	end
	if data.foreground then
		DrawUtils.tracks:drawTile(data.foreground, 2, x, y, scale)
	end
	-- Derailer
	love.graphics.setColor(1, 1, 1, opacity)
	if data.derailer then
		DrawUtils.tracks:drawTile(data.derailer, 7, x, y, scale)
	end
	if data.derailerL then
		DrawUtils.tracks:drawTile(data.derailerL, 8, x, y, scale)
	end
	-- Semaphore
	if data.semaphore then
		DrawUtils.tracks:drawTile(data.semaphore, 4, x, y, scale)
		if look.light1 then
			love.graphics.setColor(look.light1[1], look.light1[2], look.light1[3], opacity)
			DrawUtils.tracks:drawTile(data.semaphore, 5, x, y, scale)
		end
		if look.light2 then
			love.graphics.setColor(look.light2[1], look.light2[2], look.light2[3], opacity)
			DrawUtils.tracks:drawTile(data.semaphore, 6, x, y, scale)
		end
	end
end

---Draws tile's background graphics.
---@param x number Top left corner X screen coordinate.
---@param y number Top left corner Y screen coordinate.
---@param scale number? Tile scale.
---@param opacity number? Tile opacity, from 0 to 1.
function DrawUtils.drawTileBackground(x, y, scale, opacity)
	love.graphics.setColor(1, 1, 1, opacity)
	DrawUtils.tracks:drawTile(18, 3, x, y, scale)
end

return DrawUtils