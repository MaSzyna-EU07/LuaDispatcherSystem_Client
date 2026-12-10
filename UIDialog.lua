local Class = require("lua.core.class")
local Dialog = require("gui.Dialog")

---A dialog asking the user to choose: a title, up to two lines of text, and up to three buttons, given each time it is shown, over the whole
---interface, which takes neither the mouse nor the keys until a button is chosen (see `GuiDialog`).
---@class UIDialog : Class
---@overload fun(ui): UIDialog
local UIDialog = Class:derive("UIDialog")

---A button of a dialog: its text, and what it does. If the action returns `false`, the dialog stays open.
---@alias UIDialogButton GuiDialogButton

---Constructs the dialog, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UIDialog:new(ui)
	self.ui = ui
	self.dialog = ui.root.windows:add(Dialog(), "dialog")
end

---Shows this dialog with the given title, text and buttons, with the focus.
---@param title string The title of the window.
---@param lines string[] Up to two lines of text.
---@param choices UIDialogButton[] Up to three buttons, from the left. One is put in the middle, two at the sides.
function UIDialog:show(title, lines, choices)
	self.ui:unfocus()
	self.dialog:show(title, lines, choices)
end

---Hides this dialog.
function UIDialog:hide()
	self.dialog:hide()
end

---Returns whether this dialog is shown.
---@return boolean
function UIDialog:isShown()
	return self.dialog.visible
end

---Does what the given button of this dialog does, and closes the dialog, unless the action has returned `false`.
---@param index integer The place of the button, from the left.
function UIDialog:choose(index)
	self.dialog:choose(index)
end

return UIDialog
