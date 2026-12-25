local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local Trainset = require("lua.core.Trainset")
local TimetableFile = require("lua.core.TimetableFile")
local TimetableEditor = require("TimetableEditor")

---The editing of one trainset of the file of the timetables (see `TimetableFile`), of a circulation or of no circulation, without its window
---(see `UITrainsetEditor`): its vehicles are changed by `Trainset`, and each change is written to the data of the file at once, with what follows
---from it elsewhere, e.g. the names of the vehicles of the groups of cars. Each change can be undone.
---@class TrainsetEditor : Class
---@overload fun(file: table, place: TrainsetPlace): TrainsetEditor
local TrainsetEditor = Class:derive("TrainsetEditor")

---Where a trainset is in the file: in the given circulation, or at the given place in the list of the trainsets of no circulation.
---@alias TrainsetPlace {circulation: table?, index: integer?}

---The columns of the table of the vehicles, which stay in the order of the trainset.
---@type GuiTableColumn[]
TrainsetEditor.COLUMNS = {
	{title = "Nr", width = 2, sortable = false},
	{title = "Nazwa", width = 14, sortable = false},
	{title = "Typ", sortable = false},
	{title = "Odwrócony", width = 5, sortable = false},
	{title = "Sprzęg", width = 12, sortable = false},
	{title = "Ustawienia", width = 7, sortable = false},
	{title = "Obsada", width = 4, sortable = false},
	{title = "Ładunek", width = 7, sortable = false},
}

---What the bits of a coupling join (see `Trainset.COUPLING_BITS`), and their explanations.
---@type {bit: integer, text: string, tip: string}[]
TrainsetEditor.COUPLING_PARTS = {
	{bit = 1, text = "Mechaniczny", tip = "Sprzęg mechaniczny."},
	{bit = 2, text = "Przewód główny", tip = "Przewód główny hamulca."},
	{bit = 4, text = "Sterowanie", tip = "Sterowanie ukrotnione."},
	{bit = 8, text = "Wysokie napięcie", tip = "Przewód wysokiego napięcia, np. w zespołach trakcyjnych."},
	{bit = 16, text = "Przejście", tip = "Mostki i przejście między wagonami."},
	{bit = 32, text = "Przewód zasilający", tip = "Przewód zasilający (zbiorników głównych)."},
	{bit = 64, text = "Ogrzewanie", tip = "Ogrzewanie elektryczne wagonów."},
	{bit = 128, text = "Stały", tip = "Połączenie nierozłączne, np. członów zespołu trakcyjnego.\nPojazdy połączone na stałe są przesuwane, obracane i usuwane razem."},
	{bit = 256, text = "24 V", tip = "Obwód 24 V."},
	{bit = 512, text = "110 V", tip = "Obwód 110 V."},
	{bit = 1024, text = "3x400 V", tip = "Obwód 3x400 V."},
}

---The couplings used most, and their names.
---@type {coupling: integer, text: string}[]
TrainsetEditor.COUPLING_PRESETS = {
	{coupling = 0, text = "Brak"},
	{coupling = 3, text = "Towarowy"},
	{coupling = 99, text = "Osobowy"},
	{coupling = 115, text = "Osobowy z przejściem"},
}

---The names of the drivers, see `Trainset.DRIVERS`.
TrainsetEditor.DRIVER_NAMES = {headdriver = "przód", reardriver = "tył"}

---Creates the editor of the trainset at the given place, see `:isReadable()`.
---@param file table The data of the file.
---@param place TrainsetPlace The place.
function TrainsetEditor:new(file, place)
	self.file = file
	self.place = place
	---The table with the text of the trainset, and its field there.
	---@type table, string|integer
	self.owner, self.field = nil, nil
	if place.circulation then
		self.owner, self.field = _Utils.asTable(place.circulation.start), "trainset"
	else
		self.owner, self.field = _Utils.asTable(file.trainsets), assert(place.index)
	end
	---The trainset, or `nil` if its text cannot be read.
	---@type Trainset?
	self.trainset = Trainset.parse(self.owner[self.field])
	---The changes made since the editor was created, each with what it has written, in the order of writing.
	---@type {object: table, field: string|integer, value: any}[][]
	self.history = {}
	---What has been written by the change being made, besides the trainset.
	---@type {object: table, field: string|integer, value: any}[]
	self.written = {}
