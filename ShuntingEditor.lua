local Message = require("lua.core.Message")
local TimetableFile = require("lua.core.TimetableFile")

---What the tab "Manewry" of the editor of the timetables (see `UIShuntingTab`) does with the shunting programs of the file of the timetables
---(`"shunting"`, see `TimetableFile`), without the window, so that it can be tested: adding, renaming and removing the programs and their tasks,
---the lines of their table, the suggestions and their problems.
local ShuntingEditor = {}

---The columns of the table of the programs: their titles and widths in units, the last one taking the rest.
ShuntingEditor.PROGRAM_COLUMNS = {
	{title = "ID", width = 7},
	{title = "Lokomotywa", width = 8},
	{title = "Tor domowy", width = 7},
	{title = "Zadań"},
}

---The columns of the tasks of a program: their titles, widths in units and tips, the buttons after them.
ShuntingEditor.TASK_COLUMNS = {
	{title = "Przy", width = 4, tip = "Czy zadanie ma godzinę, czy jest związane z pociągiem: zabiera wagony z jego toru po przyjeździe albo formuje jego skład przed odjazdem."},
	{title = "Start", width = 6, tip = "Najwcześniejsza godzina rozpoczęcia, np. 09:45, z +N: N dni po pierwszym zadaniu,\nalbo numer pociągu. Zadanie zaczyna się po poprzednim, gdy lokomotywa stoi na torze domowym;\nspóźnione zaczyna się od razu."},
	{title = "Z toru", width = 8, tip = "Tor, na którym stoją wagony."},
	{title = "Na tor", width = 8, tip = "Tor, na który lokomotywa przestawia wagony."},
	{title = "Wagony", width = 5, tip = "Towarowe (sprzęg 3) albo osobowe (z przewodem hamulcowym i ogrzewaniem)."},
	{title = "Ile", width = 3, tip = "Ile wagonów wziąć, licząc od lokomotywy, z tej strony toru, z której do nich dojedzie. Domyślnie wszystkie.\n„z” - do zapełnienia: tyle, ile zmieści się na torze docelowym razem z lokomotywą."},
	{title = "Sprz.", width = 3, tip = "Czy sprzęgać przywiezione wagony z wagonami stojącymi na torze docelowym.\nBez zaznaczenia lokomotywa tylko podjeżdża i odstawia je obok."},
	{title = "Kaw.", width = 3, tip = "Czy wolno przestawiać wagony kawałkami, gdy z lokomotywą nie mieszczą się na żadnym torze wyciągowym.\nKawałki są sprzęgane ze sobą na torze docelowym."},
}

---What the second line of a task tied to a train says: after the arrival of the train or before its departure, and what its locomotive does.
ShuntingEditor.AT_TEXTS = {arrival = "po przyjeździe", departure = "przed odjazdem"}
ShuntingEditor.TRAIN_LOCOMOTIVE_TEXTS = {stays = "lok. pociągu zostaje", leaves = "lok. pociągu odjeżdża"}
---What stands in the field of the track of the train of a task tied to it, which is not given.
ShuntingEditor.TRAIN_TRACK_TEXT = "tor pociągu"

---Returns the shunting programs of the given file, the list made if there is none.
---@param file table The data of the file.
---@return table[]
function ShuntingEditor.getPrograms(file)
	file.shunting = _Utils.asTable(file.shunting)
	return file.shunting
end

---Drops the list of the shunting programs of the given file if it is empty, so that the file has no `"shunting"` then.
---@param file table The data of the file.
function ShuntingEditor.dropEmpty(file)
	if type(file.shunting) == "table" and #file.shunting == 0 then
		file.shunting = nil
	end
end

---Returns the shunting program of the given file with the given ID, and its index, or `nil` if there is none.
---@param file table The data of the file.
---@param id string? The ID.
---@return table?, integer?
function ShuntingEditor.findProgram(file, id)
	for i, program in ipairs(_Utils.asTable(file.shunting)) do
		if tostring(program.id) == id then
			return program, i
		end
	end
	return nil
end

