require("main_enums")
_Utils = require("lua.core.utils")
_Time = require("lua.core.Utils.TimeUtils")
_Dir = require("lua.core.Utils.DirUtils")
_Log = require("lua.core.Utils.LogUtils")
-- TODO: Maybe Severity should land here as a global after all?
_Draw = require("utils.DrawUtils")
_V = require("vectorutils")
_Com = require("communication")
local Settings = require("Settings")
local Objects = require("Objects")
local Commands = require("Commands")
local UI = require("UI")
local Tooltip = require("Tooltip")
local Notifications = require("Notifications")
local Tileset = require("Tileset")
local ProjectManager = require("ProjectManager")
local Project = require("Project")
local Picker = require("Picker")
local TileDatabase = require("lua.core.TileDatabase")

_WWIDTH, _WHEIGHT = 1600, 900
_MouseX, _MouseY = 0, 0
_T = 0
_Font = love.graphics.newFont("data/dejavusans.ttf", 12)
_Debug = false

_Settings = Settings()
_Obj = Objects()
_Commands = Commands()
_UI = UI()
_Tooltip = Tooltip()
_Notifications = Notifications()
_Buttons = Tileset("data/buttons.png", 14, 2, 42, 28)
_ProjectManager = ProjectManager()
_Project = Project()
_Picker = Picker()
_TileDB = TileDatabase()

function love.load()
	_Settings:load()
	_UI:setup()
	if _Settings.simPath then
		_Com.init(_Settings.simPath, true)
	end
	if _Settings.project then
		_Project:load(_Settings.project)
	end
	if _Settings.schematic then
		_Project:setCurrentSchematic(_Settings.schematic)
	end
end

function love.update(dt)
	_MouseX, _MouseY = love.mouse.getPosition()
	_T = _T + dt
	_Tooltip:reset()

	_Picker:update(dt)
	_Project:update(dt)
	_UI:update(dt)
	_Com.update(dt)
end

function love.draw()
	_Picker:draw()
	_Project:draw()
	_UI:draw()
	_Tooltip:draw()
	_Notifications:draw()
	-- Debug
	if _Debug then
		love.graphics.setColor(1, 1, 1)
		love.graphics.print("UI Focus: " .. tostring(_UI:getFocus()), 820, 740)
		local schematic = _Project:getCurrentSchematic()
		if schematic then
			local tile = schematic:getHoveredTile()
			if tile then
				love.graphics.print(string.format("Hovered Tile: %s, %s (%s)", tile.x, tile.y, tile.id), 820, 760)
				love.graphics.print("Current Tile Speed: " .. tostring(tile:getSpeed()), 820, 780)
				love.graphics.print("Semaphore pointing: " .. tostring(tile:getSemaphoreDirection()), 820, 800)
			end
		end
	end
end

function love.keypressed(key)
	_Picker:keypressed(key)
	_Project:keypressed(key)
	_UI:keypressed(key)

	if key == "f12" then
		_Debug = not _Debug
	end
	-- Spawn a trainset contained in the clipboard when Ctrl+V is pressed.
	-- TODO: Contextualize this cute workflow somehow so that it remains cute while not running unnecessarily.
	if not _UI:isMouseInUI() and _Utils.isCtrlPressed() and key == "v" then
		-- Windows clipboards use \r\n line endings.
		local text = _Utils.strTrim(love.system.getClipboardText():gsub("\r", ""))
		local lines = _Utils.strSplit(text, "\n")
		local trainset = nil
		for i, line in ipairs(lines) do
			line = _Utils.strTrim(line)
			if _Utils.strStartsWith(line, "trainset") then
				trainset = line
			elseif line == "endtrainset" then
				if trainset and trainset:match("%S") then
					local result = _Com.sendCommand("st " .. trainset .. " endtrainset")
					if result then
						_Notifications:post("Wysłano trainset", NotificationColor.GREEN)
					end
					trainset = nil
				end
			elseif line ~= "" and not _Utils.strStartsWith(line, "#") then
				if trainset then
					trainset = trainset .. " " .. line
				else
					local result = _Com.sendCommand(line)
					if result then
						_Notifications:post("Wysłano komendę: `" .. line .. "`")
					end
				end
			end
		end
	end
end

function love.keyreleased(key)
	_Project:keyreleased(key)
end

function love.textinput(t)
	_UI:textinput(t)
end

function love.mousepressed(x, y, button)
	_Picker:mousepressed(x, y, button)
	_Project:mousepressed(x, y, button)
	_UI:mousepressed(x, y, button)
end

function love.mousereleased(x, y, button)
	_Project:mousereleased(x, y, button)
	_UI:mousereleased(x, y, button)
end

function love.wheelmoved(x, y)
	_Picker:wheelmoved(x, y)
	_Project:wheelmoved(x, y)
	_UI:wheelmoved(x, y)
end

---Executed when the LOVE2D window gains or loses focus.
---@param focused boolean Whether the focus was gained (`true`) or lost (`false`).
function love.focus(focused)
	-- Key release events do not arrive while the window is unfocused, so a held Tab would keep the tooltips on.
	local schematic = not focused and _Project:getCurrentSchematic()
	if schematic then
		schematic.tileTooltipsEnabled = false
	end
end

---Executed when LOVE2D is about to quit.
---@return boolean? abort If `true`, the engine will keep running.
function love.quit()
	if _Project:canDisplaySaveReminder() then
		_UI:showExitUnsavedDialog()
		return true
	end
	_Settings.project = _Project.name
	_Settings.schematic = _Project.currentSchematicID
	_Settings:save()
end
