-- The editor of a trainset (`TrainsetEditor`, `UITrainsetEditor`): the changes of its vehicles and what follows from them elsewhere in the file,
-- undoing them, the vehicles from the clipboard, the problems, and the window with several vehicles selected.
local T = dofile("tests/helper.lua")
local TrainsetEditor = require("TrainsetEditor")
local Trainset = require("lua.core.Trainset")
local Message = require("lua.core.Message")
local TextInput = require("gui.TextInput")

---Returns the text of a vehicle.
local function node(name, coupling, driver)
	return string.format("node -1 0 %s dynamic pkp\\x skin type 0 %s %s 0 enddynamic", name, driver or "nobody", coupling)
end

---Returns the text of the trainset of the given vehicles.
local function trainset(...)
	return "trainset x t1 0 0 " .. table.concat({...}, " ") .. " endtrainset"
end

---Returns the names of the vehicles of the given text with their couplings.
local function short(text)
	local parts = {}
	for i, vehicle in ipairs(assert(Trainset.parse(text)).vehicles) do
		parts[i] = vehicle.name .. " " .. vehicle.coupling
	end
	return table.concat(parts, " ")
end

---Returns the data of a file: a locomotive with two groups of cars, a shunting locomotive, and its program.
local function file()
	return {
		timetables = {},
		circulations = {
			{id = "L", part = "locomotive", start = {track = "A_1", trainset = trainset(node("L", 3, "headdriver"), node("A", 115), node("B", 99), node("C", 0))}, timetables = {"R1"}},
			{id = "W1", part = "cars", start = {track = "A_1"}, vehicles = {"a", "B"}, timetables = {"R1"}},
			{id = "W2", part = "cars", start = {track = "A_1"}, vehicles = {"C"}, timetables = {"R1"}},
			{id = "W3", part = "cars", start = {track = "A_2"}, vehicles = {"A"}, timetables = {"R1"}},
		},
		trainsets = {(trainset(node("SM42", 0, "headdriver")):gsub("t1", "t2"))},
		shunting = {{id = "S", locomotive = "sm42", tasks = {}}},
	}
end

