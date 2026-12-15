local Class = require("lua.core.class")
local Widgets = require("gui.Widgets")
local Checkbox = require("gui.Checkbox")
local TextInput = require("gui.TextInput")
local ScrollBox = require("gui.ScrollBox")

---@class UIRightPane : Class
---@overload fun(ui): UIRightPane
local UIRightPane = Class:derive("UIRightPane")

---How each type of a tile field is read from its input and shown in it (see `:prependValue()`).
---`read` turns the text of the input into the value of the field. It is called for each tile, so that each one gets its own table.
---`show` turns the value of the field into the text of the input. `compareContent` is set for tables, which are compared by content.
---The fields of the `boolean` type are edited with checkboxes, whose value is the value of the field.
---@type table<string, {read: (fun(pane: UIRightPane, text: string): any)?, show: (fun(pane: UIRightPane, value: any): string)?, compareContent: boolean?}>
local FIELD_TYPES = {
	boolean = {},
	string = {
		read = function(pane, text) return text ~= "" and text or nil end,
		show = function(pane, value) return value or "" end,
	},
	id = {
		read = function(pane, text) return pane:prepareID(text) end,
		show = function(pane, value) return value or "" end,
	},
	semaphoreID = {
		read = function(pane, text) return pane:prepareSemaphoreID(text) end,
		show = function(pane, value) return value or "" end,
	},
	-- A length in meters, with a dot or a comma; nothing or anything else is no length.
	length = {
		read = function(pane, text)
			local length = tonumber((text:gsub(",", ".")))
			return length and length > 0 and length or nil
		end,
		show = function(pane, value) return value and tostring(value) or "" end,
	},
	speed = {
		read = function(pane, text) return tonumber(text) or math.huge end,
		show = function(pane, value) return value and value ~= math.huge and tostring(value) or "" end,
	},
	semaphoreType = {
		read = function(pane, text) return tonumber(text) or 0 end,
		show = function(pane, value) return value and tostring(value) or "0" end,
	},
	shortSpeed = {
		read = function(pane, text) return pane:textToShortSpeed(text) end,
		show = function(pane, value) return value and pane:shortSpeedToText(value) or "" end,
		compareContent = true,
	},
	next = {
		read = function(pane, text) return pane:textToNext(text) end,
		show = function(pane, value) return value and pane:nextToText(value) or "" end,
	},
	list = {
		read = function(pane, text) return pane:textToList(text) end,
		show = function(pane, value) return value and table.concat(value, ",") or "" end,
		compareContent = true,
	},
}

---An element of a row of the property list: a label (`label` is its text), or an input or a checkbox (the `boolean` type)
---which edits the tile field `field` of the type `type` (see `FIELD_TYPES`). `x` and `w` are its position and width in tiles,
---`text` is the text of a checkbox, `tip` is shown when hovering over it, and `confirm` makes Enter write the prepared ID back to the input.
---@alias UIRightPaneElement {label: string?, field: string?, type: string?, text: string?, x: integer, w: integer?, tip: string?, confirm: boolean?}

