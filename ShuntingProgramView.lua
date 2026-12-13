local ShuntingProgramState = require("lua.core.Enums.ShuntingProgramState")
local ShuntingWaitReason = require("lua.core.Enums.ShuntingWaitReason")
local TimetableFile = require("lua.core.TimetableFile")
local ShuntingEditor = require("ShuntingEditor")
local TrainStatusView = require("TrainStatusView")

---The text of the shunting programs of the server (see `Objects.shuntingPrograms`), as the window of the programs (see `UIShuntingWindow`) shows
---them: each program with its state and what it waits for, the tasks of the one selected as the server does them, and the commands of its buttons.
local ShuntingProgramView = {}

---The text of each state of a program.
local STATE_TEXTS = {
	[ShuntingProgramState.READY] = "czeka",
	[ShuntingProgramState.RUNNING] = "w trakcie",
	[ShuntingProgramState.PAUSED] = "wstrzymany",
	[ShuntingProgramState.STOPPED] = "zatrzymany",
	[ShuntingProgramState.DONE] = "zakończony",
}

---The text of what a program waits for, or does: `%s` is the track, the train or the problem named.
local REASON_TEXTS = {
	[ShuntingWaitReason.TIME] = "na godzinę zadania",
	[ShuntingWaitReason.LOCOMOTIVE] = "na lokomotywę na torze %s",
	[ShuntingWaitReason.TRAIN] = "na przyjazd pociągu %s",
	[ShuntingWaitReason.TRAIN_TIME] = "pociąg %s stoi, start zadania",
	[ShuntingWaitReason.TRAIN_LOCOMOTIVE] = "na odjazd lokomotywy pociągu %s",
	[ShuntingWaitReason.PLANNING] = "planuje ruchy",
	[ShuntingWaitReason.ROUTE] = "na przejazd pociągu %s",
	[ShuntingWaitReason.MOVE] = "jedzie na tor %s",
	[ShuntingWaitReason.COUPLING] = "sprzęga wagony",
	[ShuntingWaitReason.UNCOUPLING] = "odczepia się od wagonów",
	[ShuntingWaitReason.PROBLEM] = "%s",
	[ShuntingWaitReason.TRACK_HELD] = "na tor %s",
}

---The colors of the programs: green while a task goes on, yellow while one waits for a train, red when paused, grey when stopped or done.
ShuntingProgramView.COLORS = {
	RUNNING = {0.4, 0.9, 0.4},
	WAITS_FOR_TRAIN = TrainStatusView.COLORS.WAITS_FOR_TRAIN,
	PROBLEM = TrainStatusView.COLORS.PROBLEM,
	INACTIVE = {0.6, 0.6, 0.6},
	CURRENT = {0.4, 0.75, 1},
	-- The title of the tasks of a version which still goes on until its task has finished.
	PENDING = {1, 0.65, 0.3},
}

---What a program waits for, which is another train, or a track held for another move.
local WAITS_FOR_TRAIN = {
	[ShuntingWaitReason.TRAIN] = true,
	[ShuntingWaitReason.TRAIN_LOCOMOTIVE] = true,
	[ShuntingWaitReason.ROUTE] = true,
	[ShuntingWaitReason.TRACK_HELD] = true,
}

---The columns of the table of the programs.
---@type UITrainListColumn[]
ShuntingProgramView.PROGRAM_COLUMNS = {
	{title = "Program", width = 8},
	{title = "Lokomotywa", width = 7},
	{title = "Stan", width = 6},
	{title = "Zadanie", width = 4},
	{title = "Od", width = 3},
	{title = "Co robi / na co czeka"},
}

---The columns of the table of the tasks of the program selected.
---@type UITrainListColumn[]
ShuntingProgramView.TASK_COLUMNS = {
	{title = "Nr", width = 2},
	{title = "Start", width = 12},
	{title = "Z toru", width = 9},
	{title = "Na tor", width = 9},
	{title = "Wagony"},
}

---Returns the text of the state of the given program, e.g. `"wstrzymany"`, or `"?"` before the server has told it.
---@param status ClientShuntingStatus? The state.
---@return string
function ShuntingProgramView.getStateText(status)
	return status and STATE_TEXTS[status.state] or "?"
end

---Returns the text of what the given program waits for, or does, e.g. `"na przyjazd pociągu R1 (09:15)"`, or `""` if nothing.
---@param status ClientShuntingStatus? The state.
---@return string
function ShuntingProgramView.getReasonText(status)
	local format = status and status.reason and REASON_TEXTS[status.reason]
	if not status or not format then
		return ""
	end
	local text = format:find("%s", 1, true) and string.format(format, status.by or "?") or format
	if status.time then
		text = text .. " " .. status.time:str()
	end
	return text
end

---Returns what happens with the given program once its task going on has finished, after it has been loaded again from the file, e.g.
---`"nowa wersja po zakończeniu zadania 3"`, or `nil` if nothing waits.
---@param status ClientShuntingStatus? The state.
---@return string?
function ShuntingProgramView.getVersionText(status)
	if status and status.pending then
		return string.format("nowa wersja po zakończeniu zadania %d", status.index)
	elseif status and status.removing then
		return string.format("usunięty z pliku, zatrzyma się po zakończeniu zadania %d", status.index)
	end
	return nil
end

---Returns the title of the tasks of the given program, which tells if the version shown still goes on until its task has finished, see
---`ShuntingProgramView.getVersionText()`.
---@param program ClientShuntingProgram? The program.
---@return string
function ShuntingProgramView.getTasksTitle(program)
	if not program then
		return "Zadania programu"
	end
	local title = "Zadania programu " .. program.id
	local status = program.status
	if status and status.pending then
		return string.format("%s: trwa stara wersja, nowa zostanie wczytana po zakończeniu zadania %d", title, status.index)
	elseif status and status.removing then
		return string.format("%s: usunięty z pliku, zatrzyma się po zakończeniu zadania %d", title, status.index)
	end
	return title
