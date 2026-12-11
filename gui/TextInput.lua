local Element = require("gui.Element")
local Suggestions = require("gui.Suggestions")

---A field of one line of text: the cursor and the selection moved with the mouse and the keys (Shift, Ctrl for words, Home, End, Ctrl+A),
---the clipboard (Ctrl+C, Ctrl+X, Ctrl+V), undoing (Ctrl+Z) and redoing (Ctrl+Y, Ctrl+Shift+Z), and a text longer than the field scrolled
---with the cursor. The positions are in bytes, always at the start of a character of UTF-8.
---
---A field standing for several objects whose values differ, e.g. of the tiles selected, is `mixed`: it shows `...`, the first character typed
---replaces it, Backspace and Delete clear it, and Enter does not submit it while it is untouched.
---@class GuiTextInput : GuiElement
---@overload fun(layout: GuiLayout?, text: string?, onChange: fun(text: string)?, onSubmit: fun(text: string)?): GuiTextInput
local TextInput = Element:derive("GuiTextInput")

---The text shown in a mixed field.
TextInput.MIXED_TEXT = "..."
---The most changes which can be undone.
TextInput.UNDO_LIMIT = 100

---The clipboard, which the tests put a stand-in for.
TextInput.clipboard = {
	get = function() return love.system.getClipboardText() end,
	set = function(text) love.system.setClipboardText(text) end,
}

---Creates a field.
---@param layout GuiLayout? Where it is placed.
---@param text string? The text.
---@param onChange fun(text: string)? Called after each change of the text by the user, not when only the cursor moves.
---@param onSubmit fun(text: string)? Called when Enter is pressed.
function TextInput:new(layout, text, onChange, onSubmit)
	Element.new(self, layout)
	self.focusable = true
	self.text = text or ""
	---The position of the cursor, in bytes from the start of the text.
	self.cursor = #self.text
	---The other end of the selection, or `nil` if nothing is selected.
	---@type integer?
	self.anchor = nil
	---How far the text has been scrolled to the left to show the cursor, in pixels.
	self.scroll = 0
	---Whether the field stands for several differing values, see the description of the class.
	self.mixed = false
	---Called after each change of the text by the user.
	---@type fun(text: string)?
	self.changeAction = onChange
	---Called when Enter is pressed.
	---@type fun(text: string)?
	self.submitAction = onSubmit
	---Takes each character typed or pasted, and returns whether it is let in, e.g. only the digits; all by default.
	---@type (fun(char: string): boolean)?
	self.filter = nil
	---The most characters of the text, or `nil` for any number.
	---@type integer?
	self.maxLength = nil
	---The states before the changes, to be undone, and the ones undone, to be redone.
	---@type {text: string, cursor: integer}[]
	self.undoStack, self.redoStack = {}, {}
	---Whether the mouse is selecting the text, while its button is held.
	self.selecting = false
	---The key repeat of LÖVE before this field has got the focus, set back when it loses it.
	self.previousKeyRepeat = false
	---Returns the suggestions for the given text, shown in a list under the field while it has the focus (see `GuiSuggestions`), if any.
	---@type (fun(text: string): string[])?
	self.suggest = nil
	---The list of the suggestions, while it is there.
	---@type GuiSuggestions?
	self.suggestions = nil
	---The text shown grayed while the field is empty, e.g. the value taken when nothing is entered; it is not the text of the field.
	---@type string?
	self.placeholder = nil
	---Whether a text changed is submitted also when the field loses the focus, e.g. when another object is selected, as with Enter.
	self.submitOnBlur = false
	---The text submitted last, or the one the field has got the focus with, to tell whether it has changed, see `submitOnBlur`.
	---@type string?
	self.submittedText = nil
end

---Shows the suggestions for the text (see `suggest`) under the field, on top of the other windows, or none: also when the only one
---is the text itself.
function TextInput:updateSuggestions()
	local root = self:getRoot()
	local items = self.suggest and root and root.focus == self and self.suggest(self.text) or {}
	if #items == 1 and items[1] == self.text then
		items = {}
	end
	if #items == 0 then
		if self.suggestions then
			self.suggestions:close()
		end
		return
	end
	if not root then
		return
	end
	if not self.suggestions then
		self.suggestions = Suggestions(self)
	end
	-- On top of everything, also of a window shown later.
	root.windows:add(self.suggestions, "suggestions")
	self.suggestions:setItems(items)
end