---The sections of the property list, in order. A section is shown if any of the tiles is of its kind (`shownFor` is the `TileList` method
---which checks that), or always if it has no `shownFor`. Each row is a list of its elements.
---@type {header: string, shownFor: string?, rows: UIRightPaneElement[][]}[]
local SECTIONS = {
	{
		header = "Tor",
		shownFor = "hasTrackTile",
		rows = {
			{{label = "Nazwa toru:", x = 0, w = 5},
				{field = "trackID", type = "id", x = 5, w = 9, confirm = true}},
			{{field = "electrified", type = "boolean", text = "Zelektryfikowany", x = 0}},
			{{label = "Punkt końcowy jazd:", x = 0, w = 8},
				{field = "trainTarget", type = "boolean", text = "poc.", x = 8},
				{field = "shuntTarget", type = "boolean", text = "man.", x = 11}},
			{{label = "Zakaz jazdy:", x = 0, w = 8},
				{field = "forbidTrain", type = "boolean", text = "poc.", x = 8},
				{field = "forbidShunt", type = "boolean", text = "man.", x = 11}},
			{{label = "Vmax [km/h]", x = 0, w = 8},
				{field = "maxSpeed", type = "speed", x = 8, w = 6}},
			{{label = "Nazwa stacji:", x = 0, w = 5},
				{field = "stationName", type = "string", x = 5, w = 9,
				tip = "Nazwa stacji w tym punkcie końcowym.\nNa jednym schemacie może być więcej niż jedna stacja,\nnp. na szlakach z wieloma przystankami."}},
			{{label = "Tor:", x = 0, w = 3},
				{field = "stationTrack", type = "string", x = 3, w = 4,
				tip = "Numer toru w tym punkcie końcowym.\nWykorzystywany do planowania tras zgodnie z numerem toru wpisanym w rozkładzie jazdy,\na także do generowania zapowiedzi stacyjnych."},
				{label = "Peron:", x = 7, w = 3},
				{field = "stationPlatform", type = "string", x = 10, w = 4,
				tip = "Numer peronu w tym punkcie końcowym.\nWykorzystywany do planowania tras zgodnie z numerem toru wpisanym w rozkładzie jazdy,\na także do generowania zapowiedzi stacyjnych."}},
			{{label = "Tablice:", x = 0, w = 4},
				{field = "stationBoards", type = "list", x = 4, w = 10,
				tip = "Nazwy modeli tablic peronowych tego toru w scenerii, rozdzielone przecinkami.\nSerwer pokazuje na nich najbliższy pociąg pasażerski zatrzymujący się na tym torze."}},
			{{label = "Dł. użyteczna [m]:", x = 0, w = 8},
				{field = "trackLength", type = "length", x = 8, w = 6,
				tip = "Długość użyteczna toru w metrach, między semaforami lub ukresami.\nSerwer sprawdza nią, czy pociąg zmieści się na torze postoju, zastępczym lub do wyprzedzania.\nPuste = długość obwodu izolowanego z symulatora, jeśli ją podaje."}},
			{{field = "targetW24", type = "boolean", text = "W24", x = 0,
				tip = "Jeżeli przebieg przechodzi przez ten punkt, to na semaforze wyświetlony zostanie wskaźnik W24.\nZaleca się ustawienie tego tylko na kafelkach wyjazdowych."}},
			{{field = "parkingTrack", type = "boolean", text = "Postojowy", x = 0,
				tip = "Tor postojowy: pociąg obiegu z długim postojem jest tu odstawiany i wraca przed odjazdem.\nWystarczy zaznaczyć jeden kafelek toru. Tor musi być punktem końcowym jazd manewrowych,\na droga manewrowa musi prowadzić na niego z peronu i z powrotem."},
				{label = "Przew.:", x = 6, w = 3},
				{field = "parkingCarrier", type = "string", x = 9, w = 5,
				tip = "Przewoźnik, którego pociągi mogą tu stawać, np. KM.\nPuste: tor niczyj, dla każdego pociągu."}},
			{{field = "locoTrack", type = "boolean", text = "Postój lokomotyw", x = 0,
				tip = "Tor postojowy dla lokomotyw: lokomotywa obiegu lokomotywy czeka tu między pociągami\n(po odczepieniu od wagonów albo do końca obiegu).\nTor musi być punktem końcowym jazd manewrowych. Gdy schemat nie ma żadnego,\nlokomotywy stają na torach postojowych."}},
		},
	},
	{
		header = "Rozjazd",
		shownFor = "hasSwitchTile",
		rows = {
			{{label = "Nazwa rozjazdu:", x = 0, w = 8},
				{field = "switchID", type = "id", x = 8, w = 6, confirm = true}},
			{{label = "Zamień stronami:", x = 0, w = 8},
				{field = "switchFlip", type = "boolean", text = "+/-", x = 8},
				{field = "switchFlipABCD", type = "boolean", text = "ab/cd", x = 11}},
			{{label = "V+", x = 0, w = 2},
				{field = "maxSpeedPlus", type = "speed", x = 2, w = 5},
				{label = "V-", x = 7, w = 2},
				{field = "maxSpeedMinus", type = "speed", x = 9, w = 5}},
		},
	},
	{
		header = "Semafor",
		shownFor = "hasSemaphoreTile",
		rows = {
			{{label = "Nazwa semafora:", x = 0, w = 8},
				{field = "semaphoreID", type = "semaphoreID", x = 8, w = 6, confirm = true}},
			{{label = "Typ:", x = 0, w = 8},
				{field = "semaphoreType", type = "semaphoreType", x = 8, w = 6,
				tip = "Typ semafora:\n0 = semafor\n1 = tarcza manewrowa"}},
			{{field = "semaphoreNoW24", type = "boolean", text = "Brak W24", x = 0,
				tip = "Oznacza, że dany semafor NIE posiada wskaźnika W24.\nTaki semafor nie może podać przebiegu wymagającego wyświetlenia tego wskaźnika."},
				{field = "semaphoreFake", type = "boolean", text = "Atrapa", x = 7,
				tip = "Oznacza ten semafor jako podglądowy. Oznacza to, że nie da się z niego nastawić przebiegu i nie bierze udziału w skanowaniu schematu.\nPrzykładem takiego zachowania mogą być podglądowe semafory wjazdowe na szlakach.\nJest to ważne, ponieważ w przeciwnym wypadku szlaki będą próbowały podać taki semafor."}},
			{{label = "V dla skr. drogi ham.", x = 0, w = 8},
				{field = "semaphoreShortSpeed", type = "shortSpeed", x = 8, w = 6,
				tip = "Prędkość dla skróconej drogi hamowania w km/h.\nJeżeli wielostopniowa, to można wpisać dane w poniższym formacie:\n0:40,40:100\n- Przy następnym Stój, ogranicz do 40 km/h\n- Przy następnym 40 km/h, ogranicz do 100 km/h\n- Powyżej 40 km/h, nie ograniczaj"}},
			{{label = "Możl. podania:", x = 0, w = 6},
				{field = "semaphoreAllowTrain", type = "boolean", text = "poc.", x = 6,
				tip = "Możliwość wyświetlenia sygnału zezwalającego na jazdę na tym semaforze (np. S2, S5, S13).\nNależy zaznaczyć dla sygnalizatorów półsamoczynnych i sygnalizatorów SBL.\nNie należy zaznaczać dla tarcz manewrowych, semaforów zaporowych i sygnalizatorów Sz."},
				{field = "semaphoreAllowShunt", type = "boolean", text = "man.", x = 9,
				tip = "Możliwość wyświetlenia sygnału zezwalającego na manewry na tym semaforze (Ms2).\nNależy zaznaczyć dla większości semaforów, tarcz manewrowych i tarcz zaporowych.\nNie należy zaznaczać dla semaforów wjazdowych, semaforów bez indeksu \"m\", sygnalizatorów SBL i Sz."},
				{field = "semaphoreAllowSz", type = "boolean", text = "Sz", x = 12,
				tip = "Możliwość wyświetlenia sygnału zastępczego na tym semaforze (Sz).\nNależy zaznaczyć dla większości semaforów i sygnalizatorów Sz.\nNie należy zaznaczać dla tarcz manewrowych i semaforów nieposiadających fizycznie komory białej (na posterunkach odstępowych, SBL)."}},
			{{field = "semaphoreShape", type = "boolean", text = "Kształtowy", x = 0,
				tip = "Oznacza semafor jako kształtowy.\nSemafory kształtowe nie mają uzależnienia od następnego semafora i potrafią wyświetlić tylko sygnały Sr1, Sr2 i Sr3.\nW chwili obecnej nie wpływa to na wygląd semafora na schemacie."},
				{field = "semaphoreFourPhase", type = "boolean", text = "4-stawny", x = 7,
				tip = "Gdy zaznaczony i za dwa semafory jest S1, to zamiast S2 wyświetlony zostanie S3, zamiast S10 - S11, itp."}},
			{{field = "semaphoreNoDanger", type = "boolean", text = "Brak górnej pomarańczowej komory", x = 0,
				tip = "Oznacza semafor jako nieposiadający górnej pomarańczowej komory.\nOznacza to, że pathfinder nie będzie w stanie wyświetlić sygnału zezwalającego na jazdę\njeżeli kolejny semafor nie zezwala na jazdę z prędkością 100km/h lub Vmax."}},
			{{field = "semaphoreOwnShield", type = "boolean", text = "Własna tarcza ostrzegawcza", x = 0,
				tip = "Gdy zaznaczone, semafor posiada własną tarczę ostrzegawczą, czyli poprzedni semafor nie będzie od niego uzależniony."}},
			{{label = "Następny semafor:", x = 0, w = 8},
				{field = "semaphoreNext", type = "next", x = 8, w = 6,
				tip = "Wskazuje następną prędkość w km/h (puste = Vmax) lub ID następnego semafora ze znakiem ':' na początku."}},
			{{label = "Powtarzacze:", x = 0, w = 8},
				{field = "semaphoreRepeaters", type = "list", x = 8, w = 6,
				tip = "ID powtarzaczy (np. tarcz ostrzegawczych) pokazujących sygnał tego semafora, rozdzielone przecinkami.\nPotrzebne tylko na sceneriach, które nie łączą ich z semaforem same."}},
		},
	},
	{
		header = "Punkt końcowy",
		shownFor = "hasExitPointTile",
		rows = {
			{{label = "ID:", x = 0, w = 2},
				{field = "warpID", type = "string", x = 2, w = 3,
				tip = "Wskaż unikalny dla tego schematu identyfikator punktu końcowego, do którego można się jednoznacznie odnieść z innego schematu, np. `MMz_N`."},
				{label = "Cel:", x = 5, w = 2},
				{field = "warp", type = "string", x = 7, w = 4,
				tip = "Wskaż skrót schematu (stacji lub szlaku), do którego prowadzi strzałka, np. `Mrz`."},
				{field = "warpTargetID", type = "string", x = 11, w = 3,
				tip = "Wskaż identyfikator punktu końcowego, do którego prowadzi ta strzałka na wskazanym schemacie, np. `MMz_N`."}},
			{{field = "warpSuburban", type = "boolean", text = "Tory podmiejskie", x = 0,
				tip = "Oznacza, że ta strzałka prowadzi na tory podmiejskie, np. linię 448 obok linii 2.\nPociągi regionalne wybierają trasy po torach podmiejskich, a pozostałe po torach dalekobieżnych,\no ile trasa po innych torach nie jest dużo szybsza.\nWystarczy zaznaczyć jedną z dwóch strzałek połączenia."}},
			{{field = "sceneryEnd", type = "boolean", text = "Koniec scenerii", x = 0,
				tip = "Oznacza, że ta strzałka nie prowadzi do innego schematu, a tor za nią kończy się portalem,\nw którym pociągi opuszczają symulację. Pole „Cel” zostaje wtedy puste."},
				{field = "sceneryEndOut", type = "boolean", text = "wyjazd", x = 7,
				tip = "Pociągi mogą opuszczać scenerię przez ten koniec."},
				{field = "sceneryEndIn", type = "boolean", text = "wjazd", x = 11,
				tip = "Pociągi mogą wjeżdżać do scenerii przez ten koniec."}},
			{{label = "Stacje dalej:", x = 0, w = 5},
				{field = "sceneryEndStations", type = "list", x = 5, w = 9,
				tip = "Stacje za tym końcem scenerii, rozdzielone przecinkami, np. `Łuków,Terespol`.\nPociąg, którego stacji docelowej nie ma na mapie, wyjeżdża końcem,\nza którym leży pierwsza pasująca stacja jego rozkładu po ostatniej stacji na mapie."}},
			{{label = "V za końcem [km/h]", x = 0, w = 8},
				{field = "sceneryEndSpeed", type = "speed", x = 8, w = 6,
				tip = "Prędkość, którą zapowiada semafor przebiegu wyprawiającego pociąg przez ten koniec scenerii (puste = Vmax).\n0 oznacza, że semafor zapowiada stój."}},
			{{label = "Tor postawienia:", x = 0, w = 6},
				{field = "sceneryEndSpawnTrack", type = "string", x = 6, w = 8,
				tip = "Tor scenerii (nazwa toru, nie obwodu), na którym serwer stawia pociągi wjeżdżające przez ten koniec scenerii (komenda `spe`), np. `sdl_t3872`.\nMusi leżeć w obwodzie toru tej strzałki, żeby serwer zobaczył pociąg i dał mu rozkład."}},
			{{label = "Odległość [m]", x = 0, w = 6},
				{field = "sceneryEndSpawnOffset", type = "length", x = 6, w = 4,
				tip = "Jak daleko od początku toru postawienia stawiany jest pociąg (puste = 0)."},
				{field = "sceneryEndSpawnReversed", type = "boolean", text = "odwr.", x = 10,
				tip = "Pociąg jest stawiany na torze odwrotnie (`reversed` w definicji składu), np. gdy tor scenerii jest skierowany w drugą stronę."}},
		},
	},
	{
		header = "Blokada liniowa",
		shownFor = "hasBlockadeGeneratorTile",
		rows = {
			{{label = "Nazwa blokady:", x = 0, w = 8},
				{field = "blockadeID", type = "string", x = 8, w = 6}},
		},
	},
	{
		header = "Różne",
		rows = {
			{{label = "Komenda:", x = 0, w = 8},
				{field = "command", type = "string", x = 8, w = 6,
				tip = "Komenda jaka zostanie wykonana po kliknięciu tej kostki prawym przyciskiem myszy."}},
		},
	},
}


