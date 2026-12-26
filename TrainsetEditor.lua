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
	{title = "Nazwa", width = 11, sortable = false},
	{title = "Typ", sortable = false},
	{title = "Odwrócony", width = 5, sortable = false},
	{title = "Sprzęg", width = 9, sortable = false},
	{title = "Ustawienia", width = 6, sortable = false},
	{title = "Obsada", width = 4, sortable = false},
	{title = "Ładunek", width = 6, sortable = false},
	{title = "Grupa", width = 8, sortable = false},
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

---The names of the loads used most, by their names in the simulator.
---@type table<string, string>
TrainsetEditor.LOAD_NAMES = {
	pantstate = "pantografy", passengers = "pasażerowie", luggage = "bagaż", workers = "pracownicy",
	coal = "węgiel", coal_duff = "miał węglowy", coke = "koks", lignite = "węgiel brunatny", iron_ore = "ruda żelaza", sulfur = "siarka", scrap_metal = "złom",
	sand = "piasek", gravel = "żwir", aggregate = "kruszywo", ballast = "tłuczeń", cement = "cement",
	logs = "kłody", logs_3m = "kłody 3 m", logs_4m = "kłody 4 m", logs_5m = "kłody 5 m", planks = "deski", sawdust = "trociny", biomass = "biomasa", corn = "kukurydza",
	rails = "szyny", slabs = "slaby", steel_coils = "kręgi stali", steel_beams = "belki stalowe", sheet_piles = "grodzice",
	crude_oil = "ropa naftowa", diesel_fuel = "olej napędowy", heating_oil = "olej opałowy", petrol = "benzyna", aviation_fuel = "paliwo lotnicze",
	ethanol = "etanol", methanol = "metanol", water = "woda", molasses = "melasa", liquid_fertilizer = "nawóz płynny", molten_sulfur = "siarka płynna",
	sulphuric_acid = "kwas siarkowy", hydrochloric_acid = "kwas solny", propane = "propan", butane = "butan",
	["20ft"] = "kontener 20 stóp", ["20ft+20ft"] = "2 kontenery 20 stóp", ["20ft_tank"] = "cysterna 20 stóp", ["40fthc"] = "kontener 40 stóp", ["40ft_tank"] = "cysterna 40 stóp",
	["45fthc"] = "kontener 45 stóp", goods = "towary", fertilizer = "nawóz",
}
---What is chosen for a vehicle without a load.
TrainsetEditor.NO_LOAD = "bez ładunku"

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
	self.trainset = Trainset.parse(self.owner[self.field], _VehicleCatalog)
	---The changes made since the editor was created, each with what it has written, in the order of writing.
	---@type {object: table, field: string|integer, value: any}[][]
	self.history = {}
	---What has been written by the change being made, besides the trainset.
	---@type {object: table, field: string|integer, value: any}[]
	self.written = {}
	---Where the trains of the timetables change their direction, once found, see `:getReversals()`.
	---@type table<string, table<integer, true>>
	self.reversals = {}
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
	self.trainset = Trainset.parse(self.owner[self.field], _VehicleCatalog)
	return true
end

---Returns the circulations of the groups of cars (see `TimetableFile.PARTS`) the vehicles of this trainset may belong to, also the disabled ones:
---its own circulation, if it is of cars, and the others starting together with it (see `TimetableFile.findStartPartners()`). For a trainset
---of no circulation, the ones whose cars are given by no trainset, e.g. the ones a shunting program brings from it.
---@return table[]
function TrainsetEditor:getGroups()
	local groups = {}
	local own = self.place.circulation
	if own and not TimetableFile.getPart(own) then
		return groups
	end
	if own and TimetableFile.getPart(own) == "cars" then
		table.insert(groups, own)
	end
	-- The locomotives and the groups starting together with a trainset given.
	local given = {}
	local partners = own and {} or TimetableFile.findStartPartners(self.file)
	for i, pair in ipairs(partners) do
		given[pair.locomotive] = given[pair.locomotive] or _Utils.asTable(pair.locomotive.start).trainset ~= nil or _Utils.asTable(pair.cars.start).trainset ~= nil
	end
	for i, pair in ipairs(partners) do
		given[pair.cars] = given[pair.locomotive]
	end
	for i, other in ipairs(_Utils.asTable(self.file.circulations)) do
		local start = _Utils.asTable(other.start)
		if other ~= own and TimetableFile.getPart(other) == "cars" and not start.trainset then
			local belongs
			if own then
				local track, first = _Utils.asTable(own.start).track, _Utils.asTable(own.timetables)[1]
				belongs = track ~= nil and first ~= nil and start.track == track and _Utils.asTable(other.timetables)[1] == first
			else
				belongs = not given[other]
			end
			if belongs then
				table.insert(groups, other)
			end
		end
	end
	return groups
end