end

---Returns whether the trainset can be edited: it has vehicles, and all of them have been read.
---@return boolean
function TrainsetEditor:isReadable()
	return self.trainset ~= nil and #self.trainset.vehicles > 0 and not self.trainset:hasUnknownVehicles()
end

---Returns the trainset, which must have been read.
---@return Trainset
function TrainsetEditor:getTrainset()
	return assert(self.trainset)
end

---Returns where the trainset is, e.g. `"Obieg IC1"`.
---@return string
function TrainsetEditor:getTitle()
	if self.place.circulation then
		return "Obieg " .. tostring(self.place.circulation.id)
	end
	return string.format("Skład nr %d z listy", self.place.index)
end

---Sets the given field of the data of the file as a part of the change being made, so that it is undone with it.
---@param object table The table of the field.
---@param field string|integer The field.
---@param value any The value.
function TrainsetEditor:set(object, field, value)
	table.insert(self.written, {object = object, field = field, value = object[field]})
	object[field] = value
end

---Ends the change being made: writes the trainset as it is now. Returns whether anything has been changed.
---@return boolean
function TrainsetEditor:finishChange()
	local text = self:getTrainset():render()
	local written = Trainset.parse(self.owner[self.field])
	if not written or written:render() ~= text then
		self:set(self.owner, self.field, text)
	end
	if #self.written == 0 then
		return false
	end
	table.insert(self.history, self.written)
	self.written = {}
	return true
end

---Undoes the last change which has not been undone yet. Returns whether there was any.
---@return boolean
function TrainsetEditor:undo()
	local change = table.remove(self.history)
	if not change then
		return false
	end
	for i = #change, 1, -1 do
		change[i].object[change[i].field] = change[i].value
	end
	self.trainset = Trainset.parse(self.owner[self.field])
	return true
end

---Returns the circulations of the groups of cars whose vehicles are named in this trainset: the ones starting together with its circulation
---(see `TimetableFile.findStartPartners()`), also the disabled ones.
---@return table[]
function TrainsetEditor:getGroups()
	local groups = {}
	local own = self.place.circulation
	if not own then
		return groups
	end
	local track, first = _Utils.asTable(own.start).track, _Utils.asTable(own.timetables)[1]
	if not track or not first then
		return groups
	end
	for i, other in ipairs(_Utils.asTable(self.file.circulations)) do
		local start = _Utils.asTable(other.start)
		if other ~= own and TimetableFile.isNameList(other.vehicles) and not start.trainset and start.track == track and _Utils.asTable(other.timetables)[1] == first then
			table.insert(groups, other)
		end
	end
	return groups
end

---Returns the names of the vehicles of the other trainsets of the file, in lower case, with where each one is. The circulations disabled are left
---out, as their trainsets are not put on the tracks.
---@return table<string, Message>
function TrainsetEditor:getOtherNames()
	local names = {}
	local function add(object, field, where)
		if object ~= self.owner or field ~= self.field then
			for i, name in ipairs(Trainset.getNames(object[field])) do
				names[name:lower()] = names[name:lower()] or where
			end
		end
	end
	for i, circulation in ipairs(TimetableFile.getEnabledCirculations(self.file)) do
		add(_Utils.asTable(circulation.start), "trainset", Message("trainsets.inCirculation", {circulation = tostring(circulation.id)}))
	end
	local trainsets = _Utils.asTable(self.file.trainsets)
	for i = 1, #trainsets do
		add(trainsets, i, Message("trainsets.inList", {index = i}))
	end
	return names
end