---The width of the pane, in units.
UIRightPane.WIDTH = 14
---The sections of the property list, see `SECTIONS`.
UIRightPane.SECTIONS = SECTIONS

---Constructs the UI right pane, along the right edge of the window, in the layer of the panes of the tree of the interface of the given UI.
---The properties of the tiles selected are in a scrolled container, so that they fit however many there are.
---@param ui UI UI which owns this pane.
function UIRightPane:new(ui)
	self.ui = ui
	local width = UIRightPane.WIDTH
	self.pane = ui.root.panes:add(Widgets.Panel({right = 0, top = 0, bottom = 0, width = width}), "right")
	self.pane:add(Widgets.Panel({left = 0, top = 0, right = 0, height = 1}, "window_title")):add(Widgets.Label({}, "Informacje o schemacie"))

	-- Schematic name and list button
	self.header = self.pane:add(Widgets.Label({left = 0, top = 1, width = width - 3, height = 1}), "schematic")
	self.pane:add(Widgets.Button({left = width - 3, top = 1, width = 3, height = 1}, "Lista", function() self.ui:showSchematicList() end), "list")

	-- Tile Settings
	-- Read by `:prepareID()`.
	self.schematicAutofill = self.pane:add(Checkbox({left = 0, top = 2, right = 0, height = 1}, "Autouzupełnianie ID schematu", true), "autofill")
	---The properties of the tiles selected: the headers, the labels, and the fields and the checkboxes.
	self.properties = self.pane:add(ScrollBox({left = 0, top = 3, right = 0, bottom = 0}), "properties")
	---The fields and the checkboxes of the property list, keyed by the tile field they edit.
	---@type table<string, GuiTextInput|GuiCheckbox>
	self.widgets = {}

	self.uiGenY = 0

	self:update()
