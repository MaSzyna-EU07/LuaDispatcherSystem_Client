local TrainWaitReason = require("lua.core.Enums.TrainWaitReason")
local LineWaitReason = require("lua.core.Enums.LineWaitReason")
local LineQueueView = require("LineQueueView")
local Protocol = require("lua.core.Protocol")

---What the dispatcher of a schematic does with a train, or why the train waits there, as the server has told it (`SET_TRAIN_STATUS`):
---whether the train has been on the schematic, the reason, the train, station, track or semaphore it names, the time it gives,
---and since when it has been so.
---@alias ClientTrainStatus {entered: boolean, reason: TrainWaitReason, by: string?, time: Time?, since: Time?}

---The text of the statuses of the trains (see `Objects.trainStatuses`), as the window of the trains (see `UITrainList`) and the tooltips
---of the tracks show them.
local TrainStatusView = {}

---What each reason says, with `%s` for the train, station, track or semaphore it names, and `%t` for the time it gives.
---@type table<TrainWaitReason, string>
local REASONS = {
	[TrainWaitReason.ROUTES_SET] = "przebiegi ustawione",
	[TrainWaitReason.ARRIVING] = "dojeżdża do stacji %s",
	[TrainWaitReason.DEPARTURE] = "odjazd o %t",
	[TrainWaitReason.CAB_CHANGE] = "zmiana kabiny do %t",
	[TrainWaitReason.RUN_AROUND] = "objazd lokomotywy",
	[TrainWaitReason.LETS_PASS] = "przepuszcza %s",
	[TrainWaitReason.OVERTAKING_LATER] = "o przepuszczaniu zdecyduje bliżej stacji",
	[TrainWaitReason.TRAIN_IN_FRONT] = "przed nim przy wjeździe jest inny pociąg",
	[TrainWaitReason.TRACK_TAKEN] = "czeka na %s, zajęty",
	[TrainWaitReason.BEST_ROUTE] = "czeka na lepszą drogę, zwalnia ją %s",
	[TrainWaitReason.LEAVING_FIRST] = "najpierw wyjeżdża %s",
	[TrainWaitReason.WAITS_IN_FRONT] = "czeka przed stacją, brak miejsca do czekania",
	[TrainWaitReason.LINE] = "czeka na szlak %s",
	[TrainWaitReason.SUBSTITUTE] = "Sz zapali się, gdy pociąg podjedzie pod %s",
	[TrainWaitReason.NO_ROUTE] = "brak wolnej drogi do %s",
	[TrainWaitReason.RETURN_PENDING] = "czeka na rozkład powrotny o %t",
	[TrainWaitReason.CANNOT_GO_ON] = "nie może jechać dalej: %s",
	[TrainWaitReason.CAB_PROBLEM] = "nie można zmienić kabiny",
}

---What the reasons which name a place say when that place is a station track (see `Protocol.decodeStationTrack()`), with `%t` for the track
---and `%s` for the station: e.g. "czeka na tor 4 stacji Warszawa Rembertów, zajęty".
---@type table<TrainWaitReason, string>
local STATION_TRACK_REASONS = {
	[TrainWaitReason.TRACK_TAKEN] = "czeka na tor %t stacji %s, zajęty",
	[TrainWaitReason.NO_ROUTE] = "brak wolnej drogi na tor %t stacji %s",
}

---The colors of the statuses in the window of the trains: blue for a train whose routes are set, yellow for one waiting for another train,
---red for a problem which may keep the train from finishing its timetable, or leave it stuck.
TrainStatusView.COLORS = {
	ROUTES_SET = {0.45, 0.7, 1},
	WAITS_FOR_TRAIN = {1, 0.85, 0.3},
	PROBLEM = {1, 0.4, 0.4},
}

---The reasons a train waits for another train.
---@type table<TrainWaitReason, true>
local WAITS_FOR_TRAIN = {
	[TrainWaitReason.LETS_PASS] = true,
	[TrainWaitReason.TRAIN_IN_FRONT] = true,
	[TrainWaitReason.TRACK_TAKEN] = true,
	[TrainWaitReason.BEST_ROUTE] = true,
	[TrainWaitReason.LEAVING_FIRST] = true,
	[TrainWaitReason.WAITS_IN_FRONT] = true,
	[TrainWaitReason.LINE] = true,
	[TrainWaitReason.NO_ROUTE] = true,
}