---Returns all the names taken: the ones of the other trainsets, and the ones of this one.
---@return table<string, Message>
function TrainsetEditor:getTakenNames()
	local names = self:getOtherNames()
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		names[vehicle.name:lower()] = names[vehicle.name:lower()] or Message("trainsets.sameTrainset")
	end
	return names
end

---Gives the vehicle of the given place the given name, and changes the old one where the file names the vehicle by it, unless another vehicle still
---has it: in the groups of cars of this trainset, and as the locomotive of the shunting programs.
---@param index integer The place.
---@param name string The name.
function TrainsetEditor:setName(index, name)
	local vehicle = self:getTrainset().vehicles[index]
	local old = vehicle.name:lower()
	vehicle.name = name
	for i, other in ipairs(self:getTrainset().vehicles) do
		if other.name:lower() == old then
			return
		end
	end
	for i, circulation in ipairs(self:getGroups()) do
		local names, found = {}, false
		for j, member in ipairs(circulation.vehicles) do
			local same = member:lower() == old
			names[j] = same and name or member
			found = found or same
		end
		if found then
			self:set(circulation, "vehicles", names)
		end
	end
	if self:getOtherNames()[old] then
		return
	end
	for i, program in ipairs(_Utils.asTable(self.file.shunting)) do
		if type(program.locomotive) == "string" and program.locomotive:lower() == old then
			self:set(program, "locomotive", name)
		end
	end
end

---Renames the vehicle of the given place, see `:setName()`. Returns why it cannot be done, or `nil` if it has been.
---@param index integer The place.
---@param name string The name entered.
---@return string?
function TrainsetEditor:rename(index, name)
	name = _Utils.strTrim(name)
	local vehicle = self:getTrainset().vehicles[index]
	if name == "" then
		return "Nazwa pojazdu nie może być pusta."
	elseif name:find('[%s"]') then
		return "Nazwa pojazdu nie może zawierać spacji ani cudzysłowów."
	end
	if name:lower() ~= vehicle.name:lower() then
		local where = self:getTakenNames()[name:lower()]
		if where then
			return string.format("Nazwa %s jest już zajęta (%s).", name, Message.toText(where, "pl"))
		end
	end
	self:setName(index, name)
	self:finishChange()
	return nil
end

---Gives each vehicle whose name is taken, by another trainset or by a vehicle before it, the first free name (see `Trainset.getFreeName()`).
---@return {old: string, new: string}[] #The names changed.
function TrainsetEditor:fixNames()
	local renamed = {}
	local others, seen = self:getOtherNames(), {}
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		local old = vehicle.name
		if others[old:lower()] or seen[old:lower()] then
			local new = Trainset.getFreeName(old, self:getTakenNames())
			self:setName(i, new)
			table.insert(renamed, {old = old, new = new})
		end
		seen[vehicle.name:lower()] = true
	end
	self:finishChange()
	return renamed
end

---Moves the vehicles of the given places, see `Trainset:move()`.
---@param places integer[] The places.
---@param step -1|1 -1 towards the front, 1 towards the rear.
---@return boolean #Whether any has moved.
function TrainsetEditor:move(places, step)
	return self:getTrainset():move(places, step) and self:finishChange()
end

