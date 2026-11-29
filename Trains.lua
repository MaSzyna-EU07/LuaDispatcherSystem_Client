local Class = require("lua.core.class")
local Train = require("Train")

---@class Trains : Class
---@overload fun(): Trains
local Trains = Class:derive("Trains")

---Creates a list of trains.
function Trains:new()
    ---@type table<string, Train>
    self.trains = {}
end

---Removes all trains. Called when the connection with the server is (re)initialized.
function Trains:clear()
    self.trains = {}
end

---Adds a train with the specified ID, if it does not exist yet, and returns it.
---@param id string The train ID.
---@return Train
function Trains:addTrain(id)
    self.trains[id] = self.trains[id] or Train(id)
    return self.trains[id]
end

---Returns a train with the specified ID.
---@param id string? The train ID.
---@return Train?
function Trains:getTrain(id)
    return id and self.trains[id]
end

---Returns a list of trains going through the specified station, in the order of their departure.
---@param station string The station name.
---@return Train[]
function Trains:getTrainList(station)
    local trains = {}
    for id, train in pairs(self.trains) do
        if train:hasStation(station) then
            table.insert(trains, train)
        end
        -- TODO: Sort in order of their departure time.
        -- TODO: A train should be able to appear several times on this list if it has multiple stops on the same station.
    end
    return trains
end

return Trains