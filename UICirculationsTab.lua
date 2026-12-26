local Class = require("lua.core.class")
local Message = require("lua.core.Message")
local TimetableFile = require("lua.core.TimetableFile")
local TimetableEditor = require("TimetableEditor")
local EditorForm = require("EditorForm")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local ScrollBox = require("gui.ScrollBox")
local UITrainsetHeader = require("UITrainsetHeader")
local Checkbox = require("gui.Checkbox")

---The tab "Obiegi" of the editor of the timetables (see `UITimetableEditor`): the table of the circulations on the left, and the form of the one
---selected on the right: its ID, whether it is disabled, where it starts (a track or an end of the scenery, with the places of the project
---suggested), its trainset pasted from the clipboard, the chain of its timetables with their times and layovers, and what is wrong with it.
---@class UICirculationsTab : Class
---@overload fun(editor: UITimetableEditor, container: GuiElement): UICirculationsTab
local UICirculationsTab = Class:derive("UICirculationsTab")

---The width of the table of the circulations, in units, as the one of the timetables (see `UITimetableEditor`).
local LIST_WIDTH = 28
---The rows of the form: the ID, the start, the trainset, the titles of the chain, its first row, the field to add a timetable, and the problems.
local ID_Y, START_Y, TRAINSET_Y, TITLES_Y, CHAIN_Y, ADD_Y, PROBLEMS_Y = 0, 1, 2, 4, 5, 29, 30

---Returns the text of the label of the given trainset of a circulation: its short description (see `TimetableEditor.describeTrainset()`),
---`?` for a trainset without vehicles, or `—` for none.
---@param trainset string? The trainset.
---@return string
function UICirculationsTab.describeTrainset(trainset)
	if not trainset then
		return "—"
	end
	local description = TimetableEditor.describeTrainset(trainset)
	return description ~= "" and description or "?"
end

---Creates the tab in the given container.
---@param editor UITimetableEditor The editor.
---@param container GuiElement The container of the tab.
function UICirculationsTab:new(editor, container)
	self.editor = editor
	self.container = container
	local add = container:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Nowy", function() self:addCirculation() end), "add")
	add.tip = "Dodaj nowy obieg."
	local remove = container:add(Widgets.Button({left = 4, top = 0, width = 4, height = 1}, "Usuń", function() self:removeCirculation() end), "remove")
	remove.tip = "Usuń zaznaczony obieg. Jego rozkłady zostają."
	local import = container:add(Widgets.Button({left = 8, top = 0, width = 8, height = 1}, "Importuj ze schowka", function() self:importCommands() end), "import")
	import.tip = "Dodaj rozkłady, obiegi i składy z bloku poleceń w schowku (`st`, `ttd`, `spe`),\nkażdy rozkład w obiegu ze składem podanym tuż przed nim."
	self.table = container:add(Table({left = 0, top = 1, width = LIST_WIDTH, bottom = 0}, TimetableEditor.CIRCULATION_COLUMNS, function(item) self:select(item and item.id) end,
		function() self:editTrainset() end), "list")
	self.form = container:add(Element({left = LIST_WIDTH, top = 0, right = 0, bottom = 0}), "form")
	self.form.transparent = true
	---The ID of the circulation selected, or `nil` if there is none.
	---@type string?
	self.id = nil
	---The container of the chain and the label of the problems, once the form has been built.
	---@type GuiScrollBox?
	self.chainBox = nil
	---@type GuiLabel?
	self.problemsLabel = nil
	---The layover before a return added, in minutes, kept while the editor is used, see `:addReturn()`.
	self.returnMinutes = TimetableEditor.RETURN_TURNAROUND
end

---Returns the data of the file of the timetables of the project.
---@return table
function UICirculationsTab:getFile()
	return self.editor:getFile()
end

---Returns the circulation selected, if any.
---@return table?
function UICirculationsTab:getCirculation()
	return (TimetableEditor.findCirculation(self:getFile(), self.id))
