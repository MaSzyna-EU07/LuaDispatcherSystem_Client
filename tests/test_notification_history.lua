-- The history of the notifications of the server (`NotificationHistory`) and its window (`UINotificationHistory`): the repeats counted up,
-- the limit, the filters, and the train a notification names.
local T = dofile("tests/helper.lua")
local Time = require("lua.core.Time")
local NotificationColor = require("lua.core.Enums.NotificationColor")
local NotificationHistory = require("NotificationHistory")

local ALL = {kinds = {errors = true, warnings = true, info = true, gray = true}, query = ""}

---Returns the texts of the given entries, joined.
local function texts(entries)
	local list = {}
	for i, entry in ipairs(entries) do
		list[i] = entry.count > 1 and string.format("%s x%d", entry.text, entry.count) or entry.text
	end
	return table.concat(list, ", ")
end

T.test("the same text within a minute counts its entry up and makes it the newest, later or in another color it is another one", function()
	local history = NotificationHistory()
	history:add("Sz zgasł", NotificationColor.ORANGE, Time.hm(10, 0))
	history:add("ROJ1 jedzie", NotificationColor.GREEN, Time.hm(10, 0))
	history:add("Sz zgasł", NotificationColor.ORANGE, Time.hm(10, 1))
	assert(texts(history:getEntries(ALL)) == "Sz zgasł x2, ROJ1 jedzie", texts(history:getEntries(ALL)))
	assert(history.entries[2].time == Time.hm(10, 1), "the time of the last one")
	history:add("Sz zgasł", NotificationColor.RED, Time.hm(10, 1))
	history:add("Sz zgasł", NotificationColor.ORANGE, Time.hms(10, 2, 30))
	assert(texts(history:getEntries(ALL)) == "Sz zgasł, Sz zgasł, Sz zgasł x2, ROJ1 jedzie", texts(history:getEntries(ALL)))
	-- Before the server has told the time.
	local early = NotificationHistory()
	early:add("x", NotificationColor.GREEN, nil)
	early:add("x", NotificationColor.GREEN, nil)
	early:add("x", NotificationColor.GREEN, Time.hm(10, 0))
	assert(texts(early:getEntries(ALL)) == "x, x x2", texts(early:getEntries(ALL)))
end)