end

function UIRightPane:update()
	local schematic = _Project:getCurrentSchematic()
	self.header:setText(string.format("Schemat: %s", schematic and schematic:getFullName() or "(brak)"))
end

---Adds a header to the property list.
---@param name string Header contents.
function UIRightPane:addHeader(name)
	local header = self.properties:add(Widgets.Panel({left = 0, top = self.uiGenY, right = 0, height = 1}, "header"))
	header:add(Widgets.Label({}, name))
	self.uiGenY = self.uiGenY + 1
end

---Adds tile information to the property list.
---@param tiles TileList The tiles for which the information should be provided.
function UIRightPane:addTilesInfo(tiles)
	if tiles:size() == 0 then
		return
	end
	if tiles:size() == 1 then
		local tile = assert(tiles:get(1))
		self:addHeader(string.format("Kostka: (%s, %s) [%s]", tile.x, tile.y, tile.id))
	else
		self:addHeader(string.format("Zaznaczono %s kostek", tiles:size()))
	end
end

---Adds a section to the property list, see `SECTIONS`.
---@private
---@param section {header: string, shownFor: string?, rows: UIRightPaneElement[][]} The section.
function UIRightPane:addSection(section)
	self:addHeader(section.header)
	for i, row in ipairs(section.rows) do
		for j, element in ipairs(row) do
			self:addElement(element, row[j + 1])
		end
		self.uiGenY = self.uiGenY + 1
	end