---The reasons which may keep the train from finishing its timetable, or leave it stuck.
---@type table<TrainWaitReason, true>
local PROBLEMS = {
	[TrainWaitReason.CANNOT_GO_ON] = true,
	[TrainWaitReason.CAB_PROBLEM] = true,
}

---The reasons a train is in as it should be: it goes on, comes to its stop, or stands there until its departure.
---@type table<TrainWaitReason, true>
local NORMAL = {
	[TrainWaitReason.ROUTES_SET] = true,
	[TrainWaitReason.ARRIVING] = true,
	[TrainWaitReason.DEPARTURE] = true,
}

---Returns whether the given status is one a train should be in, see `NORMAL`.
---@param status ClientTrainStatus The status.
---@return boolean
function TrainStatusView.isNormal(status)
	return NORMAL[status.reason] == true
end

---Returns the color of the given status of the given train, see `TrainStatusView.COLORS`, or `nil` for a status shown as the other text:
---e.g. a train coming to its stop. A train waiting for a closed line, which it has not been admitted onto, may be stuck there.
---@param timetableID string The timetable ID of the train.
---@param status ClientTrainStatus The status.
---@return number[]?
function TrainStatusView.getColor(timetableID, status)
	if status.reason == TrainWaitReason.ROUTES_SET then
		return TrainStatusView.COLORS.ROUTES_SET
	elseif PROBLEMS[status.reason] then
		return TrainStatusView.COLORS.PROBLEM
	elseif status.reason == TrainWaitReason.LINE and status.by then
		local blockade = _Obj:getBlockade(status.by)
		for i, entry in ipairs(blockade and blockade.queue or {}) do
			if entry.timetableID == timetableID and entry.reason == LineWaitReason.CLOSED then
				return TrainStatusView.COLORS.PROBLEM
			end
		end
	end
	return WAITS_FOR_TRAIN[status.reason] and TrainStatusView.COLORS.WAITS_FOR_TRAIN or nil
end

---Returns the text of the given status of the given train, in Polish. A train waiting to go onto a blockade gets the reason its queue tells
---(see `LineQueueView.getReasonText()`).
---@param timetableID string The timetable ID of the train.
---@param status ClientTrainStatus The status.
---@return string
function TrainStatusView.getReasonText(timetableID, status)
	local station, track = nil, nil
	if status.by then
		station, track = Protocol.decodeStationTrack(status.by)
	end
	local text
	if station and track and STATION_TRACK_REASONS[status.reason] then
		text = STATION_TRACK_REASONS[status.reason]:gsub("%%s", function() return station end):gsub("%%t", function() return track end)
		return text
	end
	text = REASONS[status.reason] or "?"
	text = text:gsub("%%s", function() return status.by or "?" end):gsub("%%t", function() return status.time and status.time:str() or "?" end)
	if status.reason == TrainWaitReason.LINE and status.by then
		local blockade = _Obj:getBlockade(status.by)
		for i, entry in ipairs(blockade and blockade.queue or {}) do
			if entry.timetableID == timetableID then
				return string.format("%s: %s", text, LineQueueView.getReasonText(entry))
			end
		end
	end
	return text
end

---Returns the main status of the given train, and the shortcut of its schematic: a status a train should not be in (see `:isNormal()`) on
---the schematic the train is on, then one on another schematic, e.g. of the station it comes to, which holds it already, then a status
---on the schematic the train is on, then any; of several, the one which has lasted the longest. Returns `nil` if the train has none.
---@param timetableID string The timetable ID of the train.
---@return ClientTrainStatus?, string?
function TrainStatusView.getMainStatus(timetableID)
	local best, bestSchematic, bestRank = nil, nil, math.huge
	local statuses = _Obj.trainStatuses[timetableID] or {}
	for i, schematic in ipairs(_Utils.tableGetSortedKeys(statuses)) do
		local status = statuses[schematic]
		local rank = (TrainStatusView.isNormal(status) and 2 or 0) + (status.entered and 0 or 1)
		local older = best and status.since and best.since and status.since:getInt() < best.since:getInt()
		if rank < bestRank or rank == bestRank and older then
			best, bestSchematic, bestRank = status, schematic, rank
		end
	end
	return best, bestSchematic
