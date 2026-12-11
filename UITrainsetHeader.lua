local TimetableEditor = require("TimetableEditor")
local Widgets = require("gui.Widgets")
local TextInput = require("gui.TextInput")
local Checkbox = require("gui.Checkbox")

---The fields of the header of a trainset (see `TrainsetHeader`) in one row of the editor of the timetables: the track of the simulator it is
---put on, its distance from the end of the track, its speed, and whether it is turned the other way. A field writes its text as soon as it fits,
---and shows what has been written again when it loses the focus or Enter is pressed.
local UITrainsetHeader = {}

---The width of the fields, in tiles.
UITrainsetHeader.WIDTH = 28

---Adds the fields of the header of the given trainset to the given container, in the given row from the given column. Nothing is added if
---the trainset has no header.
---@param container GuiElement The container.
---@param left integer The column.
---@param top integer The row.
---@param get fun(): string? Returns the trainset as it is now.
---@param set fun(trainset: string) Writes the trainset changed.
---@param atSceneryEnd boolean? Whether the trainset is put on the tracks behind an end of the scenery, whose track and offset the server takes.
function UITrainsetHeader.add(container, left, top, get, set, atSceneryEnd)
	local header = TimetableEditor.getTrainsetHeader(get())
	if not header then
		return
	end
	local fields = {
		{field = "track", title = "Tor", titleWidth = 2, width = 8, filter = function(char) return not char:find("%s") end,
			tip = "Nazwa toru w symulacji, na którym skład zostanie postawiony."},
		{field = "offset", title = "Odl.", titleWidth = 2, width = 3, filter = function(char) return char:find("[%d%.%-]") ~= nil end,
			tip = "Odległość składu od końca toru, w metrach."},
		{field = "velocity", title = "Prędk.", titleWidth = 3, width = 3, filter = function(char) return char:find("[%d%.%-]") ~= nil end,
			tip = "Prędkość początkowa w km/h.\nJeżeli 0, pociąg startuje w stanie nieczynnym.\nJezeli ujemna, pociąg będzie jechał wstecz."},
	}
	local x = left
	for i, field in ipairs(fields) do
		container:add(Widgets.Label({left = x, top = top, width = field.titleWidth, height = 1}, field.title))
		x = x + field.titleWidth
		local input
		input = container:add(TextInput({left = x, top = top, width = field.width, height = 1}, header[field.field], function(text)
			local trainset = get()
			local changed = trainset and TimetableEditor.setTrainsetField(trainset, field.field, text)
			if changed and changed ~= trainset then
				set(changed)
			end
		end, function()
			-- What has been written: the last text which fitted.
			local now = TimetableEditor.getTrainsetHeader(get())
			if now then
				input:setText(now[field.field])
			end
		end), "trainset_" .. field.field)
		input.submitOnBlur = true
		input.filter = field.filter
		input.tip = field.tip
		if atSceneryEnd and field.field ~= "velocity" then
			input.enabled = false
			input.tip = field.tip .. " Za końcem scenerii serwer bierze tor i odległość z ustawień końca."
		end
		x = x + field.width
	end
	local reversed = container:add(Checkbox({left = x, top = top, width = left + UITrainsetHeader.WIDTH - x, height = 1}, "Odwrócony", header.reversed, function(value)
		local trainset = get()
		if trainset then
			set(TimetableEditor.setTrainsetReversed(trainset, value))
		end
	end), "trainset_reversed")
	reversed.tip = "Skład stawiany odwrotnie (`reversed` w nagłówku składu). Przy końcu scenerii odwraca go też ustawienie końca."
end

return UITrainsetHeader