end

---Adds an element of a row of the property list in the current row.
---@private
---@param element UIRightPaneElement The element.
---@param following UIRightPaneElement? The element after it in the row, up to which a checkbox reaches with its text.
function UIRightPane:addElement(element, following)
	local y = self.uiGenY
	if element.label then
		self.properties:add(Widgets.Label({left = element.x, top = y, width = element.w, height = 1}, element.label))
		return
	end
	local field = assert(element.field, "Field name must exist")
	local fieldType = assert(element.type, "Field type must exist")
	local widget
	if fieldType == "boolean" then
		local width = element.w or ((following and following.x or UIRightPane.WIDTH) - element.x)
		widget = Checkbox({left = element.x, top = y, width = width, height = 1}, element.text, false, function(value)
			self:writeField(field, fieldType, value)
		end)
	else
		local onSubmit = element.confirm and function(text) self:confirmField(field, fieldType, text) end or nil
		widget = TextInput({left = element.x, top = y, width = element.w, height = 1}, "", function(text)
			self:writeField(field, fieldType, text)
		end, onSubmit)
	end
	self.properties:add(widget, field)
	if element.tip then
		widget.tip = element.tip
	end
	self.widgets[field] = widget
end

---Removes all tile setting groups from the UI panel.
function UIRightPane:removeAllSettings()
	self.properties:clear()
	_Utils.emptyTable(self.widgets)
	-- Prepare for next additions (start from scratch)
	self.uiGenY = 0
