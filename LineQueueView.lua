local LineWaitReason = require("lua.core.Enums.LineWaitReason")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")

---The text of the trains waiting to go onto the blockades (see `Blockade.queue`), as the tooltips of the blockades and the window
---of the lines (see `UITrainList`) show it: each train with where it stands and why it waits.
local LineQueueView = {}

---What each reason says, with `%s` for the train or the station it names.
---@type table<LineWaitReason, string>
local REASONS = {
	[LineWaitReason.TURN] = "czeka na swoją kolej, pierwszy jedzie %s",
	[LineWaitReason.CLOSED] = "tor szlakowy zamknięty",
	[LineWaitReason.OTHER_WAY] = "po szlaku jedzie pociąg z przeciwka",
	[LineWaitReason.ROUTE_FROM_OTHER_END] = "z drugiego końca ustawiono przebieg na szlak",
	[LineWaitReason.ONE_WAY] = "szlak prowadzi tylko w drugą stronę",
	[LineWaitReason.NO_ROOM_BEHIND] = "brak toru w stacji %s za szlakiem",
	[LineWaitReason.NO_ROOM_AHEAD] = "brak miejsca do czekania w stacji %s",
	[LineWaitReason.WAY_TAKEN] = "droga do szlaku zajęta",
}

---Returns why the given train waits, in Polish. Without a known reason, a train ready to go waits to be let in, and the other one is not ready.
---@param entry LineQueueEntry The train.
---@return string
function LineQueueView.getReasonText(entry)
	local text = entry.reason and REASONS[entry.reason]
	if not text then
		return entry.ready and "czeka na wjazd" or "nie jest gotowy do wjazdu"
	end
	if text:find("%s", 1, true) then
		return string.format(text, entry.by or "?")
	end
	return text
end

---Returns where the given train stands: a tile of the track of its driver (see `Vehicle.timetableID`), or of another vehicle of its consist
---(see `Objects.trainConsists`), a station track first, and the schematic of that tile, or `nil` if the train is on no known track.
---@param timetableID string The timetable ID of the train.
---@return Tile?, Schematic?
function LineQueueView.findTrain(timetableID)
	local trackIDs, driverTrackID = LineQueueView.getTrainTracks(timetableID)
	local found, foundSchematic, foundRank = nil, nil, math.huge
	if _Project then
		for i, schematic in ipairs(_Project:getSchematics()) do
			schematic:forEachTile(function(tile)
				local trackID = tile.trackID and _Utils.deviceKey(tile.trackID)
				if trackID and trackIDs[trackID] then
					-- The station track with the driver first, then any station track, then the track with the driver, then any track.
					local rank = (tile.stationName and 0 or 2) + (trackID == driverTrackID and 0 or 1)
					if rank < foundRank then
						found, foundSchematic, foundRank = tile, schematic, rank
					end
				end
			end)
		end
	end
	return found, foundSchematic
end

---Returns the tracks the given train is on, as a set of their IDs in lowercase (as `Objects.tracks` keeps them): the tracks with its driver
---(see `Vehicle.timetableID`) or with another vehicle of its consist (see `Objects.trainConsists`), and the first track with its driver, if any.
---@param timetableID string The timetable ID of the train.
---@return table<string, true>, string?
function LineQueueView.getTrainTracks(timetableID)
	local consist = {}
	local known = _Obj.trainConsists[timetableID]
	if known then
		for i, vehicle in ipairs(known.vehicles) do
			consist[vehicle.id] = true
		end
	end
	local trackIDs, driverTrackID = {}, nil
	for i, trackID in ipairs(_Obj.tracks:getList()) do
		local track = _Obj.tracks:get(trackID)
		for vehicleID, _ in pairs(track and track.vehicles or {}) do
			local vehicle = _Obj:getVehicle(vehicleID)
			if vehicle and vehicle.timetableID == timetableID then
				driverTrackID = driverTrackID or trackID
			end
			if consist[vehicleID] or vehicle and vehicle.timetableID == timetableID then
				trackIDs[trackID] = true
			end
		end
	end
	return trackIDs, driverTrackID
end

