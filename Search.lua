local LineQueueView = require("LineQueueView")

---Finds what is on the schematics of the project by a part of its name: the schematics, the stations, the tracks, the switches, the semaphores,
---and the trains and the vehicles the server has told about, for the window of the search (see `UISearchWindow`).
local Search = {}

---The kinds of what can be found, in the order they are listed in when they match the same.
---@alias SearchKind "schematic"|"station"|"train"|"vehicle"|"track"|"switch"|"semaphore"

---Something which can be found: its ID, the same as long as it is there, its kind and its name, the schematic it is on, and its tiles there, none for
---a schematic. What is drawn on several schematics is there once for each of them. `keys` are the texts it is found by, see `Search.fold()`.
---@alias SearchObject {id: string, kind: SearchKind, name: string, schematic: Schematic, tiles: Tile[], keys: string[]}

---The kinds in their order, and their names shown.
---@type {kind: SearchKind, name: string}[]
Search.KINDS = {
	{kind = "schematic", name = "Schemat"},
	{kind = "station", name = "Stacja"},
	{kind = "train", name = "Pociąg"},
	{kind = "vehicle", name = "Pojazd"},
	{kind = "track", name = "Tor"},
	{kind = "switch", name = "Rozjazd"},
	{kind = "semaphore", name = "Semafor"},
}

---The place and the name of each kind.
---@type table<SearchKind, integer>, table<SearchKind, string>
local KIND_ORDER, KIND_NAMES = {}, {}
for i, entry in ipairs(Search.KINDS) do
	KIND_ORDER[entry.kind], KIND_NAMES[entry.kind] = i, entry.name
end