---Adds a new shunting program, with no tasks, the given locomotive and the home track, and returns its ID: `MANEWRY`, or with a number if
---that is taken.
---@param file table The data of the file.
---@param locomotive string? The name of the locomotive in the scenery.
---@return string
function ShuntingEditor.addProgram(file, locomotive)
	local id, n = "MANEWRY", 1
	while ShuntingEditor.findProgram(file, id) do
		n = n + 1
		id = "MANEWRY-" .. n
	end
	table.insert(ShuntingEditor.getPrograms(file), {id = id, locomotive = locomotive or "", home = "", tasks = {}})
	return id
end

---Removes the shunting program with the given ID.
---@param file table The data of the file.
---@param id string The ID.
function ShuntingEditor.removeProgram(file, id)
	local program, index = ShuntingEditor.findProgram(file, id)
	if program then
		table.remove(file.shunting, index)
		ShuntingEditor.dropEmpty(file)
	end
end

---Gives the shunting program with the given ID the new one. Returns why it cannot be done, or `nil`.
---@param file table The data of the file.
---@param id string The ID.
---@param newID string The new ID.
---@return string?
function ShuntingEditor.renameProgram(file, id, newID)
	newID = _Utils.strTrim(newID)
	if newID == id then
		return nil
	elseif newID == "" then
		return "ID programu manewrów nie może być puste."
	elseif ShuntingEditor.findProgram(file, newID) then
		return string.format("Program manewrów %s już istnieje.", newID)
	end
	assert(ShuntingEditor.findProgram(file, id)).id = newID
	return nil
end

