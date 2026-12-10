local Class = require("lua.core.class")
local json = require("lua.core.json")

---The look of the interface: the nine-slice images and the icons of `data/ui/theme.json` (see `data/ui/README.md`), and the colors.
---An element drawn with a slice which is not there, e.g. without the file, is drawn with the flat color of the same name, as the interface
---has been drawn before, so that the theme and each of its images are optional. The images are drawn with the nearest pixels, at a whole
---scale (see `Theme.getPixelScale()`), so that they stay sharp. `:load()` reads the theme again, e.g. after the images have been drawn again.
---@class GuiTheme : Class
---@overload fun(path: string?, loadImage: (fun(path: string): love.Image?)?): GuiTheme
local Theme = Class:derive("GuiTheme")

---The file of the theme.
Theme.PATH = "data/ui/theme.json"

---The colors of the interface, by their names, which the field `colors` of the file may change: of the texts, and of the elements drawn
---without their slices, by the names of the slices, as Gspot has had them.
Theme.DEFAULT_COLORS = {
	text = {1, 1, 1},
	textDisabled = {0.6, 0.6, 0.6},
	window = {0.25, 0.25, 0.25},
	panel = {0.2, 0.2, 0.2},
	header = {0.1, 0.5, 0.2},
	button = {96 / 255, 96 / 255, 96 / 255},
	button_hover = {128 / 255, 128 / 255, 128 / 255},
	button_pressed = {160 / 255, 160 / 255, 160 / 255},
	button_disabled = {0.2, 0.2, 0.2},
	tooltip = {0.16, 0.16, 0.16},
	window_title = {96 / 255, 96 / 255, 96 / 255},
	input = {0.125, 0.125, 0.125},
	input_focus = {0.125, 0.125, 0.125},
	checkbox = {0.125, 0.125, 0.125},
	list = {0.16, 0.16, 0.16},
	list_focus = {0.16, 0.16, 0.16},
	list_entry = {96 / 255, 96 / 255, 96 / 255},
	list_entry_hover = {128 / 255, 128 / 255, 128 / 255},
	list_entry_selected = {160 / 255, 160 / 255, 160 / 255},
	scrollbar_track = {0.16, 0.16, 0.16},
	scrollbar_thumb = {128 / 255, 128 / 255, 128 / 255},
	scrollbar_thumb_hover = {160 / 255, 160 / 255, 160 / 255},
	scrollbar_thumb_pressed = {192 / 255, 192 / 255, 192 / 255},
	-- The frame of the element with the focus, the selected text, and the dimmed screen behind a dialog.
	focus = {0.3, 0.8, 0.4},
	selection = {0.2, 0.45, 0.8, 0.7},
	dim = {0, 0, 0, 0.4},
}

---@alias GuiSlice {image: love.Image, width: number, height: number, margins: number[], quads: table<string, love.Quad>?}
---@alias GuiSliceRect {sx: number, sy: number, sw: number, sh: number, x: number, y: number, w: number, h: number}

---Loads an image for the theme, drawn with the nearest pixels, or returns `nil` if it cannot be loaded.
---@param path string The path of the image.
---@return love.Image?
function Theme.loadImage(path)
	local success, image = pcall(love.graphics.newImage, path)
	if not success then
		return nil
	end
	image:setFilter("nearest", "nearest")
	return image
end

---Creates the theme, and reads it from its file.
---@param path string? The file of the theme, `Theme.PATH` by default; `false`-like for no file, e.g. in the tests.
---@param loadImage (fun(path: string): love.Image?)? Loads an image, `Theme.loadImage()` by default.
function Theme:new(path, loadImage)
	self.path = path
	self.loadImage = loadImage or Theme.loadImage
	---The slices, by their names.
	---@type table<string, GuiSlice>
	self.slices = {}
	---The icons, by their names.
	---@type table<string, love.Image>
	self.icons = {}
	---The images of other files, e.g. of a button, by their paths, or `false` if they cannot be loaded.
	---@type table<string, love.Image|false>
	self.images = {}
	---The colors, by their names, see `DEFAULT_COLORS`.
	---@type table<string, number[]>
	self.colors = {}
	---What is wrong with the theme, e.g. a file which cannot be loaded.
	---@type string[]
	self.problems = {}
	self:load()
