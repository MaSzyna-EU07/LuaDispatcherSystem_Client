local Class = require("lua.core.class")

---The stations and the halts of a project, and which of them come after each one along the tracks, for the editor of the timetables
---(see `UITimetableEditor`): the halts on the way, the nearest stations, and the stations behind the ends of the scenery, in the order
---of their distances. A train passes through each station on its way, which its timetable must have, and through the halts, which it has only
---where the train stops.
---
---A name of the tiles (`Tile.stationName`) is a station if one of its tiles has the number of a track of a station; otherwise it is a halt,
---e.g. on the schematic of a line, also on a schematic with switches, e.g. a halt with a siding of a line, or within a junction. A train is at
---a station as soon as it is on the schematic of the station, the only station on it, also on a track without its name, e.g. a main track.
---
---TODO: The network could be found by the index of the map (`MapIndex` of the server) once the indexing is in CORE.
---@class StationNetwork : Class
---@overload fun(project: Project): StationNetwork
local StationNetwork = Class:derive("StationNetwork")

---A stop found from another one: its name, and how far it is, in tiles.
---@alias StationNetworkStop {name: string, distance: number}

---Creates the network of the given project. The ways from each stop are found when they are asked for first, see `:getWays()`.
---@param project Project The project.
function StationNetwork:new(project)
	---Whether each name is a station or a halt.
	---@type table<string, "station"|"halt">
	self.kinds = {}
	---The tiles of each name.
	---@type table<string, Tile[]>
	self.tiles = {}
	---The station of each schematic of one, the only one on it, by its shortcut.
	---@type table<string, string>
	self.schematicStations = {}
	---The ways from each stop, found once, see `:getWays()`.
	---@type table<string, table<string, number>[]>
	self.ways = {}
	---The names on each schematic, by its shortcut.
	---@type table<string, table<string, true>>
	local schematicNames = {}
	for i, entry in ipairs(project:getSchematics()) do
		local schematic = project:getSchematic(entry.shortcut)
		if schematic then
			local names = {}
			schematic:forEachTile(function(tile)
				local name = tile.stationName
				if name then
					self.tiles[name] = self.tiles[name] or {}
					table.insert(self.tiles[name], tile)
					self.kinds[name] = self.kinds[name] or "halt"
					if tile.stationTrack then
						self.kinds[name] = "station"
					end
					names[name] = true
				end
			end)
			schematicNames[entry.shortcut] = names
		end
	end
	for shortcut, names in pairs(schematicNames) do
		local station = nil
		for name, _ in pairs(names) do
			if self.kinds[name] == "station" then
				-- More than one station on a schematic: none of them takes the whole schematic.
				station = station == nil and name or false
			end
		end
		if station then
			self.schematicStations[shortcut] = station
		end
	end
end

---Returns whether the given name is a station or a halt of the project, or `nil` if it is neither.
---@param name string? The name.
---@return ("station"|"halt")?
function StationNetwork:getKind(name)
	return name and self.kinds[name] or nil
end

---Returns the stop the given tile is at: its name, or the station of its schematic.
---@private
---@param tile Tile The tile.
---@return string?
function StationNetwork:getStopAt(tile)
	return tile.stationName or (tile.schematic and self.schematicStations[tile.schematic.shortcut])
end

---Returns the ways from the given stop, found once: for each way a train can leave it, the stops it comes to, with their distances: the halts
---on it and the first station, past which the way is not followed, and the stations behind an end of the scenery it reaches, in their order.
---The tracks are followed through the switches both ways and through the arrows between the schematics, never turning back.
---@param name string The stop.
---@return table<string, number>[]
function StationNetwork:getWays(name)
	if self.ways[name] then
		return self.ways[name]
	end
	local ways = {}
	for i, tile in ipairs(self.tiles[name] or {}) do
		for j, dir in ipairs(tile:getTrackDirections()) do
			local way = self:follow(name, tile, dir)
			if next(way) then
				table.insert(ways, way)
			end
		end
	end
	self.ways[name] = ways
	return ways
