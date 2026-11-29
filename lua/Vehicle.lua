local Class = require("lua.core.class")

---@class Vehicle : Class
---@overload fun(id: string): Vehicle
local Vehicle = Class:derive("Vehicle")

---Creates a Vehicle.
---@param id string The vehicle ID.
function Vehicle:new(id)
    self.id = id
    ---@type string?
    self.timetableID = nil -- The train number of this vehicle's timetable, if any.
end

---Sets the timetable of this vehicle.
---@param timetableID string? The train number of the timetable, or `nil` if the vehicle has no timetable.
function Vehicle:setTimetable(timetableID)
    self.timetableID = timetableID
end

---Returns the timetable of this vehicle, or `nil` if it has no timetable.
---@return Timetable?
function Vehicle:getTimetable()
    return _Obj:getTimetable(self.timetableID)
end

return Vehicle