---Puts the suggestion selected in the field, as typed, and closes the list.
function TextInput:acceptSuggestion()
	local suggestions = self.suggestions
	local text = suggestions and suggestions:getSelected()
	if not suggestions or not text then
		return
	end
	suggestions:close()
	self:edit(text, #text)
	suggestions:close()
end

---Sets the text, as the program does: without calling `onChange`, without undoing, and not mixed.
---@param text string The text.
function TextInput:setText(text)
	self.text = text
	self.cursor = #text
	self.anchor = nil
	self.mixed = false
	self.undoStack, self.redoStack = {}, {}
end

---Makes the field stand for several differing values, see the description of the class.
function TextInput:setMixed()
	self:setText("")
	self.mixed = true
end

---Returns the position of the start of the character before the given position, or 0.
---@param text string
---@param position integer
---@return integer
function TextInput.previousChar(text, position)
	local i = position
	while i > 0 do
		i = i - 1
		local byte = text:byte(i + 1)
		if not byte or byte < 0x80 or byte >= 0xC0 then
			return i
		end
	end
	return 0
end

---Returns the position after the character at the given position, or the end of the text.
---@param text string
---@param position integer
---@return integer
function TextInput.nextChar(text, position)
	local i = position + 1
	while i < #text do
		local byte = text:byte(i + 1)
		if byte < 0x80 or byte >= 0xC0 then
			return i
		end
		i = i + 1
	end
	return math.min(i, #text)
end

---Returns the position of the start of the word before the given position: over the spaces, and then the other characters.
---@param text string
---@param position integer
---@return integer
function TextInput.previousWord(text, position)
	local i = position
	while i > 0 and text:sub(i, i):find("%s") do
		i = i - 1
	end
	while i > 0 and not text:sub(i, i):find("%s") do
		i = i - 1
	end
	return i
end

---Returns the position of the end of the word after the given position: over the spaces, and then the other characters.
---@param text string
---@param position integer
---@return integer
function TextInput.nextWord(text, position)
	local i = position
	while i < #text and text:sub(i + 1, i + 1):find("%s") do
		i = i + 1
	end
	while i < #text and not text:sub(i + 1, i + 1):find("%s") do
		i = i + 1
	end
	return i
end

---Returns the number of characters of the given text of UTF-8.
---@param text string
---@return integer
function TextInput.length(text)
	local _, count = text:gsub("[^\128-\191]", "")
	return count
end

---Returns the start and the end of the selection, in bytes, or `nil` if nothing is selected.
---@return integer?, integer?
function TextInput:getSelection()
	if not self.anchor or self.anchor == self.cursor then
		return nil
	end
	return math.min(self.anchor, self.cursor), math.max(self.anchor, self.cursor)
end

---Returns the text selected, or `nil` if nothing is.
---@return string?
function TextInput:getSelectedText()
	local first, last = self:getSelection()
	return first and self.text:sub(first + 1, last)
end

---Moves the cursor to the given position, extending the selection if asked, and otherwise ending it.
---@param position integer The position.
---@param select boolean? Whether to extend the selection.
function TextInput:moveCursor(position, select)
	if select then
		self.anchor = self.anchor or self.cursor
	else
		self.anchor = nil
	end
	self.cursor = math.max(0, math.min(position, #self.text))
end

---Changes the text as the user does: remembers the state before for undoing, ends the mixed state, and calls `onChange`
---if the text has changed.
---@param text string The new text.
---@param cursor integer The new position of the cursor.
function TextInput:edit(text, cursor)
	if text == self.text and not self.mixed then
		self.cursor, self.anchor = cursor, nil
		return
	end
	table.insert(self.undoStack, {text = self.text, cursor = self.cursor})
	if #self.undoStack > TextInput.UNDO_LIMIT then
		table.remove(self.undoStack, 1)
	end
	self.redoStack = {}
	self.text, self.cursor, self.anchor = text, cursor, nil
	self.mixed = false
	if self.changeAction then
		self.changeAction(text)
	end
	self:updateSuggestions()
end

---Puts the given text in place of the selection, or at the cursor; in place of all text of a mixed field. The characters not let in
---by the filter, and the ones over the most characters, are left out, and the ends of lines become spaces.
---@param text string The text.
function TextInput:insert(text)
	text = text:gsub("\r\n", " "):gsub("[\r\n\t]", " ")
	if self.filter then
		local kept = {}
		for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
			if self.filter(char) then
				table.insert(kept, char)
			end
		end
		text = table.concat(kept)
	end
	local before, after
	if self.mixed then
		before, after = "", ""
	else
		local first, last = self:getSelection()
		first, last = first or self.cursor, last or self.cursor
		before, after = self.text:sub(1, first), self.text:sub(last + 1)
	end
	if self.maxLength then
		local room = self.maxLength - TextInput.length(before) - TextInput.length(after)
		local kept, count = {}, 0
		for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
			count = count + 1
			if count > room then
				break
			end
			table.insert(kept, char)
		end
		text = table.concat(kept)
	end
	if text == "" and not self.mixed then
		return
	end
	self:edit(before .. text .. after, #before + #text)
end

---Removes the selection, or what the given function tells from the cursor, e.g. the character before it; all text of a mixed field.
---@param target fun(text: string, position: integer): integer Returns the other end of what is removed.
function TextInput:delete(target)
	if self.mixed then
		self:edit("", 0)
		return
	end
	local first, last = self:getSelection()
	if not first then
		local other = target(self.text, self.cursor)
		first, last = math.min(other, self.cursor), math.max(other, self.cursor)
	end
	if first ~= last then
		self:edit(self.text:sub(1, first) .. self.text:sub(last + 1), first)
	end
end

---Undoes the last change, or redoes the last one undone.
---@param redo boolean? Whether to redo.
function TextInput:undo(redo)
	local from, to = self.undoStack, self.redoStack
	if redo then
		from, to = to, from
	end
	local state = table.remove(from)
	if not state then
		return
	end
	table.insert(to, {text = self.text, cursor = self.cursor})
	self.text, self.cursor, self.anchor = state.text, state.cursor, nil
	if self.changeAction then
		self.changeAction(self.text)
	end
end

---@param key string
---@param modifiers GuiModifiers
---@return boolean?
function TextInput:onKeyPressed(key, modifiers)
	local ctrl, shift = modifiers.ctrl, modifiers.shift
	local text = self.text
	local suggestions = self.suggestions
	if suggestions and suggestions.visible then
		-- The list of the suggestions takes the arrows, Enter and Escape.
		if key == "down" or key == "up" then
			suggestions:move(key == "down" and 1 or -1)
			return true
		elseif key == "pagedown" or key == "pageup" then
			suggestions:move((key == "pagedown" and 1 or -1) * Suggestions.MAX_ROWS)
			return true
		elseif key == "return" or key == "kpenter" then
			self:acceptSuggestion()
			return true
		elseif key == "escape" then
			suggestions:close()
			return true
		end
	end
	if key == "left" then
		self:moveCursor((ctrl and TextInput.previousWord or TextInput.previousChar)(text, self.cursor), shift)
	elseif key == "right" then
		self:moveCursor((ctrl and TextInput.nextWord or TextInput.nextChar)(text, self.cursor), shift)
	elseif key == "home" then
		self:moveCursor(0, shift)
	elseif key == "end" then
		self:moveCursor(#text, shift)
	elseif key == "backspace" then
		self:delete(ctrl and TextInput.previousWord or TextInput.previousChar)
	elseif key == "delete" then
		self:delete(ctrl and TextInput.nextWord or TextInput.nextChar)
	elseif ctrl and key == "a" then
		self.anchor, self.cursor = 0, #text
	elseif ctrl and (key == "c" or key == "x") then
		local selected = self:getSelectedText()
		if selected then
			TextInput.clipboard.set(selected)
			if key == "x" then
				self:delete(function(_, position) return position end)
			end
		end
	elseif ctrl and key == "v" then
		self:insert(TextInput.clipboard.get() or "")
	elseif ctrl and key == "z" then
		self:undo(shift)
	elseif ctrl and key == "y" then
		self:undo(true)
	else
		-- Not taken: e.g. Tab, Enter and Escape go on to the root.
		return nil
	end
	return true
end

---@param text string
function TextInput:onTextInput(text)
	self:insert(text)
	return true
end

function TextInput:onSubmit()
	-- An untouched mixed field writes nothing.
	if not self.mixed and self.submitAction then
		self.submittedText = self.text
		self.submitAction(self.text)
	end
	return true
end

function TextInput:onFocus()
	local success, repeating = pcall(love.keyboard.hasKeyRepeat)
	self.previousKeyRepeat = success and repeating == true
	pcall(love.keyboard.setKeyRepeat, true)
	self.submittedText = self.text
	self:updateSuggestions()
end

function TextInput:onBlur()
	self.anchor = nil
	self.selecting = false
	pcall(love.keyboard.setKeyRepeat, self.previousKeyRepeat)
	if self.submitOnBlur and not self.mixed and self.submitAction and self.text ~= self.submittedText then
		self.submittedText = self.text
		self.submitAction(self.text)
	end
	if self.suggestions then
		self.suggestions:remove()
		self.suggestions = nil
	end
end

---Returns the margin of the text within the field, in pixels.
---@param root GuiRoot
---@return number
function TextInput:getMargin(root)
	return math.floor(root.unit / 4)
end

---Returns the position in the text nearest to the given point on the screen, from its left edge.
---@param x number The point, in pixels.
---@return integer
function TextInput:getPositionAt(x)
	local root = self:getRoot()
	if not root then
		return #self.text
	end
	local font = root:getFont()
	local offset = x - (self.x + self:getMargin(root)) + self.scroll
	local position = 0
	while position < #self.text do
		local next = TextInput.nextChar(self.text, position)
		local left, right = font:getWidth(self.text:sub(1, position)), font:getWidth(self.text:sub(1, next))
		if offset < (left + right) / 2 then
			return position
		end
		position = next
	end
	return #self.text
end

---@param x number
---@param y number
---@param button integer
function TextInput:onMousePressed(x, y, button)
	if button == 1 and not self.mixed then
		local shift = love.keyboard.isDown and love.keyboard.isDown("lshift", "rshift") == true
		self:moveCursor(self:getPositionAt(x), shift)
		self.anchor = self.anchor or self.cursor
		self.selecting = true
	end
	return true
end

---@param x number
---@param y number
function TextInput:onDrag(x, y)
	if self.selecting then
		self.cursor = self:getPositionAt(x)
	end
	return true
end

function TextInput:onPressEnd()
	self.selecting = false
end

---Selects the word under the mouse.
---@param x number
function TextInput:onDoubleClick(x)
	if self.mixed then
		return true
	end
	local position = self:getPositionAt(x)
	local first, last = TextInput.previousWord(self.text, position), TextInput.nextWord(self.text, position)
	-- Within a word: from its start to its end, not over the spaces before it.
	if position > 0 and not self.text:sub(position, position):find("%s") then
		first = position
		while first > 0 and not self.text:sub(first, first):find("%s") do
			first = first - 1
		end
	end
	self.anchor, self.cursor = first, last
	return true
end

---Scrolls the text so that the cursor is within the field.
---@param font love.Font The font.
---@param inner number The width of the field without its margins.
function TextInput:scrollToCursor(font, inner)
	local cursorX = font:getWidth(self.text:sub(1, self.cursor))
	if cursorX - self.scroll > inner then
		self.scroll = cursorX - inner
	elseif cursorX - self.scroll < 0 then
		self.scroll = cursorX
	end
	self.scroll = math.max(0, math.min(self.scroll, math.max(font:getWidth(self.text) - inner, 0)))
end

---@param root GuiRoot
function TextInput:draw(root)
	local focused = root.focus == self
	local enabled = self:isEnabled()
	if self.suggestions and self.suggestions.visible then
		self.suggestions:place()
	end
	root.theme:drawSlice(focused and {"input_focus", "input"} or {"input"}, self.x, self.y, self.w, self.h, root:getPixelScale())
	local font = root:getFont()
	local margin = self:getMargin(root)
	local inner = self.w - margin * 2
	local textY = math.floor(self.y + (self.h - font:getHeight()) / 2 + 0.5)
	love.graphics.setFont(font)
	-- Within the field only.
	local sx, sy, sw, sh = love.graphics.getScissor()
	love.graphics.intersectScissor(self.x + margin, self.y, math.max(inner, 0), self.h)
	if self.mixed then
		self.scroll = 0
		love.graphics.setColor(root.theme:getColor("textDisabled"))
		love.graphics.print(TextInput.MIXED_TEXT, self.x + margin, textY)
	else
		self:scrollToCursor(font, inner)
		local left = self.x + margin - self.scroll
		local first, last = self:getSelection()
		if first and last and focused then
			love.graphics.setColor(root.theme:getColor("selection"))
			local x1, x2 = font:getWidth(self.text:sub(1, first)), font:getWidth(self.text:sub(1, last))
			love.graphics.rectangle("fill", left + x1, textY, x2 - x1, font:getHeight())
		end
		if self.text == "" and self.placeholder then
			love.graphics.setColor(root.theme:getColor("textDisabled"))
			love.graphics.print(self.placeholder, math.floor(left + 0.5), textY)
		end
		love.graphics.setColor(root.theme:getColor(enabled and "text" or "textDisabled"))
		love.graphics.print(self.text, math.floor(left + 0.5), textY)
		-- The cursor, blinking.
		if focused and root.time % 1 < 0.5 then
			local cursorX = math.floor(left + font:getWidth(self.text:sub(1, self.cursor)) + 0.5)
			love.graphics.rectangle("fill", cursorX, textY, 1, font:getHeight())
		end
	end
	love.graphics.setScissor(sx, sy, sw, sh)
end

return TextInput