T.test("a vehicle renamed is renamed in the groups of its trainset and in the shunting programs, and all of it is undone", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(edited:isReadable() and edited:getTitle() == "Obieg L")
	assert(edited:rename(2, "A2") == nil)
	assert(short(data.circulations[1].start.trainset) == "L 3 A2 115 B 99 C 0")
	assert(table.concat(data.circulations[2].vehicles, ",") == "A2,B" and data.circulations[4].vehicles[1] == "A", "only the groups starting with it")
	assert(assert(edited:rename(2, "sm42")):find("w składzie nr 1 z listy") and assert(edited:rename(2, "b")):find("zajęta") and edited:rename(2, " ") ~= nil)
	assert(#edited.history == 1)
	assert(edited:undo() and not edited:undo())
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 0" and data.circulations[2].vehicles[1] == "a")
	edited = TrainsetEditor(data, {index = 1})
	assert(edited:rename(1, "SM42-2") == nil and data.shunting[1].locomotive == "SM42-2" and edited:getTitle() == "Skład nr 1 z listy")
	edited:undo()
	assert(data.shunting[1].locomotive == "sm42")
end)

T.test("the vehicles removed leave their groups, and one stays at least", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local names, groups = edited:remove({3, 4})
	assert(table.concat(assert(names), ",") == "B,C" and table.concat(assert(groups), ",") == "W1,W2")
	assert(#data.circulations[2].vehicles == 1 and data.circulations[3].vehicles == nil and short(data.circulations[1].start.trainset) == "L 3 A 0")
	assert(not edited:remove({1, 2}) and #edited.history == 1)
	edited:undo()
	assert(#data.circulations[2].vehicles == 2 and data.circulations[3].vehicles[1] == "C")
end)

T.test("the vehicles from the clipboard get free names, and no second driver", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local pasted = assert(edited:paste("# from the starter\r\n" .. trainset(node("SM42", 3, "headdriver"), node("A", 3), node("D", 0)):gsub(" node", "\r\n  node"), 4))
	assert(#pasted.renamed == 2 and pasted.renamed[1].new == "SM42_2" and pasted.renamed[2].new == "A_2" and pasted.withoutDriver[1] == "SM42_2")
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 3 SM42_2 3 A_2 3 D 0", short(data.circulations[1].start.trainset))
	assert(not edited:paste("ttd A R1", 0) and not edited:paste("trainset x t1 0 0 endtrainset", 0) and #edited.history == 1)
end)

T.test("the vehicles are duplicated under free names, without drivers, in the groups naming them", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local copies = edited:duplicate({2, 3})
	assert(#copies == 2 and short(data.circulations[1].start.trainset) == "L 3 A 115 B 115 A_2 115 B_2 99 C 0", short(data.circulations[1].start.trainset))
	assert(table.concat(data.circulations[2].vehicles, ",") == "A,B,A_2,B_2" and table.concat(data.circulations[3].vehicles, ",") == "C")
	-- The last vehicle is coupled to its copy as it has been to the one before it, and the locomotive has no driver twice.
	edited:duplicate({6})
	edited:duplicate({1})
	assert(short(data.circulations[1].start.trainset) == "L 3 L_2 3 A 115 B 115 A_2 115 B_2 99 C 99 C_2 0", short(data.circulations[1].start.trainset))
	assert(#edited:getTrainset():getDriven() == 1 and edited:getTrainset():getDriven()[1] == 1 and table.concat(data.circulations[3].vehicles, ",") == "C,C_2")
	assert(edited:undo() and edited:undo() and edited:undo() and #data.circulations[2].vehicles == 2 and data.circulations[3].vehicles[1] == "C")
	-- The copies of copies are numbered on, one by one and together with the vehicle itself.
	edited:duplicate({2})
	edited:duplicate({3})
	edited:duplicate({3, 4})
	assert(table.concat(data.circulations[2].vehicles, ",") == "A,A_2,A_3,A_4,A_5,B", table.concat(data.circulations[2].vehicles, ","))
	assert(edited:undo() and edited:undo() and edited:undo())
	-- A group having the rest of the cars stays so.
	data.circulations[3].vehicles = nil
	edited:duplicate({4})
	assert(data.circulations[3].vehicles == nil and edited:getMembers()[5].group == data.circulations[3])
end)

T.test("a part of a trainset becomes a new one in the list, leaving the groups, and all of it is undone", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local index, groups = edited:split({3, 4})
	assert(index == 2 and table.concat(assert(groups), ",") == "W1,W2" and short(data.circulations[1].start.trainset) == "L 3 A 0")
	local part = assert(Trainset.parse(data.trainsets[2]))
	assert(part.vehicles[1].name == "B" and part.vehicles[2].name == "C" and part.vehicles[1].coupling == "99" and part.track == "t1")
	assert(#data.circulations[2].vehicles == 1 and data.circulations[3].vehicles == nil)
	assert(edited:undo() and #data.trainsets == 1 and #data.circulations[2].vehicles == 2 and short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 0")
	assert(not edited:split({1, 2, 3, 4}) and #edited.history == 0 and #data.trainsets == 1)
	-- The first one in the list, standing without a driver; and one of the list itself.
	data.trainsets = nil
	data.circulations[1].start.trainset = data.circulations[1].start.trainset:gsub("t1 0 0", "t1 0 40")
	edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(edited:split({2}) == 1 and assert(Trainset.parse(data.trainsets[1])).velocity == "0" and assert(Trainset.parse(data.circulations[1].start.trainset)).velocity == "40")
	assert(edited:undo() and data.trainsets == nil)
	data.trainsets = {trainset(node("X", 3), node("Y", 3))}
	edited = TrainsetEditor(data, {index = 1})
	assert(edited:split({2}) == 2 and #data.trainsets == 2 and edited:undo() and #data.trainsets == 1 and short(data.trainsets[1]) == "X 3 Y 3")
end)

T.test("the vehicles copied are read again as a trainset, the whole one without any given", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(short(edited:copy({2, 3})) == "A 115 B 115" and short(edited:copy({})) == "L 3 A 115 B 99 C 0" and #edited.history == 0)
	local other = TrainsetEditor(data, {index = 1})
	local pasted = assert(other:paste(edited:copy({2, 3}), 1))
	assert(#pasted.renamed == 2 and short(data.trainsets[1]) == "SM42 3 A_2 115 B_2 0", short(data.trainsets[1]))
end)

T.test("the names given twice are told and given free ones, a group keeping the first vehicle of the name", function()
	local data = file()
	data.circulations[1].start.trainset = trainset(node("L", 3, "headdriver"), node("A", 3), node("a", 3), node("SM42", 0, "reardriver"))
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	table.remove(data.circulations, 3)
	data.circulations[2].vehicles = {"a"}
	local problems, places = edited:check()
	assert(#problems == 3 and places[3] and places[4] and not places[2], Message.toText(problems[1], "pl"))
	local renamed = edited:fixNames()
	assert(#renamed == 2 and renamed[1].new == "a_2" and renamed[2].new == "SM42_2" and data.circulations[2].vehicles[1] == "a" and data.shunting[1].locomotive == "sm42")
	local left = edited:check()
	assert(#left == 2 and left[2].key == "trainset.noGroup" and #edited.history == 1, "several drivers, and the second one of the name is in no group now")
	-- The cars standing without a locomotive need no driver.
	data.trainsets[2] = trainset(node("X", 3), node("Y", 3)):gsub("t1", "t3")
	assert(#TrainsetEditor(data, {index = 2}):check() == 0)
	data.trainsets[3] = "trainset x t1 0 0 node -1 0 a dynamic b endtrainset"
	assert(not TrainsetEditor(data, {index = 3}):isReadable())
end)

---Returns the names of the vehicles of the given circulation, or `-`.
local function names(circulation)
	return circulation.vehicles and table.concat(circulation.vehicles, ",") or "-"
end

---Returns the groups of the vehicles of the trainset edited, as the table shows them.
local function groups(edited)
	local texts = {}
	for i = 1, #edited:getTrainset().vehicles do
		texts[i] = edited:getRow(i)[9]
	end
	return table.concat(texts, " ")
end

---Returns the texts of the problems of the trainset edited, one in a line.
local function problemsOf(edited)
	local lines = {}
	for i, problem in ipairs((edited:check())) do
		lines[i] = Message.toText(problem, "pl")
	end
	return table.concat(lines, "\n")
end

---Makes `_VehicleCatalog` know the vehicles of the tests, `x` in the folder `pkp\\x`, each 20 m long and of 40 t, until the function returned is called.
local function knowVehicles()
	local loadFile, fileExists = _Utils.loadFile, _Utils.fileExists
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.fileExists = function() return true end
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadFile = function(path)
		return path == "sim/data/load_weights.txt" and "{ }" or path == "sim/dynamic/pkp/x/type.fiz"
			and "Param. M=40000 Vmax=120\nDimensions: L=20\nLoad: MaxLoad=50 LoadQ=tonns LoadAccepted=coal" or loadFile(path)
	end
	_VehicleCatalog:init("sim/")
	return function() _Utils.loadFile, _Utils.fileExists, _VehicleCatalog = loadFile, fileExists, require("lua.core.VehicleCatalog")() end
end

T.test("the length and the mass are told if the simulator is known, a part is put behind the trainset, and one in its way is told", function()
	local data = file()
	assert(TrainsetEditor.describeMeasure(assert(Trainset.parse(data.trainsets[1])).vehicles) == "1 poj.")
	local forget = knowVehicles()
	data.circulations[1].start.trainset = data.circulations[1].start.trainset:gsub("t1 0 0", "t1 200 0")
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(edited:setLoad({4}, 30, "coal"))
	local vehicles = edited:getTrainset().vehicles
	assert(TrainsetEditor.describeMeasure(vehicles) == "4 poj., 80 m, 190 t, Vmax 120 km/h", TrainsetEditor.describeMeasure(vehicles))
	assert(select(2, edited:getRow(4)):find("\nDługość: 20.0 m, masa: 70.0 t, w tym ładunek: 30.0 t\n", 1, true), select(2, edited:getRow(4)))
	-- The two vehicles left stand from 160 to 200.
	local index, _, placed = edited:split({3, 4})
	assert(index == 2 and placed and assert(Trainset.parse(data.trainsets[index])).offset == "150.0", data.trainsets[index])
	assert(not problemsOf(edited):find("nachodzi"), problemsOf(edited))
	data.trainsets[index] = assert(data.trainsets[index]):gsub("150%.0", "170")
	assert(problemsOf(edited):find("nachodzi na pojazdy w składzie nr 2 z listy, zmień jego tor albo odległość", 1, true)
		and problemsOf(TrainsetEditor(data, {index = index})):find("nachodzi na pojazdy w składzie obiegu L", 1, true), problemsOf(edited))
	-- A disabled circulation is not put on the tracks.
	data.circulations[1].disabled = true
	assert(not problemsOf(edited):find("nachodzi"))
	edited:getTrainset().vehicles[2].type = "none"
	assert(problemsOf(edited):find("w folderze symulatora nie ma pojazdów: A", 1, true) and TrainsetEditor.describeMeasure(edited:getTrainset().vehicles):find("20 m, 40 t, Vmax 120 km/h, bez 1 nieznanych"))
	forget()
end)

---Makes `_VehicleCatalog` know a locomotive, a coach and a wagon, each of the type of its name, until the function returned is called.
local function knowKinds()
	local loadFile, fileExists = _Utils.loadFile, _Utils.fileExists
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.fileExists = function() return true end
	local definitions = {
		loco = "Param. M=80000\nDimensions: L=16\nLoad: MaxLoad=52 LoadQ=pieces LoadAccepted=pantstate\nBuffCoupl. AllowedFlag=99",
		coach = "Param. M=40000\nDimensions: L=24\nLoad: MaxLoad=80 LoadQ=pieces LoadAccepted=passengers\nBuffCoupl. AllowedFlag=115",
		wagon = "Param. M=20000\nDimensions: L=14\nLoad: MaxLoad=58 LoadQ=tonns LoadAccepted=coal,sand,odd_load",
	}
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadFile = function(path)
		return path == "sim/data/load_weights.txt" and "{ }" or definitions[path:match("^sim/dynamic/pkp/x/(%a+)%.fiz$")] or loadFile(path)
	end
	_VehicleCatalog:init("sim/")
	return function() _Utils.loadFile, _Utils.fileExists, _VehicleCatalog = loadFile, fileExists, require("lua.core.VehicleCatalog")() end
end

---Returns the text of a vehicle of a kind of `knowKinds()`, whose name begins with the first letter of the kind.
local function known(name, coupling, driver)
	local kinds = {L = "loco", C = "coach", W = "wagon"}
	return (node(name, coupling, driver):gsub("type", kinds[name:sub(1, 1)]))
end

T.test("the vehicles are coupled only by what both of them have, the ones which meet by all of it", function()
	local forget = knowKinds()
	local data = file()
	data.circulations = {{id = "P", start = {track = "A_1", trainset = trainset(known("L", 99, "headdriver"), known("C1", 115), known("C2", 0))}, timetables = {"R1"}}}
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local function text() return short(data.circulations[1].start.trainset) end
	assert(edited:setCoupling({1, 2}, 3) and text() == "L 3 C1 3 C2 0" and edited:setCoupling({1, 2}, 115) and text() == "L 99 C1 115 C2 0", text())
	assert(edited:canCouple({1}, 64) and not edited:canCouple({1}, 16) and edited:canCouple({1, 2}, 16) and not edited:canCouple({3}, 1) and edited:canCouple({1}, 128))
	assert(not edited:setCouplingBit({1, 2}, 4, true) and edited:setCouplingBit({1, 2}, 16, false) and edited:setCouplingBit({1, 2}, 16, true) and text() == "L 99 C1 115 C2 0")
	assert(edited:setCoupling({1, 2}, 0) and edited:setFullCoupling({1, 2, 3}) and text() == "L 99 C1 115 C2 0")
	-- The ones pasted get all they can have on both sides.
	assert(edited:paste("trainset x t 0 0 " .. known("W1", 0) .. " endtrainset", 2) and text() == "L 99 C1 3 W1 3 C2 0", text())
	assert(edited:remove({3}) and text() == "L 99 C1 115 C2 0" and problemsOf(edited) == "", problemsOf(edited))
	-- One written before which is too much is told.
	data.circulations[1].start.trainset = trainset(known("L", 115, "headdriver"), known("C1", 115), known("C2", 0))
	assert(problemsOf(TrainsetEditor(data, {circulation = data.circulations[1]})) == "sprzęg 115 między L a C1 jest niedozwolony, te pojazdy można połączyć najwyżej sprzęgiem 99")
	forget()
end)

T.test("the loads the vehicles take are suggested with their names, an empty one is filled, and the ones it does not take are refused", function()
	local forget = knowKinds()
	local data = file()
	data.circulations = {}
	data.trainsets = {trainset(known("W1", 3), known("W2", 3), known("C1", 0))}
	local edited = TrainsetEditor(data, {index = 1})
	local vehicles = edited:getTrainset().vehicles
	local wagons = {vehicles[1], vehicles[2]}
	assert(table.concat(TrainsetEditor.suggestLoads(wagons, ""), "|") == "bez ładunku|węgiel (coal)|piasek (sand)|odd_load")
	assert(table.concat(TrainsetEditor.suggestLoads(wagons, "piasek (sand)"), "|") == "piasek (sand)|bez ładunku|węgiel (coal)|odd_load")
	assert(table.concat(TrainsetEditor.suggestLoads(wagons, "SAND"), "|") == "piasek (sand)" and #TrainsetEditor.suggestLoads(vehicles, "") == 0)
	assert(TrainsetEditor.readLoad("piasek (sand)") == "sand" and TrainsetEditor.readLoad("piasek") == "sand" and TrainsetEditor.readLoad("odd_load") == "odd_load")
	assert(TrainsetEditor.readLoad("bez ładunku") == "" and TrainsetEditor.readLoad(" ") == "" and TrainsetEditor.readLoad("what is it") == nil)
	local changed, refusing = edited:setLoad({1, 2, 3}, nil, "coal")
	assert(changed and table.concat(refusing, ",") == "C1" and vehicles[1].load == "58" and not vehicles[3].loadType)
	assert(edited:setLoad({1}, 90, nil) == false and edited:setLoad({1}, 20, nil) and edited:setLoad({1, 2}, nil, "sand") and vehicles[1].load == "20" and vehicles[2].load == "58")
	assert(edited:setLoad({1}, 0, nil) and not vehicles[1].loadType and problemsOf(edited) == "", problemsOf(edited))
	-- The settings may change how much it takes.
	assert(edited:setParameters({1}, "BP.L70") and edited:setLoad({1}, nil, "coal") and vehicles[1].load == "70")
	data.trainsets[1] = data.trainsets[1]:gsub("58 sand", "99 passengers"):gsub("70 coal", "71 coal")
	assert(problemsOf(TrainsetEditor(data, {index = 1})) == "ładunku passengers nie przyjmują i będą puste: W2\nwięcej ładunku, niż wynosi ich ładowność, mają: W1", problemsOf(TrainsetEditor(data, {index = 1})))
	-- The pantographs are not a load: the front one, unless another amount is given.
	data.trainsets[1] = trainset(known("L", 0, "headdriver"))
	edited = TrainsetEditor(data, {index = 1})
	assert(edited:setLoad({1}, nil, "pantstate") and edited:getTrainset().vehicles[1].load == "1" and edited:setLoad({1}, 3, nil) and problemsOf(edited) == "")
	forget()
end)

T.test("the vehicles are put in another group of cars or in none, with what is wrong with the groups told", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(groups(edited) == "lokomotywa W1 W1 W2" and problemsOf(edited) == "", problemsOf(edited))
	assert(edited:setGroup({3}, data.circulations[3]) and names(data.circulations[2]) == "A" and names(data.circulations[3]) == "B,C", "in the order of the trainset")
	assert(not edited:setGroup({3, 4}, data.circulations[3]) and not edited:setGroup({1}, data.circulations[3]) and #edited.history == 1, "nothing has changed")
	edited:undo()
	assert(names(data.circulations[2]) == "a,B" and names(data.circulations[3]) == "C")
	-- Not next to each other, then in none.
	assert(edited:setGroup({3}, data.circulations[3]) and edited:setGroup({4}, data.circulations[2]) and problemsOf(edited):find("wagony grupy W1 nie stoją obok siebie"))
	assert(edited:setGroup({4}, nil) and groups(edited) == "lokomotywa W1 W2 —" and problemsOf(edited) == "poza grupami wagonów: C (bez grupy może być tylko druga lokomotywa)", problemsOf(edited))
	-- In two groups, naming one which is not there, and a group without cars. A disabled group does not count.
	data.circulations[2].vehicles, data.circulations[3].vehicles = {"A", "B", "C"}, {"b", "X"}
	local text = problemsOf(edited)
	assert(text:find("pojazd B jest w dwóch grupach: W1 i W2") and text:find("Obieg W2: pojazdu X nie ma"), text)
	assert(select(3, edited:check())[3] and edited:setGroup({3}, data.circulations[2]) and names(data.circulations[3]) == "X" and problemsOf(edited):find("grupa W2 nie ma"))
	data.circulations[3].vehicles, data.circulations[3].disabled = {"B", "C"}, true
	assert(problemsOf(edited) == "" and edited:setGroup({3}, nil) and names(data.circulations[3]) == "B,C" and names(data.circulations[2]) == "A,C")
	-- A locomotive named by a group can be taken out of it.
	data.circulations[2].vehicles = {"L", "A", "B", "C"}
	assert(problemsOf(edited):find("z maszynistą L jest w grupie wagonów W1") and edited:setGroup({1}, nil) and problemsOf(edited) == "" and groups(edited) == "lokomotywa W1 W1 W1")
end)

T.test("a group without names has the rest of the cars, and gets the names of the ones it keeps", function()
	local data = file()
	data.circulations = {data.circulations[1], {id = "W", part = "cars", start = {track = "A_1"}, timetables = {"R1", "R2"}, carrier = "KM"}}
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(groups(edited) == "lokomotywa (W) (W) (W)" and problemsOf(edited) == "" and select(2, edited:getRow(2)):find("Obieg W nie ma podanych pojazdów"))
	assert(not edited:setGroup({2, 3}, data.circulations[2]) and names(data.circulations[2]) == "-", "it has them already")
	-- A new group beside it, with its timetables.
	local added = assert(edited:addGroup({4}))
	assert(#added == 1 and added[1].id == "W_2" and data.circulations[3] == added[1] and added[1].carrier == "KM" and added[1].timetables[2] == "R2" and added[1].start.track == "A_1")
	assert(names(data.circulations[2]) == "A,B" and names(added[1]) == "C" and added[1].timetables ~= data.circulations[2].timetables and groups(edited) == "lokomotywa W W W_2")
	assert(edited:undo() and #data.circulations == 2 and names(data.circulations[2]) == "-" and not edited:undo())
	-- The cars given by their own circulation, without a locomotive.
	data.circulations[2].start.trainset = trainset(node("X", 3), node("Y", 3)):gsub("t1", "t3")
	edited = TrainsetEditor(data, {circulation = data.circulations[2]})
	assert(groups(edited) == "(W) (W)" and problemsOf(edited) == "")
	assert(#assert(edited:addGroup({2})) == 1 and names(data.circulations[2]) == "X" and names(data.circulations[3]) == "Y" and groups(edited) == "W W_2" and problemsOf(edited) == "", problemsOf(edited))
end)

T.test("a new group in a circulation of the whole train makes it the one of its locomotive, with the other cars in a group too", function()
	local data = file()
	local own = {id = "P", start = {track = "A_5", trainset = trainset(node("L", 3, "headdriver"), node("U1", 131), node("U2", 3), node("A", 0))}, timetables = {"R5", "R6"}, parking = 20}
	data.circulations = {own}
	local edited = TrainsetEditor(data, {circulation = own})
	assert(groups(edited) == "   " and problemsOf(edited) == "" and #edited:getGroups() == 0)
	-- Without cars selected, all of them in one group; the next time they must be selected.
	for i, places in ipairs({{}, {1}}) do
		assert(#assert(edited:addGroup(places)) == 1 and names(data.circulations[2]) == "U1,U2,A" and own.part == "locomotive" and problemsOf(edited) == "", problemsOf(edited))
		assert(assert(select(2, edited:planGroup(places))):find("Zaznacz wagony") and not edited:addGroup(places))
		assert(edited:undo() and own.part == nil and #data.circulations == 1 and #edited.history == 0)
	end
	local plan = assert(edited:planGroup({1, 2}))
	assert(table.concat(plan.places, ",") == "2,3" and table.concat(assert(plan.others), ",") == "4", "the whole unit")
	assert(#assert(edited:addGroup({1, 2})) == 2 and own.part == "locomotive" and #data.circulations == 3)
	assert(data.circulations[2].id == "P_W" and data.circulations[3].id == "P_W_2" and names(data.circulations[2]) == "U1,U2" and names(data.circulations[3]) == "A" and data.circulations[3].parking == 20)
	assert(groups(edited) == "lokomotywa P_W P_W P_W_2" and problemsOf(edited) == "", problemsOf(edited))
	assert(edited:undo() and own.part == nil and #data.circulations == 1)
	assert(#assert(edited:addGroup({2, 4})) == 1 and #data.circulations == 2 and names(data.circulations[2]) == "U1,U2,A", "all the cars")
	edited:undo()
	-- Not where it cannot start, without timetables or without a driver.
	own.timetables = {}
	assert(assert(select(2, edited:planGroup({2}))):find("nie ma rozkładów"))
	own.start.track, own.start.sceneryEnd = nil, "A E"
	assert(assert(select(2, edited:planGroup({2}))):find("na torze"))
end)

T.test("a group is removed, its cars going to the group of the rest, to none, or to the whole train again", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local w1, w2 = data.circulations[2], data.circulations[3]
	local plan = assert(edited:planGroupRemoval(w2))
	assert(plan.count == 1 and not plan.whole and not plan.rest)
	assert(edited:removeGroup(w2) and groups(edited) == "lokomotywa W1 W1 —" and problemsOf(edited):find("poza grupami wagonów: C") and #data.circulations == 3)
	assert(edited:undo() and data.circulations[3] == w2 and problemsOf(edited) == "")
	-- The rest.
	w2.vehicles = nil
	assert(assert(edited:planGroupRemoval(w1)).rest == w2 and edited:removeGroup(w1) and groups(edited) == "lokomotywa (W2) (W2) (W2)" and problemsOf(edited) == "")
	table.remove(data.circulations, 3)
	-- The only one, with the same timetables: the whole train again, unless other cars go with one of them.
	assert(assert(edited:planGroupRemoval(w2)).whole and edited:removeGroup(w2) and data.circulations[1].part == nil and groups(edited) == "   " and problemsOf(edited) == "")
	assert(edited:undo() and data.circulations[1].part == "locomotive" and data.circulations[2] == w2)
	table.insert(data.circulations, {id = "W9", part = "cars", start = {track = "Z"}, timetables = {"R0", "R1"}})
	assert(not assert(edited:planGroupRemoval(w2)).whole and edited:removeGroup(w2) and groups(edited) == "lokomotywa — — —" and problemsOf(edited):find("poza grupami"), problemsOf(edited))
	-- Not the one this trainset is in.
	w1.start.trainset = trainset(node("X", 0))
	data.circulations = {w1}
	edited = TrainsetEditor(data, {circulation = w1})
	assert(not edited:planGroupRemoval(w1) and not edited:removeGroup(w1) and #data.circulations == 1)
end)

T.test("a trainset of no circulation has the groups whose cars no trainset gives, keeping the ones they have from elsewhere", function()
	local data = file()
	data.trainsets = {(trainset(node("X", 3), node("Y", 3)):gsub("t1", "t2")), (trainset(node("Z", 3)):gsub("t1", "t3"))}
	local waiting = {id = "W4", part = "cars", start = {track = "A_7"}, vehicles = {"Z"}, timetables = {"R7"}}
	table.insert(data.circulations, waiting)
	local edited = TrainsetEditor(data, {index = 1})
	local found = edited:getGroups()
	assert(#found == 2 and found[1].id == "W3" and found[2] == waiting, "not the ones starting with the locomotive L")
	assert(groups(edited) == "— —" and problemsOf(edited) == "")
	assert(edited:setGroup({2}, waiting) and names(waiting) == "Y,Z" and groups(edited) == "— W4" and problemsOf(edited) == "")
	data.timetables.R7 = {groupOrder = {"W4", "W5"}}
	assert(edited:renameGroup(waiting, " W4a ") == nil and waiting.id == "W4a" and data.timetables.R7.groupOrder[1] == "W4a")
	assert(edited:undo() and waiting.id == "W4" and data.timetables.R7.groupOrder[1] == "W4")
	assert(assert(edited:renameGroup(waiting, "W1")):find("już istnieje") and assert(edited:renameGroup(waiting, " ")):find("puste") and #edited.history == 1)
	assert(edited:renameGroup(waiting, "W4") == nil and #edited.history == 1, "nothing has changed")
	assert(edited:rename(2, "Y2") == nil and names(waiting) == "Y2,Z")
	local _, left = edited:remove({2})
	assert(names(waiting) == "Z" and left and left[1] == "W4")
	assert(assert(select(2, edited:planGroup({1}))):find("obieg z rozkładami"))
end)

T.test("the groups standing in a wrong order are told, from the locomotive at either end", function()
	local data = file()
	local stations = {{name = "A", track = "1", travelTime = 0}, {name = "M", travelTime = 5, stopTime = 2}, {name = "B", track = "1", travelTime = 5}}
	data.timetables = {R1 = {start = "10:00", stations = stations}, R2 = {start = "11:00", stations = {{name = "M", travelTime = 0}, {name = "C", travelTime = 5}}}}
	data.circulations[2].timetables = {"R1", "R2"}
	local previous = _MapIndex
	---@diagnostic disable-next-line: assign-type-mismatch
	_MapIndex = nil
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	assert(problemsOf(edited) == "grupa W1 zostaje na stacji M rozkładu R1, a W2 nie, ale to W1 będzie wtedy stać przy lokomotywie", problemsOf(edited))
	edited:turnPart({2, 3, 4})
	assert(problemsOf(edited) == "", problemsOf(edited))
	edited:turnPart({})
	assert(short(data.circulations[1].start.trainset):find("^A") and problemsOf(edited) == "", problemsOf(edited))
	_MapIndex = previous
end)

T.test("the couplings, the drivers and the loads of several vehicles are set at once, and what has not changed is not written", function()
	local data = file()
	local edited = TrainsetEditor(data, {circulation = data.circulations[1]})
	local function text() return data.circulations[1].start.trainset end
	assert(edited:setCoupling({2, 3, 4}, 3) and short(text()) == "L 3 A 3 B 3 C 0")
	assert(not edited:setCoupling({2, 3, 4}, 3) and not edited:setDriver({2, 3}, "nobody") and not edited:setLoad({2}, 0, nil) and not edited:setLoad({2}, 30, nil))
	assert(edited:setCouplingBit({1, 2}, 64, true) and short(text()) == "L 67 A 67 B 3 C 0" and edited:setCouplingBit({1, 2, 3}, 64, false) and short(text()) == "L 3 A 3 B 3 C 0")
	assert(edited:setLoad({2, 3}, 30, "coal") and edited:setLoad({2}, 40, nil) and edited:setLoad({2, 3}, nil, "sand"))
	local cells = edited:getRow(2)
	assert(cells[8] == "40 piasek" and edited:getRow(3)[8] == "30 piasek" and cells[5] == "3 (towarowy)" and edited:getRow(1)[7] == "przód" and edited:getRow(4)[5] == "")
	assert(edited:setDriver({1}, "reardriver") and edited:getRow(1)[7] == "tył" and #edited.history == 7)
	assert(select(2, edited:getRow(2)):find("^node %-1 0 A dynamic pkp\\x skin type 0 nobody 3 40 sand enddynamic\nSprzęg z następnym: mechaniczny, przewód główny$"), select(2, edited:getRow(2)))
	-- The additional settings stay with their vehicle, also when its coupling changes.
	assert(edited:setParameters({2, 4}, "BP.WH12.") and edited:getRow(2)[6] == "BP.WH12" and short(text()) == "L 3 A 3 B 3 C 0" and text():find(" 0.BP.WH12 ", 1, true))
	assert(not edited:setParameters({2, 4}, "BP.WH12") and edited:setCoupling({2}, 227) and edited:getRow(2)[5] == "227 (stały)" and edited:getRow(2)[6] == "BP.WH12")
	assert(edited:setParameters({2, 4}, "") and not text():find("WH12") and edited:undo() and edited:getRow(4)[6] == "BP.WH12")
end)

---Opens the window with the trainset of the circulation `L` of the given data.
local function newWindow(data)
	local UI = require("UI")
	local unsaved = {count = 0}
	_Project = {index = function() end, timetables = data, getSchematics = function() return {} end, markTimetablesUnsaved = function() unsaved.count = unsaved.count + 1 end}
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local editor = require("UITimetableEditor")(ui)
	ui.timetableEditor = editor
	editor:show()
	editor:showTab("circulations")
	editor.circulationsTab.id = "W1"
	editor:showTab("circulations")
	return editor, ui, unsaved
end

T.test("the window is shown in the place of the editor of the timetables, with the trainset of the whole train, and takes the keys", function()
	local previous = _Project
	local data = file()
	local editor, ui, unsaved = newWindow(data)
	assert(ui:getFocus() == nil, "nothing takes the keys")
	;(assert(editor.circulationsTab.form:find("editTrainset")) --[[@as GuiButton]]):onClick()
	local window = editor.trainsetEditor
	assert(window.window.visible and not editor:isShown() and window.window.title == "Edytor składu - Obieg L")
	local list = window.table.list
	assert(#list.items == 4 and #list:getSelectedItems() == 0 and not window.undoButton.enabled and not window.nameInput.enabled)
	ui.root:setFocus(nil)
	assert(ui:getFocus() == list, "the keys never go to the map")
	-- Two vehicles moved to the front half with the keys, and selected after it.
	list:pick(list.items[3].id, false, false)
	list:pick(list.items[4].id, false, true)
	assert(#list:getSelectedItems() == 2 and window.partBoxes[1].value == true and window.presetButtons[3].selected, "the last one has no coupling")
	ui.root:setFocus(list)
	ui.root:keypressed("up", {ctrl = true})
	assert(short(data.circulations[1].start.trainset) == "L 3 B 99 C 99 A 0", short(data.circulations[1].start.trainset))
	assert(table.concat(window:getSelectedPlaces(), ",") == "2,3" and unsaved.count == 1 and window.undoButton.enabled)
	ui.root:keypressed("delete", {})
	assert(short(data.circulations[1].start.trainset) == "L 3 A 0" and window:getSelectedPlaces()[1] == 2)
	ui.root:keypressed("z", {ctrl = true})
	ui.root:keypressed("z", {ctrl = true})
	assert(short(data.circulations[1].start.trainset) == "L 3 A 115 B 99 C 0" and not window.undoButton.enabled)
	-- The name, written as the window is closed.
	list:select(list.items[2].id)
	assert(window.nameInput.enabled and window.nameInput.text == "A")
	ui.root:setFocus(window.nameInput)
	window.nameInput:edit("A9", 2)
	window.window:close()
	assert(data.circulations[2].vehicles[1] == "A9" and editor:isShown() and not window.window.visible and editor.tabName == "circulations")
	assert(ui:getFocus() == nil)
	_Project = previous
end)

T.test("a double click on a circulation edits its trainset, or the one of the whole train for a group, and tells if there is none", function()
	local previous = _Project
	local data = file()
	data.circulations[4] = {id = "X", timetables = {}}
	local editor, ui = newWindow(data)
	local list = editor.circulationsTab.table.list
	for i, id in ipairs({"X", "W1", "L"}) do
		T.notifications = {}
		editor:show()
		editor:showTab("circulations")
		ui.root:updateLayout()
		local row = assert(list.rows:find(id))
		for j = 1, 2 do
			ui.root:mousepressed(row.x + 5, row.y + 5, 1)
			ui.root:mousereleased(row.x + 5, row.y + 5, 1)
		end
		local window = editor.trainsetEditor.window
		assert(window.visible == (id ~= "X") and #T.notifications == (id == "X" and 1 or 0) and (id == "X" or window.title == "Edytor składu - Obieg L"), id .. " " .. window.title)
		if window.visible then
			window.closeAction()
			window:hide()
		end
	end
	_Project = previous
end)

T.test("the window pastes, tells the names changed, and shows the fields of several vehicles", function()
	local previous, clipboard = _Project, TextInput.clipboard
	local data = file()
	local editor, ui = newWindow(data)
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	T.notifications = {}
	window:paste()
	assert(T.notifications[1]:find("nie ma składu"))
	TextInput.clipboard = {get = function() return trainset(node("A", 0, "headdriver")) end, set = function() end}
	T.notifications = {}
	window:paste()
	TextInput.clipboard = clipboard
	assert(#T.notifications == 3 and T.notifications[2]:find("A → A_2") and T.notifications[3]:find("maszynistę"), table.concat(T.notifications, "|"))
	assert(window:getSelectedPlaces()[1] == 5 and window.nameInput.text == "A_2")
	-- All of them: the fields which differ are mixed, and the ones left so write nothing.
	ui.root:setFocus(window.table.list)
	ui.root:keypressed("a", {ctrl = true})
	assert(#window:getSelectedPlaces() == 5 and window.partBoxes[5].value == "mixed" and not window.driverButtons.headdriver.selected and not window.nameInput.enabled)
	window.loadInput:edit("20", 2)
	window.loadTypeInput:edit("coal", 4)
	window.loadTypeInput:onSubmit()
	local count = select(2, data.circulations[1].start.trainset:gsub(" 20 coal ", ""))
	assert(count == 5, count)
	-- The additional settings are left as they are by a field which has not been changed.
	ui.root:setFocus(window.parametersInput)
	window.parametersInput:edit(".BG.", 4)
	ui.root:setFocus(window.table.list)
	assert(window.parametersInput.text == "BG" and select(2, data.circulations[1].start.trainset:gsub("%d%.BG ", "")) == 5)
	window.partBoxes[7]:toggle()
	assert(window.partBoxes[7].value == true and window.partBoxes[7].enabled)
	window:turnPart()
	assert(short(data.circulations[1].start.trainset):find("^A_2 67 C 99 B 115 A 67 L 0"), short(data.circulations[1].start.trainset))
	-- A trainset which is not understood, and a tab without a trainset.
	T.notifications = {}
	editor:show()
	data.trainsets[1] = "trainset x"
	editor:editTrainset({index = 1})
	assert(T.notifications[1]:find("Nie można edytować") and editor:isShown())
	_Project = previous
end)

T.test("the window lets only the couplings allowed be joined, and a load be chosen from the list", function()
	local previous, forget = _Project, knowKinds()
	local data = file()
	data.circulations[1].start.trainset = trainset(known("L", 99, "headdriver"), known("C1", 3), known("W1", 0), known("W2", 0))
	local editor, ui = newWindow(data)
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	local list = window.table.list
	list:pick(list.items[1].id, false, false)
	-- The gangway, the preset with it, and a permanent coupling.
	assert(not window.partBoxes[5].enabled and window.partBoxes[5].tip:find("nie mają takiego połączenia") and window.partBoxes[8].enabled and window.partBoxes[7].enabled)
	assert(window.presetButtons[3].enabled and not window.presetButtons[4].enabled and window.fullButton.enabled)
	assert(window.loadInput.tip:find("pantografy") and window.loadInput.placeholder == "0")
	-- The last one has no next one.
	list:pick(list.items[4].id, false, false)
	assert(not window.fullButton.enabled and not window.presetButtons[1].enabled and not window.partBoxes[1].enabled and window.loadInput.placeholder == "maks. 58")
	list:pick(list.items[3].id, false, true)
	window.fullButton:onClick()
	assert(short(data.circulations[1].start.trainset) == "L 99 C1 3 W1 3 W2 0")
	-- Chosen from the list, for both wagons.
	ui.root:setFocus(window.loadTypeInput)
	local suggestions = assert(window.loadTypeInput.suggestions)
	assert(suggestions.items[2] == "węgiel (coal)")
	suggestions:move(1)
	ui.root:keypressed("return", {})
	assert(window.loadInput.text == "58" and window.loadTypeInput.text == "węgiel (coal)" and select(2, data.circulations[1].start.trainset:gsub("58 coal", "")) == 2)
	window.loadInput:edit("70", 2)
	window.loadInput:onSubmit()
	assert(window.loadInput.text == "58", "not more than they take")
	T.notifications = {}
	window.loadTypeInput:edit("passengers", 10)
	window.loadTypeInput:onSubmit()
	assert(T.notifications[1] == "Tego ładunku nie przyjmują: W1, W2" and window.loadTypeInput.text == "węgiel (coal)", T.notifications[1])
	window.loadTypeInput:edit("bez ładunku", 1)
	assert(window.loadTypeInput.text == "" and window.loadInput.text == "" and not data.circulations[1].start.trainset:find("coal"))
	-- The amount entered first.
	window.loadInput:edit("30", 2)
	window.loadInput:onSubmit()
	window.loadTypeInput:edit("piasek (sand)", 1)
	assert(window.loadInput.text == "30" and data.circulations[1].start.trainset:find("30 sand"))
	forget()
	_Project = previous
end)

T.test("the window shows the pictures of the vehicles over the table, selected together with its rows, only with the simulator", function()
	local previous, forget = _Project, knowKinds()
	local loadFile, newImage = _Utils.loadFile, love.graphics.newImage
	local other = nil
	---@diagnostic disable-next-line: duplicate-set-field
	_Utils.loadFile = function(path, binary)
		if path == "sim/dynamic/pkp/x/textures.txt" then
			return "!=B,Kind\nskin.mat=coach,Kind,Own//v1,own"
		end
		-- The picture of the vehicle itself is not there, so the one of its kind is shown.
		return (path == "sim/textures/mini/Kind.bmp" or path == other) and binary and "bytes" or loadFile(path)
	end
	---@diagnostic disable-next-line: duplicate-set-field
	love.graphics.newImage = function() return {getWidth = function() return 100 end, getHeight = function() return 30 end, setFilter = function() end} end
	local data = file()
	local loco = known("L", 0, "headdriver"):gsub("pkp\\x", "pkp\\y")
	data.circulations[1].start.trainset = trainset(loco, known("C1", 3), known("W1", 0))
	local editor, ui = newWindow(data)
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	local strip, list = window.strip, window.table.list
	ui.root:updateLayout()
	local pictures = strip.children --[[@as GuiPicture[] ]]
	assert(strip.visible and #pictures == 3 and window.table.layout.top == 3 and window.table.y >= strip.y + strip.h)
	-- One not known has a box as the picture of these is not there, and stands apart as it is not coupled.
	assert(not pictures[1].item.image and pictures[1].item.text == "loco" and pictures[1].w == 80 and pictures[2].item.image and pictures[2].w == 100)
	assert(pictures[2].x == pictures[1].x + 88 and pictures[3].x == pictures[2].x + 100 and pictures[2].tip == list.items[2].tip)
	other, window.pictures.images = "sim/textures/mini/other.bmp", {}
	window:refresh()
	assert(pictures[1].item.image and pictures[1].item.width == 100)
	pictures[2]:onClick()
	assert(#list:getSelectedItems() == 1 and window.nameInput.text == "C1" and strip.scroll == 0)
	window:turn()
	assert(strip.children[2] == pictures[2] and pictures[2].item.mirrored and not pictures[3].item.mirrored)
	-- A longer one is scrolled to what is selected, and by the wheel.
	list:pick(list.items[3].id, false, false)
	for i = 1, 5 do
		window:duplicate()
		window:apply(function(edited) list:setSelection({list.items[1].id, list.items[2].id, list.items[3].id}) return false end)
	end
	ui.root:updateLayout()
	assert(strip.contentWidth > strip.w, strip.contentWidth)
	list:pick(list.items[#list.items].id, false, false)
	ui.root:updateLayout()
	local last = strip.children[#strip.children]
	assert(strip.scroll > 0 and last.x + last.w <= strip.x + strip.w + 1)
	assert(strip:onWheel(0, 100) and strip.scroll == 0)
	-- The scroll bar: its thumb dragged to the end, also with the mouse out of it, and a click beside it.
	ui.root:updateLayout()
	local thumb = assert(strip:getThumb())
	local selected = #list:getSelectedItems()
	ui.root:update(0, thumb.x + 5, thumb.y + 2)
	ui.root:mousepressed(thumb.x + 5, thumb.y + 2, 1)
	ui.root:update(0, thumb.x + 5000, thumb.y + 200)
	assert(strip.scroll == strip.contentWidth - strip.w and strip.dragOffset, strip.scroll)
	ui.root:mousereleased(thumb.x + 5000, thumb.y + 200, 1)
	ui.root:update(0, strip.x + 5, thumb.y + 2)
	assert(not strip.dragOffset and strip.scroll > 0 and assert(strip:getThumb()).x > strip.x + 5)
	ui.root:mousepressed(strip.x + 5, thumb.y + 2, 1)
	ui.root:mousereleased(strip.x + 5, thumb.y + 2, 1)
	assert(strip.scroll == math.max(0, strip.contentWidth - strip.w * 2) and #list:getSelectedItems() == selected)
	_Utils.loadFile, love.graphics.newImage = loadFile, newImage
	forget()
	editor:editTrainset({circulation = data.circulations[1]})
	ui.root:updateLayout()
	assert(not window.strip.visible and window.table.layout.top == 1)
	_Project = previous
end)

T.test("the window copies, cuts, duplicates and splits with its buttons and keys", function()
	local previous, clipboard = _Project, TextInput.clipboard
	local copied = nil
	TextInput.clipboard = {get = function() return copied end, set = function(text) copied = text end}
	local data = file()
	local editor, ui = newWindow(data)
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	local list = window.table.list
	local function text() return short(data.circulations[1].start.trainset) end
	local function button(id) return window.window.content:find(id) --[[@as GuiButton]] end
	assert(button("copy").enabled and not button("duplicate").enabled and not button("split").enabled)
	ui.root:setFocus(list)
	ui.root:keypressed("c", {ctrl = true})
	assert(copied and short(copied) == text())
	list:pick(list.items[3].id, false, false)
	ui.root:keypressed("d", {ctrl = true})
	assert(text() == "L 3 A 115 B 115 B_2 99 C 0" and window:getSelectedPlaces()[1] == 4, text())
	-- Cut and pasted elsewhere, with its name.
	ui.root:keypressed("x", {ctrl = true})
	assert(short(copied) == "B_2 115" and text() == "L 3 A 115 B 99 C 0", text())
	window:paste(0)
	assert(text() == "B_2 3 L 3 A 115 B 99 C 0", text())
	window:undo()
	-- Split, the new one red in the list until it is put elsewhere.
	T.notifications = {}
	list:pick(list.items[4].id, false, false)
	button("split"):onClick()
	assert(text() == "L 3 A 115 B 0" and #data.trainsets == 2 and T.notifications[2]:find("skład nr 2"), table.concat(T.notifications, "|"))
	local TimetableEditor = require("TimetableEditor")
	local lines = TimetableEditor.getTrainsetLines(data)
	assert(lines[2].color and lines[2].tip:find("jego tor i odległość są już podane w składzie obiegu L"), lines[2].tip)
	data.trainsets[2] = TimetableEditor.setTrainsetField(data.trainsets[2], "offset", "100")
	assert(not TimetableEditor.getTrainsetLines(data)[2].color)
	-- All of them cannot go, and the clipboard is left as it is then.
	copied = "before"
	ui.root:keypressed("a", {ctrl = true})
	ui.root:keypressed("x", {ctrl = true})
	button("split"):onClick()
	assert(copied == "before" and text() == "L 3 A 115 B 0" and #data.trainsets == 2)
	TextInput.clipboard, _Project = clipboard, previous
end)

T.test("the window puts the cars in groups with its buttons, and asks before it splits a circulation of the whole train", function()
	local previous = _Project
	local data = file()
	local editor, ui = newWindow(data)
	local dialogs = {}
	ui.showDialog = function(_, title, lines, choices) table.insert(dialogs, {title = title, lines = lines, choices = choices}) end
	editor:editTrainset({circulation = data.circulations[1]})
	local window = editor.trainsetEditor
	local list = window.table.list
	local function button(id) return window.window.content:find(id) --[[@as GuiButton]] end
	assert(#window.groupButtons == 3 and not button("group1").enabled and not button("newGroup").enabled)
	list:pick(list.items[2].id, false, false)
	list:pick(list.items[3].id, false, true)
	assert(button("group1").enabled and button("group1").selected and not button("group2").selected and not button("noGroup").selected)
	button("group2"):onClick()
	assert(names(data.circulations[3]) == "A,B,C" and button("group2").selected and #window:getSelectedPlaces() == 2)
	button("newGroup"):onClick()
	assert(#data.circulations == 5 and #window.groupButtons == 4 and button("group3").selected and #dialogs == 0)
	-- The name of the group, written by a click on a button, which works too.
	assert(window.groupNameInput.enabled and window.groupNameInput.text == "W2_2", window.groupNameInput.text)
	ui.root:setFocus(window.groupNameInput)
	window.groupNameInput:edit("Nowa", 4)
	local pressed = button("group1")
	ui.root:setFocus(nil)
	assert(data.circulations[5].id == "Nowa" and button("group3").text == "Nowa" and button("group1") == pressed and list.items[2].cells[9] == "Nowa")
	T.notifications = {}
	window:renameGroup("W1")
	assert(data.circulations[5].id == "Nowa" and window.groupNameInput.text == "Nowa" and T.notifications[1]:find("już istnieje"))
	list:pick(list.items[4].id, false, true)
	assert(not window.groupNameInput.enabled and window.groupNameInput.text == "", "in two groups")
	assert(not button("removeGroup").enabled)
	-- Removed after the dialog, the cars going to the group left without names.
	list:pick(list.items[2].id, false, false)
	assert(button("removeGroup").enabled)
	button("removeGroup"):onClick()
	assert(dialogs[1].lines[1]:find("Usunąć grupę Nowa?", 1, true) and dialogs[1].lines[2]:find("Jej wagony (2) przejdą do grupy W1.", 1, true) and #data.circulations == 5)
	table.remove(dialogs, 1).choices[1].action()
	assert(#data.circulations == 4 and not button("group3") and button("group1").selected and button("removeGroup").enabled)
	-- The circulation selected in the tab stays so with its new name.
	data.circulations[2].vehicles = {"A"}
	window:refresh()
	list:pick(list.items[2].id, false, false)
	window:renameGroup("W1a")
	assert(data.circulations[2].id == "W1a")
	-- The whole train: only after the dialog.
	window.window:close()
	assert(editor.circulationsTab.id == "W1a", editor.circulationsTab.id)
	data.circulations = {{id = "P", start = {track = "A_9", trainset = trainset(node("L", 3, "headdriver"), node("A", 3), node("B", 0))}, timetables = {"R1"}}}
	editor:editTrainset({circulation = data.circulations[1]})
	assert(#window.groupButtons == 0 and not button("noGroup") and button("newGroup").enabled and not window.groupNameInput.visible)
	button("newGroup"):onClick()
	assert(dialogs[1].lines[2]:find("Wszystkie wagony (2)", 1, true))
	list:pick(list.items[2].id, false, false)
	button("newGroup"):onClick()
	assert(dialogs[2].lines[2]:find("zaznaczone (1) i pozostałe (1)", 1, true) and #data.circulations == 1)
	dialogs[2].choices[1].action()
	assert(#data.circulations == 3 and #window.groupButtons == 3 and button("group1").selected)
	-- A trainset of no circulation, when no group waits for one.
	window.window:close()
	editor:editTrainset({index = 1})
	assert(window.window.content:find("noGroups") and not button("newGroup"))
	_Project = previous
end)

T.test("a list lets several items be selected with Ctrl and Shift only if it is told to", function()
	local List = require("gui.List")
	local selected = 0
	local list = List(nil, function() selected = selected + 1 end)
	list:setItems({{id = "h", text = "h", header = true}, {id = "a", text = "a"}, {id = "b", text = "b"}, {id = "c", text = "c"}})
	list:pick("a", false, false)
	list:pick("c", true, false)
	assert(list.selected == "c" and #list:getSelectedItems() == 1, "one")
	list.multiple = true
	list:select("a")
	list:pick("c", true, false)
	assert(#list:getSelectedItems() == 2 and not list:isSelected("b"))
	list:pick("c", true, false)
	assert(#list:getSelectedItems() == 1 and list:isSelected("a"))
	list:select("c")
	list:onKeyPressed("up", {shift = true})
	list:onKeyPressed("up", {shift = true})
	assert(#list:getSelectedItems() == 3 and list.selected == "a" and list.anchor == "c")
	list:onKeyPressed("down", {shift = true})
	assert(#list:getSelectedItems() == 2)
	list:setItems({{id = "c", text = "c"}, {id = "d", text = "d"}})
	assert(#list:getSelectedItems() == 1 and list.selected == nil and selected == 9, selected)
end)

T.finish()
