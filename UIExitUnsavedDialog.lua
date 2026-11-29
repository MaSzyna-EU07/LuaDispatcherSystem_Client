local Class = require("lua.core.class")

---@class UIExitUnsavedDialog : Class
---@overload fun(ui): UIExitUnsavedDialog
local UIExitUnsavedDialog = Class:derive("UIExitUnsavedDialog")

---Constructs the UI exit confirmation dialog.
---@param ui UI UI which owns this window.
function UIExitUnsavedDialog:new(ui)
    self.ui = ui

    self.window = self.ui:createCenteredWindow("eud", "Wyjście", 18, 6)
	self.ui:addLabel("eud", nil, "Czy chcesz zapisać projekt?", 2, 1, 14, 1)
	self.ui:addLabel("eud", nil, "Niezapisane zmiany zostaną utracone.", 2, 2, 14, 1)
	self.ui:addButton("eud", "bYes", "Zapisz", 2, 4, 4, 1, self, self.saveAndExit)
	self.ui:addButton("eud", "bNo", "Nie zapisuj", 7, 4, 4, 1, self, self.dontSaveAndExit)
	self.ui:addButton("eud", "bCancel", "Anuluj", 12, 4, 4, 1, self, self.cancel)
end

---Shows this window.
function UIExitUnsavedDialog:show()
	self.window:show()
	self.window:setlevel()
end

---Hides this window.
function UIExitUnsavedDialog:hide()
    self.window:hide()
end

function UIExitUnsavedDialog:saveAndExit()
	_Commands:exitUnsavedSave()
end

function UIExitUnsavedDialog:dontSaveAndExit()
	_Commands:exitUnsavedDontSave()
end

function UIExitUnsavedDialog:cancel()
	self:hide()
end

return UIExitUnsavedDialog