---Adds a task at the end of the given program: from the track the task before it takes the cars to, starting when that one does, or at 08:00.
---@param program table The program.
function ShuntingEditor.addTask(program)
	program.tasks = _Utils.asTable(program.tasks)
	local last = program.tasks[#program.tasks]
	table.insert(program.tasks, {start = last and last.start or "08:00", from = last and last.to or "", to = ""})
end

---Ties the given task to a train, or gives it a start again (see `TimetableFile.isTrainTask()`): a task tied to a train is done after its arrival
---at first, taking the cars from its track, so it has no `"from"`; one with a start has both tracks again.
---@param task table The task.
---@param tied boolean Whether it is tied to a train.
function ShuntingEditor.setTrainTask(task, tied)
	if tied == TimetableFile.isTrainTask(task) then
		return
	end
	if tied then
		task.start, task.train, task.at, task.from = nil, "", "arrival", nil
		task.to = task.to or ""
	else
		task.train, task.at, task.minutes, task.trainLocomotive = nil, nil, nil, nil
		task.start, task.from, task.to = "08:00", task.from or "", task.to or ""
	end
end

---Sets whether the given task tied to a train is done after its arrival, taking the cars from its track, or before its departure, bringing them
---to it: the track of the train is not given (see `TimetableFile`), and what its locomotive does is only for an arrival.
---@param task table The task.
---@param at "arrival"|"departure" Which.
function ShuntingEditor.setAt(task, at)
	task.at = at
	if at == "arrival" then
		task.from, task.to = nil, task.to or task.from or ""
	else
		task.to, task.from, task.trainLocomotive = nil, task.from or task.to or "", nil
	end
end

---Sets the minutes of the given task tied to a train, after its arrival or before its departure, from the number entered: none for an empty text.
---@param task table The task.
---@param text string The text entered.
function ShuntingEditor.setMinutes(task, text)
	local minutes = tonumber(_Utils.strTrim(text))
	task.minutes = (minutes and minutes > 0) and minutes or nil
end

---Sets whether the locomotive of the train of the given task leaves its cars after its arrival, the task waiting for it, or stays, the default,
---which has no `"trainLocomotive"`.
---@param task table The task.
---@param leaves boolean Whether it leaves.
function ShuntingEditor.setTrainLocomotiveLeaves(task, leaves)
	task.trainLocomotive = leaves and "leaves" or nil
end

---Returns whether the given task takes the cars from the track of its train, or brings them there (`"from"`, `"to"`), so that the field
---of that track is not shown.
---@param task table The task.
---@param field "from"|"to" The field.
---@return boolean
function ShuntingEditor.isTrainTrack(task, field)
	return TimetableFile.isTrainTask(task) and (field == "from") == (task.at == "arrival")
end

---Returns the numbers of the timetables of the given file, as a set for suggestions.
---@param file table The data of the file.
---@return table<string, true>
function ShuntingEditor.getTrains(file)
	local numbers = {}
	for number, _ in pairs(type(file.timetables) == "table" and file.timetables or {}) do
		numbers[tostring(number)] = true
	end
	return numbers
end

---Moves the task of the given program at the given index by the given number of places. Returns whether it has been moved.
---@param program table The program.
---@param index integer The index of the task.
---@param delta integer By how many places: -1 up, 1 down.
---@return boolean
function ShuntingEditor.moveTask(program, index, delta)
	local tasks = _Utils.asTable(program.tasks)
	local other = index + delta
	if not tasks[index] or not tasks[other] then
		return false
	end
	tasks[index], tasks[other] = tasks[other], tasks[index]
	return true
end

---Sets a field of the given task to the text entered, trimmed: the start, the train, or a track. The kind of the cars is set by `setCars()`.
---@param task table The task.
---@param field "start"|"train"|"from"|"to" The field.
---@param text string The text.
function ShuntingEditor.setTaskField(task, field, text)
	task[field] = _Utils.strTrim(text)
end

---What is entered for a task which takes as many cars as fit on the target track (`TimetableFile.SHUNTING_FILL`).
ShuntingEditor.FILL_TEXT = "z"

---Sets how many cars the given task takes, from the number entered, as many as fit for `FILL_TEXT`, or all of them for an empty text or one
---which is not a positive number.
---@param task table The task.
---@param text string The text entered.
function ShuntingEditor.setCount(task, text)
	text = _Utils.strTrim(text)
	if text:lower() == ShuntingEditor.FILL_TEXT then
		task.count = TimetableFile.SHUNTING_FILL
		return
	end
	local count = tonumber(text)
	task.count = (count and count >= 1 and count % 1 == 0) and count or nil
end

---Returns the text of the number of the cars of the given task, as entered (see `setCount()`): empty for all of them.
---@param task table The task.
---@return string
function ShuntingEditor.getCountText(task)
	if task.count == TimetableFile.SHUNTING_FILL then
		return ShuntingEditor.FILL_TEXT
	end
	return task.count and tostring(task.count) or ""
end

---Sets whether the given task may take the cars in pieces: not, the default, has no `"pieces"`.
---@param task table The task.
---@param pieces boolean Whether it may.
function ShuntingEditor.setPieces(task, pieces)
	task.pieces = pieces or nil
end

---Sets whether the given task couples the cars to the ones on the target track: coupling, the default, has no `"couple"`.
---@param task table The task.
---@param couple boolean Whether it couples them.
function ShuntingEditor.setCouple(task, couple)
	if couple then
		task.couple = nil
	else
		task.couple = false
	end
end

---Sets the kind of the cars of the given task: freight ones, the default, have no `"cars"`.
---@param task table The task.
---@param passenger boolean Whether they are passenger cars.
function ShuntingEditor.setCars(task, passenger)
	task.cars = passenger and "o" or nil
end

---Returns whether the cars of the given task are passenger cars.
---@param task table The task.
---@return boolean
function ShuntingEditor.isPassenger(task)
	return TimetableFile.SHUNTING_CARS[task.cars] == true
end

---Returns the names of the vehicles of the trainsets of no circulation of the given file, the locomotives of the programs most likely,
---as a set for suggestions.
---@param file table The data of the file.
---@return table<string, true>
function ShuntingEditor.getLocomotives(file)
	local names = {}
	for i, trainset in ipairs(_Utils.asTable(file.trainsets)) do
		if type(trainset) == "string" then
			for name in trainset:gmatch("node%s+%S+%s+%S+%s+(%S+)%s+dynamic") do
				names[name] = true
			end
		end
	end
	return names
end

---Returns the tracks which have a shunting target, as a set for suggestions.
---@param mapIndex MapIndex? The index of the map.
---@return table<string, true>
function ShuntingEditor.getShuntingTracks(mapIndex)
	local tracks = {}
	for trackID, _ in pairs(mapIndex and mapIndex.shuntingSchematics or {}) do
		tracks[trackID] = true
	end
	return tracks
end

---Returns what is wrong with the programs of the given file (see `TimetableFile.checkShunting()`), with the trains of their tasks among the timetables
---of the file, and with the tracks checked on the map, and the trains stopping at the station of the home track, if its index is given.
---@param file table The data of the file.
---@param mapIndex MapIndex? The index of the map.
---@return Message[]
function ShuntingEditor.checkFile(file, mapIndex)
	local problems = {}
	local getSchematic = mapIndex and function(trackID) return mapIndex:getShuntingSchematicForTrack(trackID) end or nil
	local getStation = mapIndex and function(trackID) return mapIndex:getStationForTrack(trackID) end or nil
	local timetables = type(file.timetables) == "table" and file.timetables or {}
	TimetableFile.checkShunting(_Utils.asTable(file.shunting), getSchematic, problems, timetables, getStation)
	return problems
end

---Returns what is wrong with the given program, see `checkFile()`.
---@param file table The data of the file.
---@param program table The program.
---@param mapIndex MapIndex? The index of the map.
---@param found Message[]? The problems of all the programs of the file, if they have been found already.
---@return Message[]
function ShuntingEditor.getProblems(file, program, mapIndex, found)
	local id = tostring(program.id)
	local own = {}
	for i, problem in ipairs(found or ShuntingEditor.checkFile(file, mapIndex)) do
		if problem.values.program == id then
			table.insert(own, problem)
		end
	end
	return own
end

---Returns the hint about the tracks of the tasks of the given program which have no length given in the editor, so that the server takes
---the length of their isolated circuits, which may be longer, if the simulator tells it, or takes the cars to fit; or `nil` if there are none.
---@param program table The program.
---@param mapIndex MapIndex? The index of the map.
---@return string?
function ShuntingEditor.getLengthHint(program, mapIndex)
	if not mapIndex then
		return nil
	end
	local missing, seen = {}, {}
	for i, task in ipairs(_Utils.asTable(program.tasks)) do
		task = _Utils.asTable(task)
		for k, field in ipairs({"from", "to"}) do
			local trackID = task[field]
			if type(trackID) == "string" and trackID ~= "" and not seen[trackID] and not mapIndex.trackLengths[trackID] then
				seen[trackID] = true
				table.insert(missing, trackID)
			end
		end
	end
	if #missing == 0 then
		return nil
	end
	return "Tory bez długości w edytorze: " .. table.concat(missing, ", ") .. "\nSerwer weźmie długość ich obwodów z symulatora. Może być ona dłuższa niż faktyczna długość użyteczna."
end

---Returns the lines of the table of the programs: the ID, the locomotive, the home track and the number of the tasks, red with a problem.
---@param file table The data of the file.
---@param mapIndex MapIndex? The index of the map.
---@return {text: string, cells: string[], id: string, color: number[]?}[]
function ShuntingEditor.getLines(file, mapIndex)
	local lines = {}
	local found = ShuntingEditor.checkFile(file, mapIndex)
	for i, program in ipairs(_Utils.asTable(file.shunting)) do
		local id = tostring(program.id)
		local cells = {id, tostring(program.locomotive or ""), tostring(program.home or ""), tostring(#_Utils.asTable(program.tasks))}
		local problem = #ShuntingEditor.getProblems(file, program, mapIndex, found) > 0
		table.insert(lines, {text = table.concat(cells, " | "), cells = cells, id = id, color = problem and {1, 0.4, 0.4} or nil})
	end
	return lines
end

---Returns the texts of the given problems, in Polish, one in a line.
---@param problems Message[] The problems.
---@return string
function ShuntingEditor.formatProblems(problems)
	local texts = {}
	for i, problem in ipairs(problems) do
		texts[i] = Message.toText(problem, "pl")
	end
	return table.concat(texts, "\n")
end

return ShuntingEditor
