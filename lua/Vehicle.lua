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
    ---The name of this vehicle in the scenery, e.g. `"754_028-9'17"`, if the server has told it.
    ---@type string?
    self.sceneryName = nil
    ---The driver's cabs of this vehicle at its front end and at its rear end, and the end of the cab its driver sits in, if the server has told them.
    ---@type {front: boolean, rear: boolean, occupied: integer?}?
    self.cabs = nil
end

---Sets the driver's cabs of this vehicle, see `cabs`.
---@param front boolean Whether it has a cab at its front end.
---@param rear boolean Whether it has a cab at its rear end.
---@param occupied integer? The end of the cab its driver sits in: `0` the front, `1` the rear, `nil` for none.
function Vehicle:setCabs(front, rear, occupied)
    self.cabs = {front = front, rear = rear, occupied = occupied}
end

---Sets the name of this vehicle in the scenery.
---@param name string The name.
function Vehicle:setSceneryName(name)
    self.sceneryName = name
end

---Returns how this vehicle is shown: its name in the scenery if it is known, otherwise its ID.
---@return string
function Vehicle:getDisplayName()
    return self.sceneryName or self.id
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