end

---Follows the tracks from the given tile of the given stop in the given direction, and returns the stops it comes to with their distances,
---see `:getWays()`.
---@private
---@param name string The stop.
---@param start Tile The tile.
---@param startDir integer The direction.
---@return table<string, number>
function StationNetwork:follow(name, start, startDir)
	local found = {}
	local function record(stop, distance)
		if not found[stop] or found[stop] > distance then
			found[stop] = distance
		end
	end
	local queue, head = {}, 1
	local visited = {}
	local function push(tile, dir, distance)
		if not tile or not tile:isTrack() or not tile:hasTrackInDirection(_Dir.invertDir(dir)) then
			return
		end
		visited[tile] = visited[tile] or {}
		if visited[tile][dir] then
			return
		end
		visited[tile][dir] = true
		table.insert(queue, {tile = tile, dir = dir, distance = distance})
	end
	push(start:getNeighbor(startDir), startDir, 1)
	while queue[head] do
		local state = queue[head]
		head = head + 1
		local tile, distance = state.tile, state.distance
		local stop = self:getStopAt(tile)
		local passes = true
		if stop and stop ~= name then
			record(stop, distance)
			-- A way is not followed past a station.
			passes = self.kinds[stop] ~= "station"
		end
		if passes then
			if tile:isExitPoint() and tile:getWarpExitDirection() ~= state.dir then
				if tile:isSceneryEnd() then
					-- Out of the scenery: the stations behind it, in their order.
					for k, behind in ipairs(type(tile.sceneryEndStations) == "table" and tile.sceneryEndStations or {}) do
						record(behind, distance + k)
					end
				else
					local destination = tile:getWarpDestination()
					local dir = destination and destination:getWarpExitDirection()
					if destination and dir then
						push(destination:getNeighbor(dir), dir, distance + 1)
					end
				end
			else
				for k, dir in ipairs(tile:getPossibleTrackDirections(_Dir.invertDir(state.dir))) do
					push(tile:getNeighbor(dir), dir, distance + 1)
				end
			end
		end
	end
	return found
end

---Returns the stops which may come after the given one in a timetable, nearest first: the ones of the ways from it (see `:getWays()`), but not
---of the ways towards the stop before it, as the train does not turn back. Returns an empty list for a stop which is not in the project.
---@param name string? The stop.
---@param previous string? The stop before it in the timetable, if any.
---@return StationNetworkStop[]
function StationNetwork:getNext(name, previous)
	if not name or not self.kinds[name] then
		return {}
	end
	local best = {}
	for i, way in ipairs(self:getWays(name)) do
		if not (previous and way[previous]) then
			for stop, distance in pairs(way) do
				if stop ~= previous and (not best[stop] or best[stop] > distance) then
					best[stop] = distance
				end
			end
		end
	end
	local stops = {}
	for stop, distance in pairs(best) do
		table.insert(stops, {name = stop, distance = distance})
	end
	table.sort(stops, function(a, b)
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return a.name < b.name
	end)
	return stops
end

---Returns the station which a train going from the first given stop to the second one passes, but which is not between them in its timetable:
---the second one is not of the stops after the first one, but of the ones after one of their stations. Returns `nil` if there is none, also
---if either stop is not in the project, or the second one cannot be found from the first one at all.
---@param from string The stop the train leaves.
---@param to string The next stop of its timetable.
---@param previous string? The stop before the first one in the timetable, if any.
---@return string?
function StationNetwork:findMissingStation(from, to, previous)
	if not self.kinds[from] then
		return nil
	end
	local stops = self:getNext(from, previous)
	for i, stop in ipairs(stops) do
		if stop.name == to then
			return nil
		end
	end
	for i, stop in ipairs(stops) do
		if self.kinds[stop.name] == "station" then
			for j, after in ipairs(self:getNext(stop.name, from)) do
				if after.name == to then
					return stop.name
				end
			end
		end
	end
	return nil
end

return StationNetwork
