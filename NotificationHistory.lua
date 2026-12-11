local Class = require("lua.core.class")
local NotificationColor = require("lua.core.Enums.NotificationColor")

---An entry of the history of the notifications: its number in the history, its text, its color, the simulation time when it has come last
---(`nil` if not known), and how many times it has come within `REPEAT_TIME` of the one before.
---@alias NotificationHistoryEntry {id: integer, text: string, color: NotificationColor, time: Time?, count: integer}

---What the history of the notifications is filtered by: the kinds shown (see `NotificationHistory.KINDS`), and a piece of the text,
---without the case, or `""` for any.
---@alias NotificationHistoryFilter {kinds: table<string, boolean>, query: string}

---The history of the notifications of the server in the session read (see `Communication`), also of the ones which have come before
---the client has caught up with the session, and so have not been shown: the newest ones last, up to `LIMIT`. The same text coming again
---within `REPEAT_TIME` of the simulation counts the entry up instead of adding another one, e.g. a substitute signal lit again and again.
---It is shown by `UINotificationHistory`.
---@class NotificationHistory : Class
---@overload fun(): NotificationHistory
local NotificationHistory = Class:derive("NotificationHistory")

---How many entries the history keeps: the oldest ones go first.
NotificationHistory.LIMIT = 1000
---Within how many seconds of the simulation the same text counts its entry up.
NotificationHistory.REPEAT_TIME = 60

---The kinds of the notifications, by their colors, in the order the filters show them: their keys, colors and names.
---@type {key: string, color: NotificationColor, name: string}[]
NotificationHistory.KINDS = {
	{key = "errors", color = NotificationColor.RED, name = "błędy"},
	{key = "warnings", color = NotificationColor.ORANGE, name = "ostrzeżenia"},
	{key = "info", color = NotificationColor.GREEN, name = "informacje"},
	{key = "gray", color = NotificationColor.GRAY, name = "szare"},
}

---Creates an empty history.
function NotificationHistory:new()
	---@type NotificationHistoryEntry[]
	self.entries = {}
	---Grows with each change, so that a view can tell whether it has to be built again.
	self.version = 0
	---The number of the last entry added, see `NotificationHistoryEntry`.
	self.lastID = 0
end

---Forgets all the entries, e.g. when another session is read.
function NotificationHistory:clear()
	self.entries = {}
	self.version = self.version + 1
end

---Returns the key of the kind of the given color (see `KINDS`), the one of the information for an unknown one.
---@param color NotificationColor The color.
---@return string
function NotificationHistory.getKind(color)
	for i, kind in ipairs(NotificationHistory.KINDS) do
		if kind.color == color then
			return kind.key
		end
	end
	return "info"
end

---Adds a notification: it counts up the entry of the same text and color within `REPEAT_TIME` before, which becomes the newest one,
---or else it is added as a new one.
---@param text string The text.
---@param color NotificationColor The color.
---@param time Time? The simulation time, if known.
function NotificationHistory:add(text, color, time)
	self.version = self.version + 1
	for i = #self.entries, 1, -1 do
		local entry = self.entries[i]
		if not NotificationHistory.isWithinRepeat(entry.time, time) then
			break
		end
		if entry.text == text and entry.color == color then
			table.remove(self.entries, i)
			entry.count, entry.time = entry.count + 1, time
			table.insert(self.entries, entry)
			return
		end
	end
	self.lastID = self.lastID + 1
	table.insert(self.entries, {id = self.lastID, text = text, color = color, time = time, count = 1})
	if #self.entries > NotificationHistory.LIMIT then
		table.remove(self.entries, 1)
	end
end

---Returns whether a notification at the given time comes within `REPEAT_TIME` after the one at the given earlier time. Two unknown times
---are taken for the same moment, as no time is known before the server tells it.
---@param earlier Time? The earlier time.
---@param later Time? The later time.
---@return boolean
function NotificationHistory.isWithinRepeat(earlier, later)
	if not earlier or not later then
		return earlier == later
	end
	return later:getInt() - earlier:getInt() <= NotificationHistory.REPEAT_TIME
end

---Returns the entries shown with the given filter, the newest ones first.
---@param filter NotificationHistoryFilter The filter.
---@return NotificationHistoryEntry[]
function NotificationHistory:getEntries(filter)
	local query = filter.query:lower()
	local result = {}
	for i = #self.entries, 1, -1 do
		local entry = self.entries[i]
		if filter.kinds[NotificationHistory.getKind(entry.color)] and (query == "" or entry.text:lower():find(query, 1, true)) then
			table.insert(result, entry)
		end
	end
	return result
end

---Returns the first word of the given text which is the number of a known train, or `nil` if there is none: the train the notification
---is about, as the server names the trains by their numbers.
---@param text string The text.
---@param known table<string, true> The numbers of the known trains.
---@return string?
function NotificationHistory.findTrain(text, known)
	for word in text:gmatch("[%w_]+") do
		if known[word] then
			return word
		end
	end
	return nil
end

return NotificationHistory