end

---Sets the value of a field or a checkbox from the given tiles: the value they have, or, if it differs between them, `...` in a field
---(see `GuiTextInput:setMixed()`) and a checkbox checked for some of them (`"mixed"`).
---@param widget GuiTextInput|GuiCheckbox The field or the checkbox.
---@param tiles TileList The list of tiles to fetch the data from.
---@param field string Field name as it is in the tile data.
---@param fieldType string The type of the field, see `FIELD_TYPES`.
function UIRightPane:prependValue(widget, tiles, field, fieldType)
	if tiles:isEmpty() then
		return
	end
	local typeData = FIELD_TYPES[fieldType]
	local value = tiles:get(1)[field]
	for i = 2, tiles:size() do
		local newValue = tiles:get(i)[field]
		local differs
		if typeData.compareContent and type(value) == "table" and type(newValue) == "table" then
			-- Each tile has its own table, so they have to be compared by content.
			differs = not (_Utils.tableMatch(value, newValue) and _Utils.tableMatch(newValue, value))
		else
			differs = newValue ~= value
		end
		if differs then
			if fieldType == "boolean" then
				(widget --[[@as GuiCheckbox]]):setValue("mixed")
			else
				(widget --[[@as GuiTextInput]]):setMixed()
			end
			return
		end
	end
	if fieldType == "boolean" then
		(widget --[[@as GuiCheckbox]]):setValue(value == true)
	else
		(widget --[[@as GuiTextInput]]):setText(typeData.show(self, value))
	end
end

---Sets all property inputs to values from the specified tiles.
---@param tiles TileList The list of tiles for which to set the input values.
function UIRightPane:setValuesForTiles(tiles)
	self:removeAllSettings()
	if tiles:isEmpty() then
		return
	end
	self:addTilesInfo(tiles)
	for i, section in ipairs(SECTIONS) do
		if not section.shownFor or tiles[section.shownFor](tiles) or self.ui.showAllTileProperties then
			self:addSection(section)
			for j, row in ipairs(section.rows) do
				for k, element in ipairs(row) do
					if element.field then
						self:prependValue(self.widgets[element.field], tiles, element.field, element.type)
					end
				end
			end
		end
	end
end

---Writes the given value of a field or a checkbox to the given field of the selected tiles, see `FIELD_TYPES`.
---@param field string The tile field.
---@param fieldType string The type of the field.
---@param value string|boolean The text of the field, or the value of the checkbox.
function UIRightPane:writeField(field, fieldType, value)
	local read = FIELD_TYPES[fieldType].read
	self:forEachTile(function(tile)
		if read then
			tile[field] = read(self, value --[[@as string]])
		else
			tile[field] = value
		end
	end)