end

---Returns the line of the given status of the given train on the given schematic, e.g. `"Rem: czeka na tor Warszawa Rembertów t4, zajęty, od 10:49"`.
---@param timetableID string The timetable ID of the train.
---@param schematic string The shortcut of the schematic.
---@param status ClientTrainStatus The status.
---@return string
function TrainStatusView.getStatusText(timetableID, schematic, status)
	local since = status.since and string.format(", od %s", status.since:str()) or ""
	return string.format("%s: %s%s", schematic, TrainStatusView.getReasonText(timetableID, status), since)
end

---The columns of the window of the trains, see `TrainStatusView.getWindowLines()`.
---@type UITrainListColumn[]
TrainStatusView.COLUMNS = {
	{title = "Pociąg", width = 7},
	{title = "Kat.", width = 3},
	{title = "Położenie", width = 13},
	{title = "Schemat", width = 4},
	{title = "Stan"},
	{title = "Od", width = 3},
}

---Returns the lines of the window of the trains: a line for each train with a status, with its cells (see `TrainStatusView.COLUMNS`), with its number and category, where it stands
---and its main status (see `:getMainStatus()`), the trains in a status they should not be in first, the ones waiting longest first,
---and then the other ones by their numbers, each in the color of its status (see `:getColor()`). Returns a single line if no train has a status.
---@return UITrainListLine[]
function TrainStatusView.getWindowLines()
	local waiting, normal = {}, {}
	for i, timetableID in ipairs(_Utils.tableGetSortedKeys(_Obj.trainStatuses)) do
		local status = TrainStatusView.getMainStatus(timetableID)
		if status then
			table.insert(TrainStatusView.isNormal(status) and normal or waiting, timetableID)
		end
	end
	table.sort(waiting, function(a, b)
		local sa, sb = assert(TrainStatusView.getMainStatus(a)), assert(TrainStatusView.getMainStatus(b))
		local ta, tb = sa.since and sa.since:getInt() or math.huge, sb.since and sb.since:getInt() or math.huge
		if ta ~= tb then
			return ta < tb
		end
		return a < b
	end)
	local lines = {}
	for i, list in ipairs({waiting, normal}) do
		for j, timetableID in ipairs(list) do
			local status, schematic = TrainStatusView.getMainStatus(timetableID)
			local timetable = _Obj:getTimetable(timetableID)
			local category = timetable and timetable.category and string.format(" (%s)", timetable.category) or ""
			assert(status and schematic)
			local location = LineQueueView.getLocationText(timetableID)
			table.insert(lines, {
				text = string.format("%s%s, %s: %s", timetableID, category, location, TrainStatusView.getStatusText(timetableID, schematic, status)),
				cells = {
					timetableID,
					timetable and timetable.category or "",
					location,
					schematic,
					TrainStatusView.getReasonText(timetableID, status),
					status.since and status.since:str() or "",
				},
				timetableID = timetableID,
				color = TrainStatusView.getColor(timetableID, status),
			})
		end
	end
	if #lines == 0 then
		table.insert(lines, {text = "Serwer nie podał jeszcze stanu żadnego pociągu."})
	end
	return lines
end

---Returns the lines of the tooltip of a track for the given train on it: its status on each schematic it is handled on.
---@param timetableID string The timetable ID of the train.
---@return string[]
function TrainStatusView.getTooltipLines(timetableID)
	local lines = {}
	local statuses = _Obj.trainStatuses[timetableID] or {}
	for i, schematic in ipairs(_Utils.tableGetSortedKeys(statuses)) do
		table.insert(lines, "  " .. TrainStatusView.getStatusText(timetableID, schematic, statuses[schematic]))
	end
	if #lines > 0 then
		table.insert(lines, 1, string.format("Pociąg %s:", timetableID))
	end
	return lines
end

return TrainStatusView