T.test("the oldest entries go over the limit, and clearing forgets them all", function()
	local history = NotificationHistory()
	for i = 1, NotificationHistory.LIMIT + 5 do
		history:add("n" .. i, NotificationColor.GREEN, Time.hm(10, 0))
	end
	assert(#history.entries == NotificationHistory.LIMIT and history.entries[1].text == "n6")
	local version = history.version
	history:clear()
	assert(#history.entries == 0 and history.version > version)
end)

T.test("the entries are filtered by their kinds and a piece of their text, without the case, the newest first", function()
	local history = NotificationHistory()
	history:add("Pociąg ROJ10890 czeka", NotificationColor.GREEN, Time.hm(10, 0))
	history:add("Wysłano żądanie przebiegu", NotificationColor.GRAY, Time.hm(10, 1))
	history:add("Błąd ROJ10890", NotificationColor.RED, Time.hm(10, 2))
	history:add("Sz na MMz_G4 zgasł", NotificationColor.ORANGE, Time.hm(10, 3))
	local filter = {kinds = {errors = true, warnings = true, info = true, gray = false}, query = ""}
	assert(texts(history:getEntries(filter)) == "Sz na MMz_G4 zgasł, Błąd ROJ10890, Pociąg ROJ10890 czeka", texts(history:getEntries(filter)))
	filter.query = "roj10890"
	assert(texts(history:getEntries(filter)) == "Błąd ROJ10890, Pociąg ROJ10890 czeka")
	filter.kinds.errors = false
	assert(texts(history:getEntries(filter)) == "Pociąg ROJ10890 czeka")
	assert(NotificationHistory.getKind(NotificationColor.GRAY) == "gray")
	---@diagnostic disable-next-line: param-type-mismatch
	assert(NotificationHistory.getKind({1, 1, 1}) == "info", "an unknown color")
end)

T.test("the train a notification is about is the first known number in its text", function()
	local known = {ROJ10890 = true, MPE1213 = true}
	assert(NotificationHistory.findTrain("Pociąg MPE1213 czeka przed stacją, przepuszczając ROJ10890", known) == "MPE1213")
	assert(NotificationHistory.findTrain("Wyjazd ROJ10890 z toru postojowego Ml_It4b na Ml_It4: w drodze", known) == "ROJ10890")
	assert(NotificationHistory.findTrain("Sygnał zastępczy na MMz_G4 zgasł", known) == nil)
	assert(NotificationHistory.findTrain("ROJ108901 nie jest znany", known) == nil, "a whole word only")
end)

T.test("the window shows the history of the session newest first, filters it, and a double click shows the train of a notification", function()
	local UI = require("UI")
	local UINotificationHistory = require("UINotificationHistory")
	local UITrainList = require("UITrainList")
	local ui = UI()
	ui.root.getFont = function() return {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end} end
	local history = NotificationHistory()
	local previousCom = _Com
	_Com = {notificationHistory = history, ids = {timetables = {"ROJ10890", "MPE1213"}}}
	history:add("Wysłano żądanie przebiegu", NotificationColor.GRAY, Time.hm(9, 59))
	history:add("Obieg SKM_2 zaczyna się od ROJ10890 o 10:28", NotificationColor.GREEN, Time.hm(10, 0))
	history:add("Sz na MMz_G4 zgasł", NotificationColor.ORANGE, Time.hm(10, 1))
	history:add("Sz na MMz_G4 zgasł", NotificationColor.ORANGE, Time.hm(10, 2))
	local window = UINotificationHistory(ui)
	window:show()
	ui.root:updateLayout()
	local items = window.table.givenItems
	assert(#items == 2, "the gray ones are left out at first")
	assert(items[1].cells[1] == "10:02" and items[1].cells[2] == "Sz na MMz_G4 zgasł ×2" and items[1].color == UINotificationHistory.TEXT_COLORS[NotificationColor.ORANGE])
	assert(items[2].cells[2] == "Obieg SKM_2 zaczyna się od ROJ10890 o 10:28")
	-- The tip only for a text which does not fit in the window.
	local long = string.rep("Bardzo długie powiadomienie ", 10)
	history:add(long, NotificationColor.GREEN, Time.hm(10, 2))
	window:refresh()
	ui.root:updateLayout()
	ui.root:draw()
	local rows = window.table.list.rows
	local longRow = assert(rows:find(tostring(history.entries[#history.entries].id)))
	local shortRow = assert(rows:find(window.table.givenItems[2].id))
	assert(longRow.tip == "10:02 " .. long, tostring(longRow.tip))
	assert(shortRow.tip == nil, "the whole text is seen: " .. tostring(shortRow.tip))
	history.entries[#history.entries] = nil
	history.version = history.version + 1
	window:refresh()
	-- Refreshed only when the history has changed.
	history:add("MPE1213 czeka", NotificationColor.RED, Time.hm(10, 3))
	window:update(0.5)
	assert(#window.table.givenItems == 2, "not yet")
	window:update(0.5)
	assert(#window.table.givenItems == 3 and window.table.givenItems[1].cells[2] == "MPE1213 czeka")
	-- The filters: the gray ones shown by their box, and a piece of the text.
	local gray = assert(ui.root:find("windows/notifications/content/kind_gray"))
	ui.root:mousepressed(gray.x + 2, gray.y + 2, 1)
	ui.root:mousereleased(gray.x + 2, gray.y + 2, 1)
	assert(#window.table.givenItems == 4, "the gray ones shown")
	window.query:setText("roj")
	window.query.changeAction("roj")
	assert(#window.table.givenItems == 1)
	-- A double click, or Enter: the train it names.
	local shown = {}
	local showTrain = UITrainList.showTrain
	UITrainList.showTrain = function(train) table.insert(shown, train) return true end
	window:goToTrain(window.table.givenItems[1])
	assert(shown[1] == "ROJ10890" and not window:isShown(), "the train shown, the window hidden")
	window:show()
	T.notifications = {}
	window.query:setText("MMz")
	window.query.changeAction("MMz")
	window:goToTrain(window.table.givenItems[1])
	assert(#shown == 1 and T.notifications[1]:find("nie dotyczy", 1, true), "no train named")
	UITrainList.showTrain = showTrain
	_Com = previousCom
end)

T.finish()