end

---Writes the given text of a field to the given field of the selected tiles when Enter is pressed,
---and puts the value as it has been written (e.g. an ID with the schematic shortcut added) back into the field.
---@param field string The tile field.
---@param fieldType string The type of the field.
---@param text string The text of the field.
function UIRightPane:confirmField(field, fieldType, text)
	self:writeField(field, fieldType, text)
	local widget = self.widgets[field] --[[@as GuiTextInput?]]
	if widget then
		widget:setText(FIELD_TYPES[fieldType].read(self, text) or "")
	end
	self.ui:unfocus()
end

---Turns short speed data into text format.
---@param shortSpeed table<integer, integer> Short speed information.
---@return string
function UIRightPane:shortSpeedToText(shortSpeed)
	local keys = _Utils.tableGetSortedKeys(shortSpeed)
	if #keys == 0 then
		return ""
	elseif #keys == 1 and keys[1] == 0 then
		return tostring(shortSpeed[0])
	end
	local text = ""
	for i, key in ipairs(keys) do
		text = text .. (text ~= "" and "," or "") .. tostring(key) .. ":" .. tostring(shortSpeed[key])
	end
	return text
end

---Turns short speed in text format into its native format.
---@param text string Short speed input.
---@return table<integer, integer>
function UIRightPane:textToShortSpeed(text)
	if text == "" then
		return {}
	elseif tonumber(text) then
		return {[0] = tonumber(text)}
	end
	local entries = _Utils.strSplit(text, ",")
	local shortSpeed = {}
	for i, entry in ipairs(entries) do
		local spl = _Utils.strSplit(entry, ":")
		if #spl == 2 then
			local nextSpeed = tonumber(spl[1])
			local speed = tonumber(spl[2])
			if nextSpeed and speed then
				shortSpeed[nextSpeed] = speed
			end
		end
	end
	return shortSpeed
end

---Turns next semaphore indicator to its string representation, with a `:` if it is a string.
---@param next string|integer? Semaphore or speed.
---@return string
function UIRightPane:nextToText(next)
	if type(next) == "number" then
		return tostring(next)
	elseif type(next) == "string" then
		return ":" .. next
	end
	return ""
end

---Turns the string representation of the next semaphore to its full representation (`nil`, integer or string).
---@param text string Input text.
---@return string|integer?
function UIRightPane:textToNext(text)
	if text == "" then
		return nil
	elseif text:sub(1, 1) == ":" then
		return text:sub(2)
	end
	return tonumber(text) or text
end

---Executes a function for each selected tile.
---@param f fun(tile: Tile) The function to be executed.
function UIRightPane:forEachTile(f)
	local schematic = _Project:getCurrentSchematic()
	if schematic then
		schematic:forEachSelectedTile(f)
		schematic:markUnsaved()
	end
end

---Prepares a device ID, turning it to `nil` if empty and prefilling the schematic shortcut if enabled.
---@param id string The entered ID.
---@return string?
function UIRightPane:prepareID(id)
	if id == "" then
		return nil
	end
	if self.schematicAutofill.value == true and not _Utils.strContains(id, "_") and not _Utils.strContains(id, "@") then
		local schematic = _Project:getCurrentSchematic()
		if schematic then
			return schematic.shortcut .. "_" .. id
		end
	end
	return id
end

---Prepares a semaphore ID. In addition to what `:prepareID()` does, entering a number by itself will prefix it with "Tm".
---@param id string The entered ID.
function UIRightPane:prepareSemaphoreID(id)
	if self.schematicAutofill.value == true and tonumber(id) then
		return self:prepareID("Tm" .. id)
	end
	return self:prepareID(id)
end

---Turns a comma separated list into a list of its entries without surrounding spaces, or `nil` if there are none.
---@param text string Input text.
---@return string[]?
function UIRightPane:textToList(text)
	local list = {}
	for i, entry in ipairs(_Utils.strSplit(text, ",")) do
		local trimmed = entry:match("^%s*(.-)%s*$")
		if trimmed ~= "" then
			table.insert(list, trimmed)
		end
	end
	return #list > 0 and list or nil
end

return UIRightPane