end

---Returns the color of the given program, see `ShuntingProgramView.COLORS`, or `nil` for the text color.
---@param status ClientShuntingStatus? The state.
---@return number[]?
function ShuntingProgramView.getColor(status)
	if not status then
		return nil
	elseif status.state == ShuntingProgramState.PAUSED then
		return ShuntingProgramView.COLORS.PROBLEM
	elseif status.state == ShuntingProgramState.STOPPED or status.state == ShuntingProgramState.DONE then
		return ShuntingProgramView.COLORS.INACTIVE
	elseif WAITS_FOR_TRAIN[status.reason] then
		return ShuntingProgramView.COLORS.WAITS_FOR_TRAIN
	elseif status.state == ShuntingProgramState.RUNNING then
		return ShuntingProgramView.COLORS.RUNNING
	end
	return nil
end

---Returns the number of the tasks of the given program, as the server has told them, or in its state.
---@param program ClientShuntingProgram The program.
---@return integer
local function countTasks(program)
	if program.data then
		return #_Utils.asTable(program.data.tasks)
	end
	return program.status and program.status.count or 0
end

---Returns the lines of the table of the programs, in the order the server has told them.
---@return UITrainListLine[]
function ShuntingProgramView.getProgramLines()
	local lines = {}
	for i, program in ipairs(_Obj:getShuntingPrograms()) do
		local status = program.status
		local count = countTasks(program)
		local index = status and math.min(status.index, count) or 0
		local cells = {
			program.id,
			status and status.locomotive or tostring(program.data and program.data.locomotive or ""),
			ShuntingProgramView.getStateText(status),
			string.format("%d/%d", index, count),
			(status and status.since) and status.since:str() or "",
			ShuntingProgramView.getReasonText(status),
		}
		local version = ShuntingProgramView.getVersionText(status)
		if version then
			cells[6] = cells[6] ~= "" and (cells[6] .. "; " .. version) or version
		end
		table.insert(lines, {text = table.concat(cells, " | "), cells = cells, color = ShuntingProgramView.getColor(status), timetableID = program.id})
	end
	return lines
end

---Returns the text of the start of the given task: its time, or the train it is tied to, e.g. `"po przyj. R1 +10"`.
---@param task table The task.
---@return string
function ShuntingProgramView.getStartText(task)
	if not TimetableFile.isTrainTask(task) then
		return tostring(task.start or "")
	end
	local at = task.at == "departure" and "przed odj." or "po przyj."
	local minutes = tonumber(task.minutes)
	return string.format("%s %s%s", at, tostring(task.train), minutes and string.format(" %s%d", task.at == "departure" and "-" or "+", minutes) or "")
end

---Returns the text of the cars of the given task: how many, which kind, whether they are coupled, and taken in pieces, e.g.
---`"3, wagony pasażerskie, bez sprzęgania"`.
---@param task table The task.
---@return string
function ShuntingProgramView.getCarsText(task)
	local count = task.count == TimetableFile.SHUNTING_FILL and "do zapełnienia toru" or (task.count and tostring(task.count))
	local parts = {count or "wszystkie"}
	if ShuntingEditor.isPassenger(task) then
		table.insert(parts, "wagony pasażerskie")
	end
	if task.couple == false then
		table.insert(parts, "bez sprzęgania")
	end
	if task.pieces == true then
		table.insert(parts, "kawałkami")
	end
	if task.trainLocomotive == "leaves" then
		table.insert(parts, "po odjeździe lokomotywy pociągu")
	end
	return table.concat(parts, ", ")
end

---Returns the lines of the table of the tasks of the given program: the ones done grey, the current one blue, each with its number as the value.
---@param program ClientShuntingProgram? The program.
---@return UITrainListLine[]
function ShuntingProgramView.getTaskLines(program)
	local lines = {}
	if not program or not program.data then
		return lines
	end
	local status = program.status
	local index = status and status.index or 1
	local finished = status and status.state == ShuntingProgramState.DONE
	for i, task in ipairs(_Utils.asTable(program.data.tasks)) do
		task = _Utils.asTable(task)
		local from = ShuntingEditor.isTrainTrack(task, "from") and ShuntingEditor.TRAIN_TRACK_TEXT or tostring(task.from or "")
		local to = ShuntingEditor.isTrainTrack(task, "to") and ShuntingEditor.TRAIN_TRACK_TEXT or tostring(task.to or "")
		local cells = {tostring(i), ShuntingProgramView.getStartText(task), from, to, ShuntingProgramView.getCarsText(task)}
		local color = nil
		if finished or i < index then
			color = ShuntingProgramView.COLORS.INACTIVE
		elseif i == index then
			color = ShuntingProgramView.COLORS.CURRENT
		end
		table.insert(lines, {text = table.concat(cells, " | "), cells = cells, color = color, timetableID = tostring(i)})
	end
	return lines
end

---Returns the command of the server which resumes (`"resume"`), skips the task of (`"skip"`) or stops (`"stop"`) the given program, or starts it from
---the given task (`"start"`).
---@param id string The ID of the program.
---@param action "resume"|"skip"|"stop"|"start" What to do.
---@param task integer? The task to start from.
---@return string
function ShuntingProgramView.getCommand(id, action, task)
	if action == "start" then
		return string.format("mnpg %d %s", task or 1, id)
	end
	local letters = {resume = "w", skip = "p", stop = "x"}
	return string.format("mnpp %s %s", letters[action], id)
end

return ShuntingProgramView