---Returns the group whose vehicles are not named, so that it has all the cars of this trainset which are in no other one, as long as there is only
---one such group. A trainset of no circulation has none, as its cars may be in no group.
---@param without table? A group left out, as if it was not there.
---@return table?
function TrainsetEditor:getRestGroup(without)
	local rest = nil
	if self.place.circulation then
		for i, group in ipairs(self:getGroups()) do
			if group ~= without and not TimetableFile.isNameList(group.vehicles) and (group == self.place.circulation or not TimetableFile.isDisabled(group)) then
				if rest then
					return nil
				end
				rest = group
			end
		end
	end
	return rest
end

---Returns the places of the vehicles of the locomotive: the ones with a driver, with their units.
---@return table<integer, true>
function TrainsetEditor:getLocomotive()
	local places = {}
	for i, place in ipairs(self:getTrainset():extendToUnits(self:getTrainset():getDriven())) do
		places[place] = true
	end
	return places
end

---What a vehicle belongs to: the locomotive, a group of cars (its circulation), by its name or as the one having the rest of the cars
---(see `TrainsetEditor:getRestGroup()`), another group naming it too, which is wrong, and whether the trainset may have groups at all.
---@alias TrainsetMember {locomotive: boolean, group: table?, rest: boolean, other: table?, hasGroups: boolean}

---Returns what each vehicle of this trainset belongs to, by their places. A disabled group counts only for the vehicles no other one names.
---@return TrainsetMember[]
function TrainsetEditor:getMembers()
	local named, others = {}, {}
	local groups = self:getGroups()
	for i, disabled in ipairs({false, true}) do
		for j, group in ipairs(groups) do
			local names = TimetableFile.isNameList(group.vehicles) and TimetableFile.isDisabled(group) == disabled and group.vehicles or {}
			for k, name in ipairs(names) do
				name = name:lower()
				if not named[name] then
					named[name] = group
				elseif named[name] ~= group and not disabled then
					others[name] = others[name] or group
				end
			end
		end
	end
	local rest, locomotive = self:getRestGroup(), self:getLocomotive()
	local hasGroups = #groups > 0 or self.place.circulation ~= nil and TimetableFile.getPart(self.place.circulation) ~= nil
	local members = {}
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		local name = vehicle.name:lower()
		local isRest = not named[name] and not locomotive[i] and rest ~= nil
		members[i] = {locomotive = locomotive[i] == true, group = named[name] or isRest and rest or nil, rest = isRest, other = others[name], hasGroups = hasGroups}
	end
	return members
end

