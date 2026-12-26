-- The picture of a schematic (`SchematicPicture`): which tiles are drawn again, and when.
local T = dofile("tests/helper.lua")
local Schematic = require("Schematic")
local Objects = require("Objects")
local TrackHold = require("lua.core.TrackHold")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")

---Returns the ID of the first tile of the database which the given function accepts.
local function findID(accepts)
	local ids = {}
	for id, data in pairs(_TileDB.tiles) do
		if accepts(data) then table.insert(ids, tostring(id)) end
	end
	table.sort(ids)
	return assert(ids[1])
end

local HORIZONTAL = _Dir.dirsToBitsum({3, 7})
local TRACK = findID(function(data) return data.tracks == HORIZONTAL and not data.dirs and not data.semaphore and not data.blockade and not data.exit end)
local SEMAPHORE = findID(function(data) return data.tracks == HORIZONTAL and data.semaphore and not data.dirs end)
local BLOCKADE = findID(function(data) return data.blockade end)
local SWITCH = findID(function(data) return data.dirs and data.dirs[3] and #data.dirs[3] == 1 end)

---Returns a schematic of 6x3 tiles with its picture drawn already: in the row 2 a track T1 on (1..2, 2), a semaphore A on (3, 2),
---a switch 1 on (4, 2) and a blockade generator on (6, 2), the other tiles being empty.
local function newSchematic()
	_Obj = Objects()
	_T = 0
	_Picker.highlightMode = TileHighlightMode.OFF
	_Obj:addTrack("T1")
	_Obj:addSemaphore("A", {})
	_Obj:addSwitch("1")
	_Obj:addBlockade("B", {})
	local st = Schematic("Test", "T")
	st.w, st.h = 6, 3
	st:fill()
	st.picture:resize()
	for x, id in pairs({TRACK, TRACK, SEMAPHORE, SWITCH, [6] = BLOCKADE}) do
		st:assertGetTile(x, 2).id = id
	end
	st:assertGetTile(1, 2).trackID, st:assertGetTile(2, 2).trackID = "T1", "T1"
	st:assertGetTile(3, 2).semaphoreID = "A"
	st:assertGetTile(4, 2).switchID = "1"
	st:assertGetTile(6, 2).blockadeID = "B"
	assert(st.picture:update() == 18, "everything at first")
	return st
end

---Updates the picture and checks that exactly the tiles of the row 2 in the given columns have been drawn.
local function expectDrawn(st, columns, what)
	local drawn = {}
	st.picture:update()
	for i, look in ipairs(st.picture.changed) do
		local x, y = (look.x - st.picture.MARGIN) / st.TILE_SIZE + 1, (look.y - st.picture.MARGIN) / st.TILE_SIZE + 1
		assert(y == 2, what)
		table.insert(drawn, x)
	end
	assert(table.concat(drawn, ",") == columns, what .. ": " .. table.concat(drawn, ","))
end

T.test("nothing is drawn while nothing changes, without a change of the canvas either", function()
	local st = newSchematic()
	local setCanvas = rawget(love.graphics, "setCanvas")
	local count = 0
	---@diagnostic disable-next-line: duplicate-set-field
	love.graphics.setCanvas = function() count = count + 1 end
	assert(st.picture:update() == 0)
	_T = 0.7
	assert(st.picture:update() == 0 and count == 0, "nothing blinks")
	love.graphics.setCanvas = setCanvas
end)

T.test("a change of a device draws again its tiles alone", function()
	local st = newSchematic()
	local track = _Obj:assertGetTrack("T1")
	track:setOccupied(true)
	expectDrawn(st, "1,2", "occupied")
	track:setReserved(true)
	expectDrawn(st, "", "reserved, but shown as occupied")
	track:setOccupied(false)
	expectDrawn(st, "1,2", "reserved")
	track:setReserved(false)
	expectDrawn(st, "1,2", "clear")
	_Obj:setTrackHold("T1", setmetatable({}, {__index = TrackHold}))
	expectDrawn(st, "1,2", "held")
	_Obj:assertGetSemaphore("A"):setImage("s2")
	expectDrawn(st, "3", "a signal")
	_Obj:assertGetSwitch("1"):setState(false)
	expectDrawn(st, "4", "a switch")
	_Obj:assertGetBlockade("B"):setDirection(BlockadeDirection.BACKWARD)
	expectDrawn(st, "6", "a blockade set back")
	_Obj:assertGetBlockade("B"):setClosed(true)
	expectDrawn(st, "6", "a blockade closed")
end)

T.test("a blinking light and a forced switch are drawn again when they go on and off", function()
	local st = newSchematic()
	_Obj:assertGetSemaphore("A"):setImage("s3")
	expectDrawn(st, "3", "blinking")
	_T = 0.45
	expectDrawn(st, "", "still on")
	_T = 0.55
	expectDrawn(st, "3", "off")
	_T = 1.05
	expectDrawn(st, "3", "on")
	_Obj:assertGetSemaphore("A"):setImage("s2")
	expectDrawn(st, "", "the same light, not blinking")
	_T = 0
	_Obj:assertGetSwitch("1"):setForced(true)
	expectDrawn(st, "4", "forced")
	_T = 0.1
	expectDrawn(st, "", "still on")
	_T = 0.3
	expectDrawn(st, "4", "dark")
end)

T.test("a tile edited is drawn again, also one moved in the place of another", function()
	local st = newSchematic()
	st:assertGetTile(2, 2).electrified = false
	expectDrawn(st, "2", "without the overhead line")
	st:setTile(5, 2, st:assertGetTile(2, 2))
	st.picture:update()
	assert(st.picture.looks[5][2].id == TRACK and st.picture.looks[5][2].trackColor == TrackColor.BASE)
	assert(st.picture:update() == 0)
	_Picker.highlightMode = TileHighlightMode.SEMAPHORE
	st.picture:update()
	assert(st.picture.looks[3][2].background == TileBackgroundColor.OK)
	_Picker.highlightMode = TileHighlightMode.OFF
end)

T.test("everything is drawn again after a change of the size, of the synchronization or of the window", function()
	local st = newSchematic()
	st:addColumn()
	assert(st.picture:update() == 21 and st.picture:update() == 0)
	assert(st.view.w == 7 * 14 + 4 and st.view.h == 3 * 14 + 4)
	st.synced = not st.synced
	assert(st.picture:update() == 21 and st.picture:update() == 0)
	st.picture:invalidate()
	assert(st.picture:update() == 21 and st.picture:update() == 0)
end)

T.finish()