---Removes the vehicles of the given places, with their units, also from the groups of cars of the trainset.
---@param places integer[] The places.
---@return string[]? names The names of the vehicles removed, or `nil` if it cannot be done, as none would be left.
---@return string[]? groups The IDs of the circulations of the groups which have lost any.
function TrainsetEditor:remove(places)
	local removed = self:getTrainset():removeVehicles(places)
	if not removed then
		return nil
	end
	local names, gone, groups = {}, {}, {}
	for i, vehicle in ipairs(removed) do
		names[i] = vehicle.name
		gone[vehicle.name:lower()] = true
	end
	-- A name given twice stays with the vehicle which has not been removed.
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		gone[vehicle.name:lower()] = nil
	end
	for i, circulation in ipairs(self:getGroups()) do
		local kept = {}
		for j, name in ipairs(circulation.vehicles) do
			if not gone[name:lower()] then
				table.insert(kept, name)
			end
		end
		if #kept < #circulation.vehicles then
			self:set(circulation, "vehicles", #kept > 0 and kept or nil)
			table.insert(groups, tostring(circulation.id))
		end
	end
	self:finishChange()
	return names, groups
end

---Turns the vehicles of the given places where they stand, see `Trainset:turn()`.
---@param places integer[] The places.
---@return boolean #Whether it could be done.
function TrainsetEditor:turn(places)
	local turned = self:getTrainset():turn(places)
	self:finishChange()
	return turned
end

---Turns the part of the trainset from the first to the last of the given places, or the whole one, see `Trainset:turnPart()`.
---@param places integer[] The places.
---@return boolean #Whether it could be done.
function TrainsetEditor:turnPart(places)
	local turned = self:getTrainset():turnPart(places)
	self:finishChange()
	return turned ~= nil
end

---Puts the vehicles of the trainset in the given text, e.g. from the clipboard, after the given place, see `Trainset:insert()`. The ones whose names
---are taken get free ones.
---@param text string The text.
---@param index integer The place, 0 for the front.
---@return {vehicles: TrainsetVehicle[], renamed: {old: string, new: string}[], withoutDriver: string[]}? #What has been put in, or `nil` if the text is not a trainset, or a vehicle of it cannot be read.
function TrainsetEditor:paste(text, index)
	local pasted = Trainset.parse(TimetableEditor.normalizeTrainset(text))
	if not pasted or #pasted.vehicles == 0 or pasted:hasUnknownVehicles() then
		return nil
	end
	local taken, renamed = self:getTakenNames(), {}
	local names = {}
	for i, vehicle in ipairs(pasted.vehicles) do
		local new = Trainset.getFreeName(vehicle.name, taken)
		if new ~= vehicle.name then
			table.insert(renamed, {old = vehicle.name, new = new})
			vehicle.name = new
		end
		taken[new:lower()] = Message("trainsets.sameTrainset")
		names[i] = vehicle
	end
	local places, withoutDriver = self:getTrainset():insert(pasted, index)
	self:finishChange()
	return {vehicles = names, renamed = renamed, withoutDriver = withoutDriver}
end

---Sets the couplings of the vehicles of the given places to the next ones.
---@param places integer[] The places.
---@param coupling integer The coupling.
---@return boolean #Whether any has changed.
function TrainsetEditor:setCoupling(places, coupling)
	self:getTrainset():setCouplings(places, function() return coupling end)
	return self:finishChange()
end

---Joins or parts the given bit of the couplings of the vehicles of the given places to the next ones, see `TrainsetEditor.COUPLING_PARTS`.
---@param places integer[] The places.
---@param bit integer The bit.
---@param value boolean Whether it is joined.
---@return boolean #Whether any has changed.
function TrainsetEditor:setCouplingBit(places, bit, value)
	self:getTrainset():setCouplings(places, function(coupling)
		if Trainset.hasBit(coupling, bit) == value then
			return coupling
		end
		return value and coupling + bit or coupling - bit
	end)
	return self:finishChange()
end

---Sets the driver of the vehicles of the given places.
---@param places integer[] The places.
---@param driver "headdriver"|"reardriver"|"nobody" The driver, see `Trainset:setDriver()`.
---@return boolean #Whether any has changed.
function TrainsetEditor:setDriver(places, driver)
	for i, index in ipairs(places) do
		local vehicle = self:getTrainset().vehicles[index]
		-- The others are nobody too, under another name.
		if driver ~= "nobody" or Trainset.DRIVERS[vehicle.driver] then
			self:getTrainset():setDriver(index, driver)
		end
	end
	return self:finishChange()
end

---Sets the load of the vehicles of the given places. One which would have a load without a type is left as it is.
---@param places integer[] The places.
---@param amount number? How much of it, or `nil` for as much as each one has.
---@param loadType string? Its type, or `nil` for the one each one has.
---@return boolean #Whether any has changed.
function TrainsetEditor:setLoad(places, amount, loadType)
	for i, index in ipairs(places) do
		local vehicle = self:getTrainset().vehicles[index]
		local newAmount, newType = amount or tonumber(vehicle.load) or 0, loadType or vehicle.loadType
		if newAmount == 0 or newType then
			Trainset.setLoad(vehicle, newAmount, newType or "")
		end
	end
	return self:finishChange()
end

---Sets the additional settings of the vehicles of the given places, see `Trainset.setParameters()`.
---@param places integer[] The places.
---@param parameters string The settings.
---@return boolean #Whether any has changed.
function TrainsetEditor:setParameters(places, parameters)
	for i, index in ipairs(places) do
		Trainset.setParameters(self:getTrainset().vehicles[index], parameters)
	end
	return self:finishChange()
end

---Returns the given coupling in short: its number, with the name of its preset, or telling that it is permanent, e.g. `"3 (towarowy)"`.
---@param coupling integer The coupling.
---@return string
function TrainsetEditor.describeCoupling(coupling)
	for i, preset in ipairs(TrainsetEditor.COUPLING_PRESETS) do
		if preset.coupling == coupling then
			return string.format("%d (%s)", coupling, preset.text:lower())
		end
	end
	return coupling .. (Trainset.hasBit(coupling, Trainset.PERMANENT) and " (stały)" or "")
end

---Returns the cells of the row of the vehicle of the given place, and its tip: the vehicle as it is written, and what its coupling joins.
---@param index integer The place.
---@return string[] cells
---@return string tip
function TrainsetEditor:getRow(index)
	local trainset = self:getTrainset()
	local vehicle = trainset.vehicles[index]
	local coupling = Trainset.getCoupling(vehicle)
	local offset = tonumber(vehicle.offset) or 0
	local last = index == #trainset.vehicles
	local parts = {}
	for i, part in ipairs(TrainsetEditor.COUPLING_PARTS) do
		if Trainset.hasBit(coupling, part.bit) then
			table.insert(parts, part.text:lower())
		end
	end
	local cells = {
		tostring(index), vehicle.name, vehicle.type,
		Trainset.isTurned(vehicle) and "tak" or offset ~= 0 and vehicle.offset .. " m" or "",
		last and coupling == 0 and "" or TrainsetEditor.describeCoupling(coupling),
		vehicle.parameters or "",
		TrainsetEditor.DRIVER_NAMES[vehicle.driver] or "",
		vehicle.loadType and vehicle.load .. " " .. vehicle.loadType or "",
	}
	local lines = {Trainset.renderVehicle(vehicle)}
	if offset ~= 0 and offset ~= -1 then
		table.insert(lines, string.format("Odstęp od poprzedniego pojazdu: %s m", vehicle.offset))
	end
	table.insert(lines, "Sprzęg z następnym: " .. (#parts > 0 and table.concat(parts, ", ") or "brak"))
	return cells, table.concat(lines, "\n")
end

---Returns what is wrong with the trainset: the names given twice, no driver or several of them, and the vehicles not coupled; and the places of
---the vehicles with a name given twice. The trainsets of no circulation may have no driver, e.g. of cars standing on a track.
---@return Message[] problems
---@return table<integer, true> places
function TrainsetEditor:check()
	local problems, places = {}, {}
	local others, seen = self:getOtherNames(), {}
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		local key = vehicle.name:lower()
		local where = seen[key] and Message("trainsets.sameTrainset") or others[key]
		if where then
			places[i] = true
			table.insert(problems, Message("trainsets.duplicateVehicle", {vehicle = vehicle.name, other = where}))
		end
		seen[key] = true
	end
	local circulation = self.place.circulation
	local needsDriver = circulation ~= nil and TimetableFile.getPart(circulation) ~= "cars"
	return _Utils.tableAdd(problems, self:getTrainset():check(needsDriver)), places
end

return TrainsetEditor
