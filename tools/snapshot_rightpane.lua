-- Records what the right pane builds, shows and writes to the tiles for one tile, two same tiles and two different tiles,
-- to compare it before and after a change of `UIRightPane.lua` (see "Tools" in README.md). The UI is a stand-in which only records
-- the widgets, so it has to follow the calls the right pane makes to the UI.
-- Usage, from the root of the repository: luajit tools/snapshot_rightpane.lua > before.txt
package.path = "./?.lua;" .. package.path
_Utils = require("lua.core.utils")
_WWIDTH, _WHEIGHT = 1600, 900

local out = {}
local function w(...) table.insert(out, table.concat({...}, " ")) end
local function ser(v)
	if type(v) == "table" then
		local parts = {}
		local keys = {}
		for k in pairs(v) do table.insert(keys, k) end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for _, k in ipairs(keys) do table.insert(parts, tostring(k) .. "=" .. ser(v[k])) end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return tostring(v)
end

-- The widgets, in the order they are created.
local widgets = {}
local function widget(kind, t)
	t.kind = kind
	table.insert(widgets, t)
	return t
end
local ui = {
	U = 20, accentColor = {1, 1, 1}, showAllTileProperties = true,
	addPane = function(_, parent, id, title, x, y, tw, th) return widget("pane", {id = id, text = title, x = x, y = y, w = tw, h = th, style = {}}) end,
	addLabel = function(_, parent, id, text, x, y, tw, th) return widget("label", {id = id, text = text, x = x, y = y, w = tw, h = th}) end,
	addButton = function(_, parent, id, text, x, y, tw, th, ex, onClick) return widget("button", {id = id, text = text, x = x, y = y, w = tw, h = th}) end,
	addCheckbox = function(_, parent, id, text, x, y, tw, th, ex, onClick) return widget("checkbox", {id = id, text = text, x = x, y = y, w = tw, h = th, ex = ex, onClick = onClick}) end,
	addInput = function(_, parent, id, x, y, tw, th, ex, onChange, onSubmit) return widget("input", {id = id, x = x, y = y, w = tw, h = th, ex = ex, onChange = onChange, onSubmit = onSubmit}) end,
	removeElement = function(_, element) element.removed = true end,
	unfocus = function() table.insert(out, "  unfocus") end,
}

local selected = {}
_Project = {getCurrentSchematic = function()
	return {
		shortcut = "ST",
		getFullName = function() return "Station" end,
		forEachSelectedTile = function(_, f) for _, tile in ipairs(selected) do f(tile) end end,
		markUnsaved = function() end,
	}
end}
local function tileList(tiles)
	return {
		size = function() return #tiles end,
		get = function(_, i) return tiles[i] end,
		isEmpty = function() return #tiles == 0 end,
		hasTrackTile = function() return false end, hasSwitchTile = function() return false end, hasSemaphoreTile = function() return false end,
		hasExitPointTile = function() return false end, hasBlockadeGeneratorTile = function() return false end,
	}
end

local UIRightPane = require("UIRightPane")
local pane = UIRightPane(ui)

local function tileA()
	return {x = 1, y = 2, id = "track-", trackID = "ST_A", electrified = true, trainTarget = true, maxSpeed = 60, stationName = "Station", stationTrack = "1",
		switchID = "ST_Z", switchFlip = true, maxSpeedPlus = math.huge, maxSpeedMinus = 40, semaphoreID = "ST_S", semaphoreType = 1,
		semaphoreShortSpeed = {[0] = 40, [40] = 100}, semaphoreNext = "ST_N", semaphoreRepeaters = {"R1", "R2"}, semaphoreAllowTrain = true,
		warpID = "W", warp = "LN", warpTargetID = "E", blockadeID = "B", command = "tc x"}
end
local function tileB()
	local t = tileA()
	t.trackID, t.electrified, t.maxSpeed, t.semaphoreShortSpeed, t.semaphoreNext, t.semaphoreRepeaters, t.semaphoreType = "ST_B", false, 80, {[0] = 40}, 60, {"R1"}, nil
	return t
end

for _, scenario in ipairs({{"single", {tileA()}}, {"same", {tileA(), tileA()}}, {"different", {tileA(), tileB()}}}) do
	w("SCENARIO", scenario[1])
	widgets = {}
	selected = scenario[2]
	pane:setValuesForTiles(tileList(selected))
	for i, wd in ipairs(widgets) do
		w(" ", wd.kind, tostring(wd.text), wd.x, wd.y, wd.w, wd.h, "tip=" .. tostring(wd.tip), "value=" .. ser(wd.value), "mixed=" .. tostring(wd.mixed),
			wd.onChange and "change" or "", wd.onSubmit and "submit" or "", wd.onClick and "click" or "")
	end
	-- Edit each control and record the tiles.
	local created = widgets
	for i, wd in ipairs(created) do
		local samples = wd.kind == "checkbox" and {true, false} or {"", "12", "abc", "0:40,40:100", ":X", "R1, R2", "80"}
		for _, sample in ipairs(samples) do
			if wd.onChange or wd.onClick or wd.onSubmit then
				selected = scenario[2]
				for _, tile in ipairs(selected) do for k in pairs(tile) do if k ~= "x" and k ~= "y" and k ~= "id" then tile[k] = nil end end end
				wd.value = sample
				if wd.onChange then wd.onChange(wd.ex, wd) end
				if wd.onClick then wd.onClick(wd.ex, wd) end
				w("  EDIT", i, tostring(wd.text), ser(sample), "->", ser(selected))
				if wd.onSubmit then
					wd.value = sample
					wd.onSubmit(wd.ex, wd)
					w("  SUBMIT", i, ser(sample), "->", ser(selected), "input=" .. ser(wd.value))
				end
			end
		end
	end
	scenario[2] = {tileA(), tileB()}
end
print(table.concat(out, "\n"))