---The Polish letters without their marks.
local LETTERS = {
	["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n", ["ó"] = "o", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
	["Ą"] = "a", ["Ć"] = "c", ["Ę"] = "e", ["Ł"] = "l", ["Ń"] = "n", ["Ó"] = "o", ["Ś"] = "s", ["Ź"] = "z", ["Ż"] = "z",
}

---Returns the name of the given kind, as it is shown.
---@param kind SearchKind
---@return string
function Search.getKindName(kind)
	return KIND_NAMES[kind]
end

---Returns the given text as it is compared: in lower case, without the marks of the Polish letters and the spaces around it.
---@param text string
---@return string
function Search.fold(text)
	return (text:gsub("[\195-\197][\128-\191]", LETTERS):lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

---Returns all which can be found now, in the order of the kinds and the names, the numbers in them as numbers, and then of the schematics.
---The tiles are read each time, so that also what has just been changed in the editor is found.
---@param project Project
---@return SearchObject[]
function Search.getObjects(project)
	---@type SearchObject[]
	local objects = {}
	---The tracks on the schematics, by the keys of their devices, see `Search.addVehicles()`.
	---@type table<string, SearchObject[]>
	local tracks = {}
	for i, schematic in ipairs(project:getSchematics()) do
		Search.add(objects, "schematic", schematic.name, schematic).keys = {
			Search.fold(schematic.name), Search.fold(schematic.shortcut), Search.fold(schematic:getFullName()),
		}
		---@type table<string, SearchObject>
		local found = {}
		schematic:forEachTile(function(tile)
			local names = {
				station = tile.stationName,
				track = tile.trackID,
				switch = tile.switchID,
				-- An arrow only names the semaphore at its other end.
				semaphore = tile:isSemaphore() and tile.semaphoreID or nil,
			}
			for kind, name in pairs(names) do
				local id = Search.getID(kind, name, schematic)
				if not found[id] then
					found[id] = Search.add(objects, kind, name, schematic)
					if kind == "track" then
						local key = _Utils.deviceKey(name)
						tracks[key] = tracks[key] or {}
						table.insert(tracks[key], found[id])
					end
				end
				table.insert(found[id].tiles, tile)
			end
		end)
	end
	Search.addTrains(objects, tracks)
	Search.addVehicles(objects, tracks)
	Search.sort(objects, project:getSchematics())
	return objects
end

---Returns the ID of the given object. A train is in one place at a time, so its ID does not depend on the schematic.
---@param kind SearchKind
---@param name string
---@param schematic Schematic
---@return string
function Search.getID(kind, name, schematic)
	if kind == "train" then
		return kind .. "#" .. name
	end
	return kind .. "#" .. schematic.shortcut .. "#" .. name
end

---Adds an object, found by its name, without any tiles, to the given ones, and returns it.
---@param objects SearchObject[]
---@param kind SearchKind
---@param name string
---@param schematic Schematic
---@return SearchObject
function Search.add(objects, kind, name, schematic)
	local object = {id = Search.getID(kind, name, schematic), kind = kind, name = name, schematic = schematic, tiles = {}, keys = {Search.fold(name)}}
	table.insert(objects, object)
	return object
end

---Adds the trains which stand on any track of the schematics, each with the whole track it is at, see `LineQueueView.findTrain()`.
---@param objects SearchObject[]
---@param tracks table<string, SearchObject[]> The tracks, by the keys of their devices.
function Search.addTrains(objects, tracks)
	for i, timetableID in ipairs(_Obj:getTimetableList()) do
		local tile, schematic = LineQueueView.findTrain(timetableID)
		if tile and tile.trackID and schematic then
			local train = Search.add(objects, "train", timetableID, schematic)
			for j, track in ipairs(tracks[_Utils.deviceKey(tile.trackID)]) do
				if track.schematic == schematic then
					train.tiles = track.tiles
				end
			end
		end
	end
end

---Adds the vehicles which stand on any track of the schematics, also the ones without a train, each with one track it is on: one of a station,
---if there is any.
---@param objects SearchObject[]
---@param tracks table<string, SearchObject[]> The tracks, by the keys of their devices.
function Search.addVehicles(objects, tracks)
	---@type table<string, SearchObject>
	local places = {}
	for i, trackID in ipairs(_Obj.tracks:getList()) do
		local device = _Obj.tracks:get(trackID)
		local drawn = tracks[_Utils.deviceKey(trackID)]
		if device and drawn then
			for vehicleID, _ in pairs(device.vehicles) do
				for j, track in ipairs(drawn) do
					local place = places[vehicleID]
					if not place or (track.tiles[1].stationName and not place.tiles[1].stationName) then
						places[vehicleID] = track
					end
				end
			end
		end
	end
	for vehicleID, track in pairs(places) do
		local vehicle = _Obj:getVehicle(vehicleID)
		local object = Search.add(objects, "vehicle", vehicle and vehicle:getDisplayName() or vehicleID, track.schematic)
		-- Several vehicles may have the same name.
		object.id, object.tiles = "vehicle#" .. vehicleID, track.tiles
	end
end

---Sorts the given objects as `Search.getObjects()` returns them.
---@param objects SearchObject[]
---@param schematics Schematic[] The schematics in their order.
function Search.sort(objects, schematics)
	local places = {}
	for i, schematic in ipairs(schematics) do
		places[schematic] = i
	end
	---The texts the objects are compared by, with the numbers in them as long as one another.
	---@type table<SearchObject, string>
	local texts = {}
	for i, object in ipairs(objects) do
		texts[object] = Search.fold(object.name):gsub("%d+", function(digits) return ("0"):rep(12 - #digits) .. digits end)
	end
	table.sort(objects, function(a, b)
		if KIND_ORDER[a.kind] ~= KIND_ORDER[b.kind] then
			return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
		elseif texts[a] ~= texts[b] then
			return texts[a] < texts[b]
		elseif places[a.schematic] ~= places[b.schematic] then
			return places[a.schematic] < places[b.schematic]
		end
		return a.id < b.id
	end)
end

---Returns how well the given key matches the given text: 1 if it is the same, 2 if it begins with the text, 3 if a part of it is the text,
---e.g. `it10` in `rem_it10`, 4 if a part begins with it, e.g. in `rem_it101`, 5 if the text is anywhere else in it, or `nil` if it is not there.
---The parts are between the characters which are neither letters nor digits.
---@param key string The key, see `Search.fold()`.
---@param text string The text, folded too.
---@return integer?
function Search.getRank(key, text)
	if key == text then
		return 1
	end
	local place = key:find(text, 1, true)
	if place == 1 then
		return 2
	end
	local rank = nil
	while place do
		local after = place + #text
		if key:sub(place - 1, place - 1):find("%w") then
			rank = rank or 5
		elseif key:sub(after, after):find("%w") then
			rank = 4
		else
			return 3
		end
		place = key:find(text, place + 1, true)
	end
	return rank
end

---Returns the ones of the given objects which match the given text, the best ones first (see `Search.getRank()`), then the ones on the current
---schematic, and otherwise in the order given. Nothing matches an empty text.
---@param objects SearchObject[]
---@param text string The text, as typed.
---@param current Schematic? The current schematic.
---@return SearchObject[]
function Search.find(objects, text, current)
	text = Search.fold(text)
	local found = {}
	if text == "" then
		return found
	end
	---The place of each object found: the lower, the earlier.
	---@type table<SearchObject, integer>
	local places = {}
	for i, object in ipairs(objects) do
		local best = nil
		for j, key in ipairs(object.keys) do
			local rank = Search.getRank(key, text)
			best = rank and math.min(best or rank, rank) or best
		end
		if best then
			table.insert(found, object)
			places[object] = (best * 2 + (object.schematic == current and 0 or 1)) * #objects + i
		end
	end
	table.sort(found, function(a, b) return places[a] < places[b] end)
	return found
end

return Search
