local TrackHoldHolder = require("lua.core.Enums.TrackHoldHolder")
local TrackHoldReason = require("lua.core.Enums.TrackHoldReason")

---The text of the tracks the dispatcher of the server holds without a route (see `TrackHold`, `Objects:getTrackHold()`), as the tooltip
---of a track shows it.
local TrackHoldView = {}

---The text of each holder: `%s` is its ID.
local HOLDER_TEXTS = {
	[TrackHoldHolder.TRAIN] = "pociąg %s",
	[TrackHoldHolder.SHUNTING] = "manewry %s",
	[TrackHoldHolder.PARKING] = "postój pociągu %s",
	[TrackHoldHolder.DISPATCHER] = "dyspozytor",
}

---The text of each reason.
local REASON_TEXTS = {
	[TrackHoldReason.SHUNTING_TARGET] = "tor docelowy",
	[TrackHoldReason.PARKING] = "tor postojowy",
	[TrackHoldReason.DISPATCHER] = "ręcznie",
	[TrackHoldReason.SHUNTING_CARS] = "tor wagonów",
	[TrackHoldReason.SHUNTING_HEAD] = "tor czołowy",
	[TrackHoldReason.SUBSTITUTE] = "droga za sygnałem zastępczym",
	[TrackHoldReason.RUN_AROUND] = "oblot lokomotywy",
}

---Returns the text of the given hold, e.g. `"Trzymany: manewry SM42-550, tor docelowy"`.
---@param hold TrackHold The hold.
---@return string
function TrackHoldView.getText(hold)
	local holder = HOLDER_TEXTS[hold.holder]
	local text = holder and string.format(holder, hold.id) or hold.id
	local reason = REASON_TEXTS[hold.reason]
	return "Trzymany: " .. text .. (reason and ", " .. reason or "")
end

return TrackHoldView