---Returns how the given station track is shown, e.g. `"Warszawa Rembertów, tor 3"`, or only the name of the station without a track.
---@param station string The name of the station.
---@param track string? The station track.
---@return string
function LineQueueView.getStationTrackText(station, track)
	return track and string.format("%s, tor %s", station, track) or station
end

---Returns where the given train stands, as shown: the station and its track (see `.getStationTrackText()`), the track ID, or `"?"`.
---@param timetableID string The timetable ID of the train.
---@return string
function LineQueueView.getLocationText(timetableID)
	local tile = LineQueueView.findTrain(timetableID)
	if not tile then
		return "?"
	end
	local name = tile.stationName
	if name then
		return LineQueueView.getStationTrackText(name, tile.stationTrack)
	end
	return tostring(tile.trackID)
end

---Returns the line of the given train: its number and category, the way it goes, since when it waits, where it stands and why it waits,
---e.g. `"TME109503 (TME) P, od 09:40, Warszawa Wschodnia Towarowa t12: brak miejsca do czekania w stacji Warszawa Rembertów"`.
---@param entry LineQueueEntry The train.
---@return string
function LineQueueView.getEntryText(entry)
	local timetable = _Obj:getTimetable(entry.timetableID)
	local category = timetable and timetable.category and string.format(" (%s)", timetable.category) or ""
	local direction = entry.direction == BlockadeDirection.BACKWARD and "N" or "P"
	local since = entry.since and string.format(", od %s", entry.since:str()) or ""
	return string.format("%s%s %s%s, %s: %s", entry.timetableID, category, direction, since, LineQueueView.getLocationText(entry.timetableID), LineQueueView.getReasonText(entry))
end

---Returns the blockades with trains waiting to go onto them, by their IDs.
---@return Blockade[]
function LineQueueView.getBlockadesWithQueues()
	local blockades = {}
	for i, id in ipairs(_Obj.blockades:getList()) do
		local blockade = _Obj.blockades:get(id)
		if blockade and #blockade.queue > 0 then
			table.insert(blockades, blockade)
		end
	end
	return blockades
end

---Returns the header line of the given blockade in the window of the lines: its ID, the way it is set, and whether its track is closed.
---@param blockade Blockade The blockade.
---@return string
function LineQueueView.getBlockadeText(blockade)
	local direction = blockade.direction == BlockadeDirection.FORWARD and "P" or blockade.direction == BlockadeDirection.BACKWARD and "N" or "X"
	return string.format("Blokada %s, kierunek %s%s", blockade.id, direction, blockade.closed and ", tor zamknięty" or "")
end

---The columns of the window of the lines, see `LineQueueView.getWindowLines()`.
---@type UITrainListColumn[]
LineQueueView.COLUMNS = {
	{title = "Pociąg", width = 7},
	{title = "Kat.", width = 3},
	{title = "Kier.", width = 3},
	{title = "Od", width = 3},
	{title = "Położenie", width = 13},
	{title = "Przyczyna"},
}

---Returns the lines of the window of the lines: a header for each blockade with trains waiting, and a line for each of the trains,
---with its timetable ID and its cells (see `LineQueueView.COLUMNS`), or a single line if no train waits.
---@return UITrainListLine[]
function LineQueueView.getWindowLines()
	local lines = {}
	for i, blockade in ipairs(LineQueueView.getBlockadesWithQueues()) do
		table.insert(lines, {text = LineQueueView.getBlockadeText(blockade), header = true})
		for j, entry in ipairs(blockade.queue) do
			local timetable = _Obj:getTimetable(entry.timetableID)
			table.insert(lines, {
				text = "    " .. LineQueueView.getEntryText(entry),
				cells = {
					entry.timetableID,
					timetable and timetable.category or "",
					entry.direction == BlockadeDirection.BACKWARD and "N" or "P",
					entry.since and entry.since:str() or "",
					LineQueueView.getLocationText(entry.timetableID),
					LineQueueView.getReasonText(entry),
				},
				timetableID = entry.timetableID,
			})
		end
	end
	if #lines == 0 then
		table.insert(lines, {text = "Żaden pociąg nie czeka na wjazd na szlak."})
	end
	return lines
end

return LineQueueView