end

---Shows the tab with the circulations as they are now, the first one selected if none is.
function UICirculationsTab:show()
	if not self:getCirculation() then
		local first = self:getFile().circulations[1]
		self.id = first and tostring(first.id) or nil
	end
	self:refreshList()
	self:buildForm()
end

---Shows what follows from a change of the file: the table, the chain and the problems.
function UICirculationsTab:refresh()
	self:refreshList()
	self:refreshChain()
end

---Builds the table of the circulations again if its lines have changed, with the one selected marked.
function UICirculationsTab:refreshList()
	local lines = TimetableEditor.getCirculationLines(self:getFile(), self.editor.places)
	local items = {}
	for i, line in ipairs(lines) do
		items[i] = {id = line.timetableID, text = line.text, cells = line.cells, color = line.color}
	end
	self.table:updateItems(items)
	self.table.list.selected = self.id
end

---Selects the given circulation, and shows its form.
---@param id string? The ID of the circulation, or `nil` for none.
function UICirculationsTab:select(id)
	self.editor.ui:unfocus()
	self.id = id
	self.table.list.selected = id
	self:buildForm()
end

---Builds the form of the circulation selected again.
function UICirculationsTab:buildForm()
	self.form:clear()
	self.chainBox, self.problemsLabel = nil, nil
	local circulation = self:getCirculation()
	if not circulation then
		self.form:add(Widgets.Label({left = 1, top = ID_Y, right = 1, height = 1}, "Brak obiegów. Dodaj nowy przyciskiem „Nowy” albo „Utwórz obieg” przy rozkładzie."), "empty")
		return
	end
	local form = self.form
	form:add(Widgets.Label({left = 0, top = ID_Y, width = 2, height = 1}, "ID"))
	local id = form:add(TextInput({left = 2, top = ID_Y, width = 8, height = 1}, tostring(circulation.id), nil, function(text) self:rename(text) end), "id")
	id.tip = "ID obiegu. Zmianę zatwierdza Enter albo wyjście z pola."
	id.submitOnBlur = true
	-- The carrier, with the ones known suggested, and the parking: from how many minutes of a layover the train is parked.
	form:add(Widgets.Label({left = 10, top = ID_Y, width = 5, height = 1}, "Przewoźnik"))
	local carrier = form:add(TextInput({left = 15, top = ID_Y, width = 5, height = 1}, type(circulation.carrier) == "string" and circulation.carrier or "", function(text)
		self:setCarrier(text)
	end), "carrier")
	carrier.filter = function(char) return not char:find("%s") end
	carrier.suggest = function(text)
		return TimetableEditor.findStations(TimetableEditor.getCarriers(self:getFile(), self.editor.places, circulation), text)
	end
	carrier.tip = "Przewoźnik pociągu obiegu, np. KM. Pociąg jest odstawiany na tory postojowe swojego przewoźnika\nalbo na tory niczyje. Puste: tylko na tory niczyje."
	form:add(Widgets.Label({left = 20, top = ID_Y, width = 5, height = 1}, "Odstawiaj od"))
	local parking = form:add(TextInput({left = 25, top = ID_Y, width = 3, height = 1}, circulation.parking ~= nil and tostring(circulation.parking) or "", function(text)
		self:setParking(text)
	end), "parking")
	parking.filter = function(char) return char:find("%d") ~= nil end
	parking.maxLength = 4
	parking.placeholder = tostring(TimetableFile.PARKING_DEFAULT)
	parking.tip = string.format("Od ilu minut postoju pociąg jest odstawiany na tor postojowy (puste: %d, 0: nigdy).\n"
		.. "Potrzebny jest wolny tor postojowy na stacji i co najmniej 10 minut na nim.\n"
		.. "Pociąg wraca 5–10 minut przed odjazdem, a 20–30 minut, gdy lokomotywa musi go objechać.\n"
		.. "Wagony odstawia ich lokomotywa, przy postoju co najmniej %d minut.", TimetableFile.PARKING_DEFAULT, TimetableFile.CARS_PARKING_MIN)
	form:add(Widgets.Label({left = 28, top = ID_Y, width = 2, height = 1}, "min"))
	-- Disabled: kept in the file, but the server acts as if it was not there.
	local disabled = form:add(Checkbox({left = 31, top = ID_Y, width = 6, height = 1}, "Wyłączony", TimetableFile.isDisabled(circulation), function(value)
		TimetableEditor.setDisabled(circulation, value)
		self.editor:onChanged()
	end), "disabled")
	disabled.tip = "Wyłącza obieg. Skład nie pojawi się w symulatorze."
	-- Where it starts: the choice of a track or an end of the scenery, and the place, with the places of the project suggested.
	local kind, place = TimetableEditor.getStart(circulation)
	form:add(Widgets.Label({left = 0, top = START_Y, width = 4, height = 1}, "Początek"))
	local onTrack = form:add(Widgets.Button({left = 4, top = START_Y, width = 3, height = 1}, "Tor", function() self:setStartKind("track") end), "startTrack")
	onTrack.selected = kind == "track"
	onTrack.tip = "Pociąg stoi na torze albo jego skład zostanie tam postawiony."
	local atEnd = form:add(Widgets.Button({left = 7, top = START_Y, width = 7, height = 1}, "Koniec scenerii", function() self:setStartKind("sceneryEnd") end), "startEnd")
	atEnd.selected = kind == "sceneryEnd"
	atEnd.tip = "Pociąg wjeżdża zza końca scenerii, np. Nmo E_N. Potrzebuje składu."
	local start = form:add(TextInput({left = 14, top = START_Y, width = 14, height = 1}, place, function(text)
		local current = TimetableEditor.getStart(circulation)
		TimetableEditor.setStart(circulation, current, text)
		self.editor:onChanged()
	end), "start")
	start.suggest = function(text)
		local places = self.editor.places or {tracks = {}, sceneryEnds = {}}
		local current = TimetableEditor.getStart(circulation)
		return TimetableEditor.findStations(current == "track" and places.tracks or places.sceneryEnds, text)
	end
	-- The part of the trains it is of: the whole train, its locomotive or its cars.
	form:add(Widgets.Label({left = 29, top = START_Y, width = 2, height = 1}, "Typ:"))
	local part = TimetableFile.getPart(circulation)
	local parts = {
		{nil, "Pociąg", "Obieg całego pociągu - lokomotywa i wagony jeżdżą razem."},
		{"locomotive", "Lokom.", "Obieg samej lokomotywy. Wagony rozkładów mają swój obieg.\nGdy następny rozkład lokomotywy jest inny niż wagonów, następuje zmiana lokomotywy.\nStara lokomotywa zjeżdża na tor lokomotywowy (lub postojowy),\na nowa podjeżdża 15–25 min przed odjazdem."},
		{"cars", "Wagony", "Obieg grupy wagonów (bez lokomotywy). Każdy jego rozkład musi mieć też obieg lokomotywy.\nRozkład może mieć kilka obiegów wagonów: gdy tylko część grup jedzie dalej z lokomotywą\nalbo razem z nią kończy, pociąg dzieli się na stacji, a reszta czeka na swoją lokomotywę.\nGrupa może też zostać na stacji po drodze, z postojem tam, gdzie zaczyna się jej następny rozkład.\nCzekającą grupę pociąg pobiera własną lokomotywą z innego toru: po drodze, na postoju tam,\ngdzie kończy się jej poprzedni rozkład, albo na stacji początkowej, gdy lokomotywa przywozi inne grupy.\nGdy grupa czeka na torze, z którego rusza rozkład, a pociąg przyjechał na inny, cały pociąg cofa do niej.\nObieg lokomotywy i wagonów z tym samym torem startu i pierwszym rozkładem startują razem.\nW takim przypadku trainset wagonów powinien pozostać pusty, a ich pojazdy trzeba wskazać w polu Pojazdy."},
	}
	for i, definition in ipairs(parts) do
		local button = form:add(Widgets.Button({left = 31 + (i - 1) * 3, top = START_Y, width = 3, height = 1}, definition[2], function() self:setPart(definition[1]) end), "part" .. i)
		button.selected = part == definition[1]
		button.tip = definition[3]
	end
	-- The trainset, pasted from the clipboard.
	local trainset = type(circulation.start) == "table" and circulation.start.trainset or nil
	form:add(Widgets.Label({left = 0, top = TRAINSET_Y, width = 3, height = 1}, "Skład"))
	-- Without one, the circulation starting together with it may have the trainset of the whole train.
	local partner = not trainset and TimetableEditor.getStartPartner(self:getFile(), circulation) or nil
	local partnerText = not trainset and TimetableEditor.describeCirculationTrainset(self:getFile(), circulation) or ""
	local description = form:add(Widgets.Label({left = 3, top = TRAINSET_Y, width = 25, height = 1},
		partnerText ~= "" and partnerText or UICirculationsTab.describeTrainset(trainset)), "trainset")
	description.ownTip = TimetableEditor.formatTrainset(trainset)
	if partner and partnerText ~= "" then
		description.ownTip = string.format("Obieg startuje razem z obiegiem %s, sprzęgnięty z nim jednym składem,\nktóry jest podany w obiegu %s.", tostring(partner.id), tostring(partner.id))
	end
	-- Its header: where it is put on the tracks, how fast, and which way.
	if trainset then
		UITrainsetHeader.add(form, 3, TRAINSET_Y + 1, function() return circulation.start.trainset end, function(changed)
			circulation.start.trainset = changed
			description.ownTip = TimetableEditor.formatTrainset(changed)
			self.editor:onChanged()
		end, kind == "sceneryEnd")
	end
	-- A group of cars without a trainset of its own: the names of its vehicles in the trainset of the whole train.
	if not trainset and part == "cars" then
		form:add(Widgets.Label({left = 0, top = TRAINSET_Y + 1, width = 3, height = 1}, "Pojazdy"))
		local vehicles = form:add(TextInput({left = 3, top = TRAINSET_Y + 1, width = 25, height = 1}, TimetableEditor.getGroupVehiclesText(circulation), function(text)
			TimetableEditor.setGroupVehicles(circulation, text)
			self.editor:onChanged()
		end), "groupVehicles")
		local names = partner and TimetableFile.getTrainsetVehicles(_Utils.asTable(partner.start).trainset) or {}
		vehicles.tip = "Nazwy pojazdów tej grupy wagonów w składzie, z którym startuje, oddzielone przecinkami."
			.. (#names > 0 and ("\n\nPojazdy składu: \n- " .. table.concat(names, "\n- ")) or "")
	end
	local paste = form:add(Widgets.Button({left = 28, top = TRAINSET_Y, width = 8, height = 1}, "Wklej ze schowka", function() self:pasteTrainset() end), "pasteTrainset")
	paste.tip = "Wstaw skład ze schowka: tekst od `trainset` do `endtrainset`.\nMożesz także bezpośrednio skopiować pociąg w starterze."
	form:add(Widgets.Button({left = 36, top = TRAINSET_Y, width = 4, height = 1}, "Usuń", function() self:setTrainset(nil) end), "removeTrainset")
	local edit = form:add(Widgets.Button({left = 31, top = TRAINSET_Y + 1, width = 9, height = 1}, "Edytuj skład", function() self:editTrainset() end), "editTrainset")
	edit.tip = "Otwiera edytor tego składu.\nDla obiegu startującego razem z innym, edytuje skład całego pociągu."
	-- The chain: the titles, each on its own part of the header, and the rows.
	self.columnX = EditorForm.addTitles(form, TITLES_Y, TimetableEditor.CHAIN_COLUMNS)
	self.chainBox = form:add(ScrollBox({left = 0, top = CHAIN_Y, right = 0, height = ADD_Y - CHAIN_Y}), "chain")
	self.chainBox.childMargin = 0
	-- A timetable added at the end of the chain, with the timetables in no circulation suggested.
	form:add(Widgets.Label({left = 0, top = ADD_Y, width = 5, height = 1}, "Dodaj rozkład"))
	local number = form:add(TextInput({left = 5, top = ADD_Y, width = 9, height = 1}, "", nil, function(text) self:addTimetable(text) end), "addNumber")
	number.suggest = function(text)
		local free = {}
		for i, freeNumber in ipairs(TimetableEditor.getFreeTimetables(self:getFile(), circulation)) do
			free[freeNumber] = true
		end
		return TimetableEditor.findStations(free, text)
	end
	number.tip = "Numer rozkładu dodawany na końcu łańcucha. Zatwierdza Enter.\nRozkład może być w jednym obiegu lokomotywy i w obiegach wagonów, po jednym na grupę."
	form:add(Widgets.Button({left = 14, top = ADD_Y, width = 4, height = 1}, "Dodaj", function() self:addTimetable(number.text) end), "addTimetable")
	local addReturn = form:add(Widgets.Button({left = 19, top = ADD_Y, width = 7, height = 1}, "Dodaj powrotny", function() self:addReturn() end), "addReturn")
	addReturn.tip = "Dodaj na końcu odbicie ostatniego rozkładu. Pociąg ten rozpocznie bieg po czasie podanym obok."
	form:add(Widgets.Label({left = 26, top = ADD_Y, width = 2, height = 1}, "po"))
	local minutes = form:add(TextInput({left = 28, top = ADD_Y, width = 3, height = 1}, tostring(self.returnMinutes), function(text)
		self.returnMinutes = tonumber(text) or self.returnMinutes
	end), "returnMinutes")
	minutes.filter = function(char) return char:find("%d") ~= nil end
	minutes.maxLength = 3
	minutes.tip = "Postój przed rozkładem powrotnym, w minutach."
	form:add(Widgets.Label({left = 31, top = ADD_Y, width = 3, height = 1}, "min"))
	self.problemsLabel = form:add(Widgets.Label({left = 0, top = PROBLEMS_Y, right = 0, bottom = 0}), "problems")
	self.problemsLabel.color = EditorForm.PROBLEM_COLOR
	self:refreshChain()
end

---Builds the rows of the chain of the circulation selected again, keeping them scrolled, and shows its problems.
function UICirculationsTab:refreshChain()
	local circulation = self:getCirculation()
	local box = self.chainBox
	if not circulation or not box or not self.problemsLabel then
		return
	end
	local scroll = box.scroll
	box:clear()
	for i, row in ipairs(TimetableEditor.getChainRows(self:getFile(), circulation)) do
		local panel = box:add(Widgets.Panel({left = 0, top = i - 1, right = 0, height = 1}, "list_entry"), tostring(i))
		panel.onDoubleClick = function()
			self.editor:showTimetable(row.number)
			return true
		end
		panel.onMousePressed = function() return true end
		local cells = {row.number, row.line, row.name, row.route, row.start, row.arrival, row.layover}
		for j, cell in ipairs(cells) do
			local label = panel:add(Widgets.Label({left = self.columnX[j], top = 0, bottom = 0, width = TimetableEditor.CHAIN_COLUMNS[j].width}, cell))
			label.color = row.problem and EditorForm.PROBLEM_COLOR or nil
		end
		EditorForm.addRowButtons(panel, self.columnX[#cells + 1], {
			{icon = "move_up", text = "^", tip = "Przesuń rozkład w górę.", action = function() return TimetableEditor.moveInChain(circulation, i, -1) end},
			{icon = "move_down", text = "v", tip = "Przesuń rozkład w dół.", action = function() return TimetableEditor.moveInChain(circulation, i, 1) end},
			{icon = "remove", text = "x", tip = "Usuń rozkład z obiegu. Sam rozkład zostaje.", action = function() table.remove(circulation.timetables, i) return true end},
		}, function() self.editor:onChanged() end)
	end
	box.scroll = scroll
	local texts = {}
	for i, problem in ipairs(TimetableEditor.getCirculationProblems(self:getFile(), circulation, self.editor.places)) do
		texts[i] = Message.toText(problem, "pl")
	end
	self.problemsLabel:setText(table.concat(texts, "\n"))
end

---Gives the circulation selected the given ID, when Enter is pressed in its field, or tells why it cannot be done.
---@param text string The ID entered.
function UICirculationsTab:rename(text)
	local id = assert(self.id)
	local problem = TimetableEditor.renameCirculation(self:getFile(), id, text)
	if problem then
		EditorForm.refuse(self.form, "id", id, problem)
		return
	end
	self.id = _Utils.strTrim(text)
	self.editor:onChanged()
end

---Sets the carrier of the circulation selected, or removes it for an empty text.
---@param text string The carrier entered.
function UICirculationsTab:setCarrier(text)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	text = _Utils.strTrim(text)
	circulation.carrier = text ~= "" and text or nil
	self.editor:onChanged()
end

---Sets from how many minutes of a layover the train of the circulation selected is parked, or removes it for an empty text: the default
---one is taken then (`TimetableFile.PARKING_DEFAULT`).
---@param text string The minutes entered.
function UICirculationsTab:setParking(text)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	circulation.parking = tonumber(text)
	self.editor:onChanged()
end

---Sets where the circulation selected starts: on a track or at an end of the scenery, keeping the place entered.
---@param kind "track"|"sceneryEnd" Where.
function UICirculationsTab:setStartKind(kind)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	local _, place = TimetableEditor.getStart(circulation)
	TimetableEditor.setStart(circulation, kind, place)
	self:buildForm()
	self.editor:onChanged()
end

---Sets the part of the trains the circulation selected is of, see `TimetableEditor.setPart()`.
---@param part "locomotive"|"cars"|nil The part, or `nil` for the whole train.
function UICirculationsTab:setPart(part)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	TimetableEditor.setPart(circulation, part)
	self:buildForm()
	self.editor:onChanged()
end

---Sets the trainset of the circulation selected, or removes it for `nil`.
---@param trainset string? The trainset, in one line.
function UICirculationsTab:setTrainset(trainset)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	circulation.start = _Utils.asTable(circulation.start)
	circulation.start.trainset = trainset
	self:buildForm()
	self.editor:onChanged()
end

---Shows the editor of the trainset of the circulation selected, or of the one starting together with it which gives the trainset
---of the whole train, or tells that there is none, see `UITrainsetEditor`.
function UICirculationsTab:editTrainset()
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	if not _Utils.asTable(circulation.start).trainset then
		circulation = TimetableEditor.getStartPartner(self:getFile(), circulation)
	end
	if not circulation or not _Utils.asTable(circulation.start).trainset then
		_Notifications:post("Zaznaczony obieg nie ma składu. Najpierw wklej go ze schowka.", NotificationColor.RED)
		return
	end
	self.editor:editTrainset({circulation = circulation})
end

---Sets the trainset of the circulation selected from the clipboard, or tells that the clipboard has none.
function UICirculationsTab:pasteTrainset()
	local trainset = TimetableEditor.normalizeTrainset(TextInput.clipboard.get() or "")
	if not trainset then
		_Notifications:post("W schowku nie ma składu (tekstu od `trainset` do `endtrainset`).", NotificationColor.RED)
		return
	end
	self:setTrainset(trainset)
end

---Adds the given timetable at the end of the chain of the circulation selected, or tells why it cannot be done.
---@param number string The number of the timetable.
function UICirculationsTab:addTimetable(number)
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	local problem = TimetableEditor.addToChain(self:getFile(), circulation, number)
	if problem then
		_Notifications:post(problem, NotificationColor.RED)
		return
	end
	local field = self.form:find("addNumber") --[[@as GuiTextInput?]]
	if field then
		field:setText("")
	end
	self.editor:onChanged()
end

---Adds the way back of the last timetable at the end of the chain of the circulation selected, see `TimetableEditor.addReturn()`, and tells
---if the number of its pair has been taken, or why it cannot be done.
function UICirculationsTab:addReturn()
	local circulation = self:getCirculation()
	if not circulation then
		return
	end
	local number, taken = TimetableEditor.addReturn(self:getFile(), circulation, self.returnMinutes)
	if not number then
		_Notifications:post(tostring(taken), NotificationColor.RED)
		return
	end
	if taken then
		_Notifications:post(string.format("Numer %s jest zajęty, dodano rozkład %s.", taken, number), NotificationColor.ORANGE)
	end
	self.editor:onChanged()
end

---Adds the timetables, the circulations and the trainsets of the block of commands in the clipboard, see `TimetableEditor.readImport()`:
---if the file already has some of them, after asking whether to replace them or to skip them. Tells how many have been added.
function UICirculationsTab:importCommands()
	local file = self:getFile()
	local success, imported, conflicts = pcall(TimetableEditor.readImport, file, TextInput.clipboard.get() or "")
	if not success then
		_Notifications:post("Nie można odczytać poleceń ze schowka: " .. tostring(imported), NotificationColor.RED)
		return
	end
	if not next(imported.timetables) and not (imported.trainsets and #imported.trainsets > 0) then
		_Notifications:post("W schowku nie ma poleceń `ttd`, `spe` ani składów.", NotificationColor.RED)
		return
	end
	local function run(replace)
		local counts = TimetableEditor.import(file, imported, replace)
		_Notifications:post(string.format("Zaimportowano rozkładów: %d, obiegów: %d, składów: %d%s.", counts.timetables, counts.circulations, counts.trainsets,
			counts.skipped > 0 and string.format(", pominięto: %d", counts.skipped) or ""))
		local first = imported.circulations[1]
		if first and TimetableEditor.findCirculation(file, tostring(first.id)) then
			self.id = tostring(first.id)
		end
		self.editor:onChanged()
		self:show()
	end
	if conflicts == 0 then
		run(false)
		return
	end
	self.editor.ui:showDialog("Import poleceń", {string.format("Projekt ma już %d z importowanych rozkładów i obiegów.", conflicts), "Zastąpić je, czy pominąć?"}, {
		{text = "Zastąp", action = function() run(true) end},
		{text = "Pomiń", action = function() run(false) end},
		{text = "Anuluj"},
	})
end

---Adds a new circulation, and selects it.
function UICirculationsTab:addCirculation()
	local id = TimetableEditor.addCirculation(self:getFile())
	self:select(id)
	self.editor:onChanged()
end

---Removes the circulation selected, after asking, and selects the next one.
function UICirculationsTab:removeCirculation()
	local id = self.id
	if not id then
		return
	end
	self.editor.ui:showDialog("Usuwanie obiegu", {string.format("Usunąć obieg %s?", id), "Jego rozkłady zostaną."}, {
		{text = "Usuń", action = function()
			local file = self:getFile()
			local _, index = TimetableEditor.findCirculation(file, id)
			TimetableEditor.removeCirculation(file, id)
			local next = file.circulations[math.min(index or 1, #file.circulations)]
			self:select(next and tostring(next.id) or nil)
			self.editor:onChanged()
		end},
		{text = "Anuluj"},
	})
end

return UICirculationsTab