end

---Returns the theme without a file: everything drawn with the flat colors.
---@return GuiTheme
function Theme.empty()
	return Theme(nil)
end

---Reads a color of the file: `[r, g, b]` or `[r, g, b, a]` from 0 to 1, or `"#rrggbb"`. Returns `nil` if it is not one.
---@param value any The value.
---@return number[]?
function Theme.parseColor(value)
	if type(value) == "string" then
		local r, g, b = value:match("^#(%x%x)(%x%x)(%x%x)$")
		if r then
			return {tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255}
		end
	elseif type(value) == "table" and (#value == 3 or #value == 4) then
		for i, component in ipairs(value) do
			if type(component) ~= "number" or component < 0 or component > 1 then
				return nil
			end
		end
		return {value[1], value[2], value[3], value[4]}
	end
	return nil
end

---Reads the theme from its file again. What cannot be read is told in the log, and drawn with the flat colors.
function Theme:load()
	self.slices, self.icons, self.images, self.problems = {}, {}, {}, {}
	self.colors = {}
	for name, color in pairs(Theme.DEFAULT_COLORS) do
		self.colors[name] = color
	end
	if not self.path then
		return
	end
	local text = _Utils.loadFile(self.path)
	local success, data = pcall(json.decode, text or "")
	if not text or not success or type(data) ~= "table" then
		self:problem(string.format("The theme %s cannot be read, the interface is drawn with its colors", self.path))
		return
	end
	local directory = self.path:match("^(.*/)") or ""
	for name, definition in pairs(type(data.slices) == "table" and data.slices or {}) do
		self:loadSlice(name, definition, directory)
	end
	for name, definition in pairs(type(data.icons) == "table" and data.icons or {}) do
		local image = type(definition) == "table" and type(definition.file) == "string" and self.loadImage(directory .. definition.file)
		if image then
			self.icons[name] = image
		else
			self:problem(string.format("The icon %s of the theme cannot be loaded", name))
		end
	end
	for name, value in pairs(type(data.colors) == "table" and data.colors or {}) do
		local color = Theme.parseColor(value)
		if color then
			self.colors[name] = color
		else
			self:problem(string.format("The color %s of the theme is not a color", name))
		end
	end
end

---Writes a problem of the theme to the log.
---@private
---@param text string The problem.
function Theme:problem(text)
	table.insert(self.problems, text)
	if _Log then
		_Log.write(text)
	end
end

---Loads a slice of the file, if its image can be loaded and its margins fit in it.
---@private
---@param name string The name of the slice.
---@param definition any Its definition: `{file, margins}`.
---@param directory string The directory of the theme.
function Theme:loadSlice(name, definition, directory)
	local image = type(definition) == "table" and type(definition.file) == "string" and self.loadImage(directory .. definition.file)
	if not image then
		self:problem(string.format("The slice %s of the theme cannot be loaded", name))
		return
	end
	local width, height = image:getWidth(), image:getHeight()
	local margins = type(definition.margins) == "table" and definition.margins or {}
	local valid = #margins == 4
	for i = 1, 4 do
		valid = valid and type(margins[i]) == "number" and margins[i] >= 0
	end
	if not valid or margins[1] + margins[3] >= width or margins[2] + margins[4] >= height then
		self:problem(string.format("The margins of the slice %s of the theme do not fit in its image", name))
		return
	end
	self.slices[name] = {image = image, width = width, height = height, margins = {margins[1], margins[2], margins[3], margins[4]}}
end

---Returns the whole scale the images are drawn at for the given scale of the interface: its whole part, at least 1.
---@param scale number The scale of the interface.
---@return integer
function Theme.getPixelScale(scale)
	return math.max(1, math.floor(scale))
end

---Returns where the nine parts of a slice are drawn: for each part, its rectangle in the image (`sx`, `sy`, `sw`, `sh`) and on the screen
---(`x`, `y`, `w`, `h`). The corners are drawn at the given whole scale, the edges stretched along the sides, and the center over the rest;
---the corners are made smaller, in proportion, if they do not fit in the rectangle. The parts of no size are left out.
---@param imageWidth number The size of the image.
---@param imageHeight number
---@param margins number[] The margins: left, top, right, bottom.
---@param x number The rectangle on the screen.
---@param y number
---@param w number
---@param h number
---@param pixelScale number The scale of the corners.
---@return GuiSliceRect[]
function Theme.getSliceRects(imageWidth, imageHeight, margins, x, y, w, h, pixelScale)
	local left, top, right, bottom = margins[1] * pixelScale, margins[2] * pixelScale, margins[3] * pixelScale, margins[4] * pixelScale
	if left + right > w then
		local factor = w / (left + right)
		left = math.floor(left * factor)
		right = w - left
	end
	if top + bottom > h then
		local factor = h / (top + bottom)
		top = math.floor(top * factor)
		bottom = h - top
	end
	local sourceX = {0, margins[1], imageWidth - margins[3], imageWidth}
	local sourceY = {0, margins[2], imageHeight - margins[4], imageHeight}
	local targetX = {x, x + left, x + w - right, x + w}
	local targetY = {y, y + top, y + h - bottom, y + h}
	local rects = {}
	for row = 1, 3 do
		for column = 1, 3 do
			local rect = {
				sx = sourceX[column], sy = sourceY[row], sw = sourceX[column + 1] - sourceX[column], sh = sourceY[row + 1] - sourceY[row],
				x = targetX[column], y = targetY[row], w = targetX[column + 1] - targetX[column], h = targetY[row + 1] - targetY[row],
			}
			if rect.sw > 0 and rect.sh > 0 and rect.w > 0 and rect.h > 0 then
				table.insert(rects, rect)
			end
		end
	end
	return rects
end

---Returns the first of the given slices which the theme has, and its name, or `nil` if it has none of them.
---@param names string[] The names of the slices, e.g. of a state of a button and then of the button.
---@return GuiSlice?, string?
function Theme:getSlice(names)
	for i, name in ipairs(names) do
		if self.slices[name] then
			return self.slices[name], name
		end
	end
	return nil
end

---Returns the color of the given name, or the first of the given names which the theme has, see `DEFAULT_COLORS`.
---@param names string|string[] The name, or the names.
---@return number[]
function Theme:getColor(names)
	if type(names) == "string" then
		names = {names}
	end
	for i, name in ipairs(names) do
		if self.colors[name] then
			return self.colors[name]
		end
	end
	return self.colors.text
end

---Draws the first of the given slices which the theme has in the given rectangle, see `Theme.getSliceRects()`, or a rectangle of the color
---of the first of the names which has one if there is none. Returns whether a slice has been drawn.
---@param names string[] The names of the slices, the first wanted first.
---@param x number The rectangle.
---@param y number
---@param w number
---@param h number
---@param pixelScale number The scale of the images, see `Theme.getPixelScale()`.
---@return boolean
function Theme:drawSlice(names, x, y, w, h, pixelScale)
	local slice = self:getSlice(names)
	if not slice then
		love.graphics.setColor(self:getColor(names))
		love.graphics.rectangle("fill", x, y, w, h)
		return false
	end
	love.graphics.setColor(1, 1, 1)
	-- The parts of the image are the same each time, so their quads are made once.
	slice.quads = slice.quads or {}
	for i, rect in ipairs(Theme.getSliceRects(slice.width, slice.height, slice.margins, x, y, w, h, pixelScale)) do
		local key = string.format("%d,%d,%d,%d", rect.sx, rect.sy, rect.sw, rect.sh)
		local quad = slice.quads[key] or love.graphics.newQuad(rect.sx, rect.sy, rect.sw, rect.sh, slice.width, slice.height)
		slice.quads[key] = quad
		love.graphics.draw(slice.image, quad, rect.x, rect.y, 0, rect.w / rect.sw, rect.h / rect.sh)
	end
	return true
end

---Returns the icon of the given name of the theme, or the image of the given file (a name ending with `.png`), loaded once,
---or `nil` if there is none.
---@param name string The name of the icon, or the path of the image.
---@return love.Image?
function Theme:getIcon(name)
	if not name:find("%.png$") then
		return self.icons[name]
	end
	if self.images[name] == nil then
		self.images[name] = self.loadImage(name) or false
		if not self.images[name] then
			self:problem(string.format("The image %s cannot be loaded", name))
		end
	end
	return self.images[name] or nil
end

return Theme