---Writes the names of the vehicles of the given group, or removes them if there are none, as a part of the change being made.
---@param group table The circulation of the group.
---@param places table<integer, true> The places of its vehicles in this trainset. The names it has from elsewhere are kept after them.
function TrainsetEditor:setMembers(group, places)
	local names, own = {}, {}
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		own[vehicle.name:lower()] = true
		if places[i] then
			table.insert(names, vehicle.name)
		end
	end
	local old = TimetableFile.isNameList(group.vehicles) and group.vehicles or {}
	for i, name in ipairs(old) do
		if not own[name:lower()] then
			table.insert(names, name)
		end
	end
	if table.concat(names, " ") ~= table.concat(old, " ") then
		self:set(group, "vehicles", #names > 0 and names or nil)
	end
end

---Puts the vehicles of the given places, with their units, in the given group, without ending the change being made. The locomotive
---can only be taken out of one.
---The group having the rest of the cars gets the names of the ones it keeps, if any of them leaves it.
---@param places integer[] The places.
---@param group table? The circulation of the group, or `nil` for none.
function TrainsetEditor:assign(places, group)
	local members = self:getMembers()
	---@type table<integer, true>, table<table|false, true>
	local changed, affected = {}, {}
	for i, place in ipairs(self:getTrainset():extendToUnits(places)) do
		local member = members[place]
		if (not member.locomotive or not group) and (member.group ~= group or member.other) then
			changed[place] = true
			affected[group or false], affected[member.group or false], affected[member.other or false] = true, true, true
		end
	end
	for i, other in ipairs(self:getGroups()) do
		if affected[other] then
			local names, own = {}, {}
			for j, name in ipairs(TimetableFile.isNameList(other.vehicles) and other.vehicles or {}) do
				names[name:lower()] = true
			end
			for place, member in ipairs(members) do
				if changed[place] then
					own[place] = other == group or nil
				else
					own[place] = names[self:getTrainset().vehicles[place].name:lower()] or (member.rest and member.group == other) or nil
				end
			end
			self:setMembers(other, own)
		end
	end
end

---Puts the vehicles of the given places, with their units, in the given group of cars, or in none.
---@param places integer[] The places.
---@param group table? The circulation of the group, see `TrainsetEditor:getGroups()`, or `nil` for none.
---@return boolean #Whether anything has changed: the locomotive is in no group.
function TrainsetEditor:setGroup(places, group)
	self:assign(places, group)
	return self:finishChange()
end

---Returns what a new group of the vehicles of the given places would be (see `TrainsetEditor:addGroup()`): the places of its cars, and,
---if this trainset is of a circulation of the whole train, the places of the other cars, which get a group of their own then.
---If no cars are given and there are no groups yet, the new one is of all the cars.
---Returns `nil` and why if there cannot be one.
---@param places integer[] The places.
---@return {places: integer[], others: integer[]?}?, string?
function TrainsetEditor:planGroup(places)
	local own = self.place.circulation
	if not own then
		return nil, "Grupa wagonów to obieg z rozkładami. Dodaj obieg wagonów w zakładce „Obiegi”, a potem wybierz go tutaj."
	elseif not _Utils.asTable(own.start).track then
		return nil, "Pociąg z grupami wagonów musi zaczynać na torze, a nie na końcu scenerii."
	elseif #_Utils.asTable(own.timetables) == 0 then
		return nil, "Obieg nie ma rozkładów. Dodaj je, zanim podzielisz wagony na grupy."
	end
	local locomotive = self:getLocomotive()
	local whole = not TimetableFile.getPart(own)
	if whole and not next(locomotive) then
		return nil, "Skład nie ma maszynisty, więc nie wiadomo, który pojazd jest lokomotywą."
	end
	local cars, chosen = {}, {}
	for i, place in ipairs(self:getTrainset():extendToUnits(places)) do
		if not locomotive[place] then
			table.insert(cars, place)
			chosen[place] = true
		end
	end
	local others = {}
	for i = 1, #self:getTrainset().vehicles do
		if not locomotive[i] and not chosen[i] then
			table.insert(others, i)
		end
	end
	if #cars == 0 then
		if #others == 0 then
			return nil, "Skład nie ma wagonów poza lokomotywą."
		elseif #self:getGroups() > 0 then
			return nil, "Zaznacz wagony, które mają tworzyć grupę. Pojazd z maszynistą należy do lokomotywy."
		end
		cars, others = others, {}
	end
	return {places = cars, others = whole and others or nil}
end

---Renames the given group of cars, which is its circulation. Returns why it cannot be done, or `nil` if it has been.
---@param group table The circulation of the group.
---@param id string The name entered.
---@return string?
function TrainsetEditor:renameGroup(group, id)
	id = _Utils.strTrim(id)
	local problem = TimetableEditor.getCirculationIDProblem(self.file, tostring(group.id), id)
	if not problem and id ~= tostring(group.id) then
		for i, change in ipairs(TimetableEditor.renameInGroupOrders(self.file, tostring(group.id), id)) do
			self:set(change.timetable, "groupOrder", change.order)
		end
		self:set(group, "id", id)
		self:finishChange()
	end
	return problem
end

---Returns whether the locomotive of this trainset would be the one of a whole train again without the given group: it is its only one, the two
---have the same timetables, and no other cars go with any of them.
---@param group table The circulation of the group.
---@return boolean
function TrainsetEditor:isOnlyGroup(group)
	local own = self.place.circulation
	if not own or TimetableFile.getPart(own) ~= "locomotive" or #self:getGroups() > 1 then
		return false
	end
	local numbers = {}
	for i, number in ipairs(_Utils.asTable(own.timetables)) do
		numbers[number] = true
	end
	for i, other in ipairs(self.file.circulations) do
		for j, number in ipairs(other ~= own and other ~= group and _Utils.asTable(other.timetables) or {}) do
			if numbers[number] then
				return false
			end
		end
	end
	return table.concat(_Utils.asTable(own.timetables), " ") == table.concat(_Utils.asTable(group.timetables), " ")
end

---Returns what the removal of the given group would do (see `TrainsetEditor:removeGroup()`): how many vehicles of this trainset it has, whether
---the circulation of the locomotive becomes the one of the whole train again (see `TrainsetEditor:isOnlyGroup()`), and otherwise the group which
---gets the cars, as the one having the rest of them, or `nil` if they will be in none. Returns `nil` if it cannot be removed here:
---the trainset is in its circulation.
---@param group table The circulation of the group.
---@return {count: integer, whole: boolean, rest: table?}?
function TrainsetEditor:planGroupRemoval(group)
	if group == self.place.circulation then
		return nil
	end
	local count = 0
	for i, member in ipairs(self:getMembers()) do
		count = count + (member.group == group and 1 or 0)
	end
	return {count = count, whole = self:isOnlyGroup(group), rest = self:getRestGroup(group)}
end

---Removes the given group: its circulation, while its timetables and vehicles stay, see `TrainsetEditor:planGroupRemoval()`.
---@param group table The circulation of the group.
---@return boolean #Whether it could be done.
function TrainsetEditor:removeGroup(group)
	local plan = self:planGroupRemoval(group)
	if not plan then
		return false
	end
	local circulations = {}
	for i, circulation in ipairs(self.file.circulations) do
		if circulation ~= group then
			table.insert(circulations, circulation)
		end
	end
	self:set(self.file, "circulations", circulations)
	if plan.whole then
		self:set(assert(self.place.circulation), "part", nil)
	end
	return self:finishChange()
end

---Adds a circulation of cars starting together with the one of this trainset, as a part of the change being made.
---@param source table The circulation whose timetables and other data it gets.
---@param base string The ID wanted, see `TimetableEditor.getFreeCirculationID()`.
---@return table
function TrainsetEditor:addCars(source, base)
	local timetables, circulations = {}, {}
	for i, number in ipairs(_Utils.asTable(source.timetables)) do
		timetables[i] = number
	end
	local cars = {
		id = TimetableEditor.getFreeCirculationID(self.file, base), part = "cars", start = {track = assert(self.place.circulation).start.track}, timetables = timetables,
		carrier = source.carrier, parking = source.parking, disabled = source.disabled,
	}
	for i, circulation in ipairs(self.file.circulations) do
		circulations[i] = circulation
	end
	table.insert(circulations, cars)
	self:set(self.file, "circulations", circulations)
	return cars
end

---Makes a new group of the vehicles of the given places, see `TrainsetEditor:planGroup()`: a circulation of cars with the timetables of the group
---they have been in, or of the first group, or else of the circulation of this trainset. A circulation of the whole train becomes the one of its
---locomotive, and its other cars, if any, get a group of their own.
---@param places integer[] The places.
---@return table[]? #The circulations added, the one of the given vehicles first, or `nil` if it cannot be done.
function TrainsetEditor:addGroup(places)
	local plan = self:planGroup(places)
	if not plan then
		return nil
	end
	local own = assert(self.place.circulation)
	local added = {}
	if plan.others then
		self:set(own, "part", "locomotive")
		added[1] = self:addCars(own, own.id .. "_W")
		if #plan.others > 0 then
			added[2] = self:addCars(own, own.id .. "_W")
		end
		-- By their names from the start: a group without them would have the rest of the cars.
		for i, list in ipairs({plan.places, #plan.others > 0 and plan.others or nil}) do
			local members = {}
			for j, place in ipairs(list) do
				members[place] = true
			end
			self:setMembers(added[i], members)
		end
	else
		local source = self:getMembers()[plan.places[1]].group or self:getGroups()[1]
		-- The names are given before the group is there, so that the one having the rest of the cars gives up only these.
		self:assign(plan.places, nil)
		added[1] = self:addCars(source or own, source and tostring(source.id) or own.id .. "_W")
		local members = {}
		for i, place in ipairs(plan.places) do
			members[place] = true
		end
		self:setMembers(added[1], members)
	end
	self:finishChange()
	return added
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
	local elsewhere = self:getOtherNames()[old] ~= nil
	for i, circulation in ipairs(self:getGroups()) do
		local names, found = {}, false
		for j, member in ipairs(TimetableFile.isNameList(circulation.vehicles) and circulation.vehicles or {}) do
			local same = member:lower() == old
			names[j] = same and name or member
			found = found or same
		end
		-- A group brought from a trainset of no circulation may name the vehicle of another one.
		if found and (self.place.circulation or not elsewhere) then
			self:set(circulation, "vehicles", names)
		end
	end
	if elsewhere then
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

---Takes the names of the given vehicles, which have left this trainset, out of its groups of cars, as a part of the change being made.
---@param removed TrainsetVehicle[] The vehicles.
---@return string[] #The IDs of the circulations of the groups which have lost any.
function TrainsetEditor:leaveGroups(removed)
	local gone, groups = {}, {}
	for i, vehicle in ipairs(removed) do
		gone[vehicle.name:lower()] = true
	end
	-- A name given twice stays with the vehicle which has not been removed.
	for i, vehicle in ipairs(self:getTrainset().vehicles) do
		gone[vehicle.name:lower()] = nil
	end
	for i, circulation in ipairs(self:getGroups()) do
		local kept, names = {}, TimetableFile.isNameList(circulation.vehicles) and circulation.vehicles or {}
		for j, name in ipairs(names) do
			if not gone[name:lower()] then
				table.insert(kept, name)
			end
		end
		if #kept < #names then
			self:set(circulation, "vehicles", #kept > 0 and kept or nil)
			table.insert(groups, tostring(circulation.id))
		end
	end
	return groups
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
	local names = {}
	for i, vehicle in ipairs(removed) do
		names[i] = vehicle.name
	end
	local groups = self:leaveGroups(removed)
	self:finishChange()
	return names, groups
end

---Moves the vehicles of the given places, with their units, to a new trainset at the end of the list of the trainsets of no circulation, with
---the header of this one, behind it if it is known how long it is (see `VehicleCatalog:placeBehind()`), and otherwise in the same place. They leave
---the groups of cars of this trainset. Without a driver, the new trainset stands.
---@param places integer[] The places.
---@return integer? index The place of the new trainset in the list, or `nil` if it cannot be done, as no vehicle would be left here.
---@return string[]? groups The IDs of the circulations of the groups which have lost any vehicle.
---@return boolean? placed Whether the new trainset has been put behind this one.
function TrainsetEditor:split(places)
	local part = self:getTrainset():copyPart(places, true)
	local removed = self:getTrainset():removeVehicles(places)
	if not removed or #removed == 0 then
		return nil
	end
	if #part:getDriven() == 0 then
		part.velocity = "0"
	end
	local placed = _VehicleCatalog:placeBehind(part, self:getTrainset())
	local groups = self:leaveGroups(removed)
	local trainsets = self.file.trainsets
	if type(trainsets) == "table" then
		self:set(trainsets, #trainsets + 1, part:render())
	else
		self:set(self.file, "trainsets", {part:render()})
	end
	self:finishChange()
	return #self.file.trainsets, groups, placed
end

---Returns the text of a trainset of the vehicles of the given places, with their units, or of the whole one if there are none, for the clipboard.
---@param places integer[] The places.
---@return string
function TrainsetEditor:copy(places)
	local trainset = self:getTrainset()
	return (#places > 0 and trainset:copyPart(places, true) or trainset):render(true)
end

---Puts copies of the vehicles of the given places, with their units, after the last one of them, under free names and without drivers. Each one is in
---the group of cars which names the vehicle it is a copy of.
---@param places integer[] The places.
---@return TrainsetVehicle[] #The copies.
function TrainsetEditor:duplicate(places)
	local trainset = self:getTrainset()
	places = trainset:extendToUnits(places)
	if #places == 0 then
		return {}
	end
	local members = self:getMembers()
	local part = trainset:copyPart(places, false)
	local copies = part.vehicles
	self:giveFreeNames(copies)
	---@type table<TrainsetVehicle, table?>
	local groupOf = {}
	for i, place in ipairs(places) do
		groupOf[copies[i]] = not members[place].rest and members[place].group or nil
	end
	trainset:insert(part, places[#places])
	for i, group in ipairs(self:getGroups()) do
		local named, own = {}, {}
		for j, name in ipairs(TimetableFile.isNameList(group.vehicles) and group.vehicles or {}) do
			named[name:lower()] = true
		end
		local any = false
		for j, vehicle in ipairs(trainset.vehicles) do
			own[j] = named[vehicle.name:lower()] or groupOf[vehicle] == group or nil
			any = any or groupOf[vehicle] == group
		end
		if any then
			self:setMembers(group, own)
		end
	end
	self:finishChange()
	return copies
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
	local vehicles = pasted.vehicles
	local renamed = self:giveFreeNames(vehicles)
	local places, withoutDriver = self:getTrainset():insert(pasted, index)
	self:finishChange()
	return {vehicles = vehicles, renamed = renamed, withoutDriver = withoutDriver}
end

---Gives each of the given vehicles, which are not in this trainset yet, the first free name if its own is taken (see `Trainset.getFreeName()`).
---@param vehicles TrainsetVehicle[] The vehicles.
---@return {old: string, new: string}[] #The names changed.
function TrainsetEditor:giveFreeNames(vehicles)
	local taken, renamed = self:getTakenNames(), {}
	for i, vehicle in ipairs(vehicles) do
		local new = Trainset.getFreeName(vehicle.name, taken)
		if new ~= vehicle.name then
			table.insert(renamed, {old = vehicle.name, new = new})
			vehicle.name = new
		end
		taken[new:lower()] = Message("trainsets.sameTrainset")
	end
	return renamed
end

---Sets the couplings of the vehicles of the given places to the next ones.
---@param places integer[] The places.
---@param coupling integer The coupling.
---@return boolean #Whether any has changed.
function TrainsetEditor:setCoupling(places, coupling)
	local trainset = self:getTrainset()
	trainset:setCouplings(places, function(_, index) return trainset:limitCoupling(index, coupling) end)
	return self:finishChange()
end

---Couples the vehicles of the given places to the next ones by all they can be coupled by (see `Trainset:getAllowedCoupling()`), if it is known.
---@param places integer[] The places.
---@return boolean #Whether any has changed.
function TrainsetEditor:setFullCoupling(places)
	local trainset = self:getTrainset()
	trainset:setCouplings(places, function(coupling, index) return trainset:getAllowedCoupling(index) or coupling end)
	return self:finishChange()
end

---Returns whether any vehicle of the given places can be coupled to the next one by all of the given coupling. The vehicles not known can.
---@param places integer[] The places.
---@param coupling integer The coupling.
---@return boolean
function TrainsetEditor:canCouple(places, coupling)
	local trainset = self:getTrainset()
	for i, index in ipairs(places) do
		if trainset.vehicles[index + 1] and trainset:limitCoupling(index, coupling) == coupling then
			return true
		end
	end
	return false
end

---Joins or parts the given bit of the couplings of the vehicles of the given places to the next ones, see `TrainsetEditor.COUPLING_PARTS`.
---The vehicles which cannot be coupled by it are left as they are.
---@param places integer[] The places.
---@param bit integer The bit.
---@param value boolean Whether it is joined.
---@return boolean #Whether any has changed.
function TrainsetEditor:setCouplingBit(places, bit, value)
	local trainset = self:getTrainset()
	trainset:setCouplings(places, function(coupling, index)
		if Trainset.hasBit(coupling, bit) == value or value and trainset:limitCoupling(index, bit) ~= bit then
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

---Returns how much of the given load the given vehicle gets, if it is to have the given amount: not more than it takes; and as much as it takes
---if no amount is given, while it has none, or while it has the pantographs in the place of a load. 0 if it is not known how much it takes.
---@param vehicle TrainsetVehicle The vehicle.
---@param amount number? The amount, or `nil` for as much as it has.
---@param loadType string The load.
---@return number
function TrainsetEditor.getLoadAmount(vehicle, amount, loadType)
	local pantographs = loadType == Trainset.PANTOGRAPHS
	local own = vehicle.loadType and (vehicle.loadType:lower() == Trainset.PANTOGRAPHS) == pantographs and tonumber(vehicle.load) or 0
	amount = amount or own ~= 0 and own or nil
	if pantographs then
		return amount or 1
	end
	local most = _VehicleCatalog:getMaxLoad(vehicle)
	-- The simulator reads whole numbers.
	return math.min(amount or math.floor(most or 0), most or math.huge)
end

---Sets the load of the vehicles of the given places, see `TrainsetEditor.getLoadAmount()`. One which would have a load without a type,
---or does not take it, is left as it is.
---@param places integer[] The places.
---@param amount number? How much of it, 0 for no load, or `nil` for as much as each one has.
---@param loadType string? Its type, or `nil` for the one each one has.
---@return boolean changed Whether any has changed.
---@return string[] refusing The names of the vehicles which do not take it.
function TrainsetEditor:setLoad(places, amount, loadType)
	local refusing = {}
	for i, index in ipairs(places) do
		local vehicle = self:getTrainset().vehicles[index]
		local newType = loadType or vehicle.loadType
		if amount == 0 then
			Trainset.setLoad(vehicle, 0, "")
		elseif newType and _VehicleCatalog:takesLoad(vehicle, newType) == false then
			table.insert(refusing, vehicle.name)
		elseif newType then
			local newAmount = TrainsetEditor.getLoadAmount(vehicle, amount, newType:lower())
			if newAmount > 0 then
				Trainset.setLoad(vehicle, newAmount, newType)
			end
		end
	end
	return self:finishChange(), refusing
end

---Returns the given load as it is shown, e.g. `"piasek (sand)"`, or only its name in the simulator if it has no other one.
---@param load string The load.
---@return string
function TrainsetEditor.describeLoad(load)
	local name = TrainsetEditor.LOAD_NAMES[load:lower()]
	return name and string.format("%s (%s)", name, load) or load
end

---Returns the load of the given text, as it is shown (see `TrainsetEditor.describeLoad()`) or as it is named in the simulator: an empty text for
---no load, or `nil` if it cannot be the name of one.
---@param text string The text.
---@return string?
function TrainsetEditor.readLoad(text)
	text = _Utils.strTrim(text)
	if text == TrainsetEditor.NO_LOAD then
		return ""
	end
	local load = text:match("%(([^%s()]+)%)$") or text
	for name, description in pairs(TrainsetEditor.LOAD_NAMES) do
		if description == text then
			load = name
		end
	end
	return not load:find("%s") and load or nil
end

---Returns the loads to choose from for the given vehicles, as they are shown, with none among them: all of them for an empty text and for one of them,
---which is the first one then, and otherwise the ones with the text. Empty if the vehicles take none, or are not known.
---@param vehicles TrainsetVehicle[] The vehicles.
---@param text string The text entered.
---@return string[]
function TrainsetEditor.suggestLoads(vehicles, text)
	local loads = _VehicleCatalog:getCommonLoads(vehicles)
	if #loads == 0 then
		return {}
	end
	local all, found = {TrainsetEditor.NO_LOAD}, {}
	for i, load in ipairs(loads) do
		table.insert(all, TrainsetEditor.describeLoad(load))
	end
	if text ~= "" and not _Utils.isValueInTable(all, text) then
		for i, name in ipairs(all) do
			if name:find(text:lower(), 1, true) then
				table.insert(found, name)
			end
		end
		return found
	end
	if text ~= "" then
		table.insert(found, text)
	end
	for i, name in ipairs(all) do
		if name ~= text then
			table.insert(found, name)
		end
	end
	return found
end

---Returns how much load each of the given vehicles takes, or `nil` if they differ or it is not known.
---@param vehicles TrainsetVehicle[] The vehicles.
---@return number?
function TrainsetEditor.getCommonMaxLoad(vehicles)
	local most = nil
	for i, vehicle in ipairs(vehicles) do
		local own = _VehicleCatalog:getMaxLoad(vehicle)
		if not own or most and own ~= most then
			return nil
		end
		most = own
	end
	return most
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

---Returns what the given vehicle belongs to, as the table shows it: the ID of its group, in parentheses if the group has it as the rest of the cars,
---or nothing if the trainset has no groups.
---@param member TrainsetMember What it belongs to.
---@return string
function TrainsetEditor.describeMember(member)
	if member.group then
		local id = tostring(member.group.id)
		return member.rest and "(" .. id .. ")" or id
	elseif not member.hasGroups then
		return ""
	end
	return member.locomotive and "lokomotywa" or "—"
end

---Returns how many vehicles are given, and their length, mass and greatest speed, as far as they are known (see `VehicleCatalog:measure()`),
---e.g. `"10 poj., 237 m, 456 t, Vmax 125 km/h"`.
---@param vehicles TrainsetVehicle[] The vehicles.
---@return string
function TrainsetEditor.describeMeasure(vehicles)
	local parts = {string.format("%d poj.", #vehicles)}
	local measure = _VehicleCatalog:measure(vehicles)
	if #measure.unknown < #vehicles then
		table.insert(parts, string.format("%d m", math.floor(measure.length + 0.5)))
		table.insert(parts, string.format("%d t", math.floor(measure.mass / 1000 + 0.5)))
		if measure.maxSpeed then
			table.insert(parts, string.format("Vmax %d km/h", measure.maxSpeed))
		end
		if #measure.unknown > 0 then
			table.insert(parts, string.format("bez %d nieznanych", #measure.unknown))
		end
	end
	return table.concat(parts, ", ")
end

---Returns the cells of the row of the vehicle of the given place, and its tip: the vehicle as it is written, its length and mass, and what its
---coupling joins.
---@param index integer The place.
---@param members TrainsetMember[]? What the vehicles belong to (see `TrainsetEditor:getMembers()`), if it has been found already, e.g. for all of them.
---@return string[] cells
---@return string tip
function TrainsetEditor:getRow(index, members)
	local trainset = self:getTrainset()
	local vehicle = trainset.vehicles[index]
	local coupling = Trainset.getCoupling(vehicle)
	local offset = tonumber(vehicle.offset) or 0
	local last = index == #trainset.vehicles
	local member = (members or self:getMembers())[index]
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
		vehicle.loadType and vehicle.load .. " " .. (TrainsetEditor.LOAD_NAMES[vehicle.loadType:lower()] or vehicle.loadType) or "",
		TrainsetEditor.describeMember(member),
	}
	local lines = {Trainset.renderVehicle(vehicle)}
	local definition = _VehicleCatalog:getDefinition(vehicle)
	if definition then
		local loadMass = _VehicleCatalog:getLoadMass(vehicle)
		table.insert(lines, string.format("Długość: %.1f m, masa: %.1f t", definition.length, (definition.mass + loadMass) / 1000)
			.. (loadMass > 0 and string.format(", w tym ładunek: %.1f t", loadMass / 1000) or ""))
	end
	if offset ~= 0 and offset ~= -1 then
		table.insert(lines, string.format("Odstęp od poprzedniego pojazdu: %s m", vehicle.offset))
	end
	table.insert(lines, "Sprzęg z następnym: " .. (#parts > 0 and table.concat(parts, ", ") or "brak"))
	if member.rest then
		table.insert(lines, string.format("Obieg %s nie ma podanych pojazdów, więc należą do niego wszystkie wagony spoza innych grup.", tostring(assert(member.group).id)))
	end
	return cells, table.concat(lines, "\n")
end

---Returns whether the train of the given timetable changes its direction at each of its stations (see `TrainWays.getReversalStops()`), found once.
---@param number string The number of the timetable.
---@return table<integer, true>
function TrainsetEditor:getReversals(number)
	self.reversals[number] = self.reversals[number] or TimetableEditor.getReversals(number, _Utils.asTable(self.file.timetables)[number])
	return self.reversals[number]
end

---Returns what is wrong with the groups of cars of this trainset: the cars in no group or in two, a group without cars or with cars which do not stand
---next to each other, a locomotive in a group, a group naming a vehicle which is not there, and the groups standing in a wrong order (see `TimetableFile.checkGroupOrder()`);
---and the places of the vehicles with a wrong group. The cars of a trainset of no circulation may be in none.
---@return Message[] problems
---@return table<integer, true> places
function TrainsetEditor:checkGroups()
	local problems, places = {}, {}
	local own = self.place.circulation
	local members, vehicles = self:getMembers(), self:getTrainset().vehicles
	local ungrouped, counts, runs, order, driven = {}, {}, {}, {}, nil
	for i, member in ipairs(members) do
		local group = member.group
		if group and member.other then
			places[i] = true
			table.insert(problems, Message("trainset.twoGroups", {vehicle = vehicles[i].name, group = tostring(group.id), other = tostring(member.other.id)}))
		end
		if group and member.locomotive and not TimetableFile.isDisabled(group) then
			places[i] = true
			table.insert(problems, Message("trainset.locomotiveInGroup", {vehicle = vehicles[i].name, group = tostring(group.id)}))
		end
		if group then
			if not counts[group] then
				table.insert(order, group)
			end
			counts[group] = (counts[group] or 0) + 1
			if i == 1 or members[i - 1].group ~= group then
				runs[group] = (runs[group] or 0) + 1
			end
		elseif member.locomotive then
			-- How many groups stand before the locomotive.
			driven = driven or #order
		else
			table.insert(ungrouped, i)
		end
	end
	for i, group in ipairs(order) do
		if runs[group] > 1 then
			table.insert(problems, Message("trainset.groupSplit", {group = tostring(group.id)}))
		end
	end
	local groups = self:getGroups()
	-- A locomotive alone needs no groups, and the cars of a whole train are in none.
	if not own or not TimetableFile.getPart(own) then
		return problems, places
	end
	if #ungrouped > 0 then
		local names = {}
		for i, place in ipairs(ungrouped) do
			names[i] = vehicles[place].name
			places[place] = true
		end
		table.insert(problems, Message("trainset.noGroup", {vehicles = table.concat(names, ", ")}))
	end
	local known, enabled = {}, {}
	for i, name in ipairs(Trainset.getNames(self:getTrainset():render())) do
		known[name:lower()] = true
	end
	for i, group in ipairs(groups) do
		if not TimetableFile.isDisabled(group) then
			if not counts[group] then
				table.insert(problems, Message("trainset.groupEmpty", {group = tostring(group.id)}))
			end
			for j, name in ipairs(TimetableFile.isNameList(group.vehicles) and group.vehicles or {}) do
				if not known[name:lower()] then
					table.insert(problems, Message("circulations.problem", {circulation = tostring(group.id), problem = Message("circulations.vehicleNotInTrainset", {vehicle = name})}))
				end
			end
		end
	end
	-- The order of the groups from the locomotive, if it stands at an end of them.
	for i = 1, #order do
		local group = driven == 0 and order[i] or order[#order + 1 - i]
		if not TimetableFile.isDisabled(group) then
			table.insert(enabled, group)
		end
	end
	local locomotive = TimetableFile.getPart(own) == "locomotive" and own or TimetableEditor.getStartGroup(self.file, own)[1]
	if locomotive and #enabled > 1 and (driven == 0 or driven == #order) and TimetableFile.getPart(locomotive) == "locomotive" then
		local number = _Utils.asTable(locomotive.timetables)[1]
		_Utils.tableAddInplace(problems, TimetableFile.checkGroupOrder(self.file, locomotive, enabled, function(index) return self:getReversals(number)[index] == true end))
	end
	return problems, places
end

---Returns the places where this trainset overlaps other ones (see `TimetableFile.getPlaceProblem()`), if it is put on the tracks at all.
---@return Message[]
function TrainsetEditor:checkPlace()
	local problems = {}
	local placed = TimetableFile.getPlacedTrainsets(self.file)
	local own = nil
	for i, other in ipairs(placed) do
		if other.circulation == self.place.circulation and other.index == self.place.index then
			own = other
		end
	end
	for i, other in ipairs(placed) do
		local problem = own and other ~= own and TimetableFile.getPlaceProblem(own.trainset, other, _VehicleCatalog)
		if problem then
			table.insert(problems, problem)
		end
	end
	return problems
end

---Returns what is wrong with the trainset: the names given twice, no driver or several of them, the vehicles not coupled, the ones the simulator
---does not have, and another trainset in its place; and the places of
---the vehicles with a name given twice, and of the ones with a wrong group (see `TrainsetEditor:checkGroups()`). The trainsets of no circulation may have no driver, e.g. of cars standing on a track.
---@return Message[] problems
---@return table<integer, true> places
---@return table<integer, true> groupPlaces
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
	_Utils.tableAddInplace(problems, self:getTrainset():check(needsDriver))
	local unknown = _VehicleCatalog:measure(self:getTrainset().vehicles).unknown
	if _VehicleCatalog:isAvailable() and #unknown > 0 then
		table.insert(problems, Message("trainset.unknownVehicles", {vehicles = table.concat(unknown, ", ")}))
	end
	_Utils.tableAddInplace(problems, self:checkPlace())
	local groupProblems, groupPlaces = self:checkGroups()
	_Utils.tableAddInplace(problems, groupProblems)
	return problems, places, groupPlaces
end

return TrainsetEditor
