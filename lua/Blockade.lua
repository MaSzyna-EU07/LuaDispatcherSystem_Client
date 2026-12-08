local Class = require("lua.core.class")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")

---Represents a blockade (C, Eap or Eac (SBL)) between two stations.
---@class Blockade : Class
---@overload fun(id: string, data: BlockadeData): Blockade
local Blockade = Class:derive("Blockade")

---@alias BlockadeBlockData {track: Track, semaphore: Semaphore?, semaphoreN: Semaphore?}
---@alias BlockadeData {type: "sbl", bidirectional: boolean, blocks: BlockadeBlockData[]}

---Creates a new Blockade.
---@param id string The blockade ID.
---@param data BlockadeData The blockade data.
function Blockade:new(id, data)
    self.id = id
    self.direction = BlockadeDirection.FORWARD
    ---Whether the track of this blockade is closed, so that the server lets no train onto it.
    self.closed = false
    ---The trains admitted onto the closed track of this blockade, e.g. work trains (since protocol 5.17).
    ---@type string[]
    self.admitted = {}
end

---Sets the direction on this blockade.
---@param direction BlockadeDirection The new blockade direction.
function Blockade:setDirection(direction)
    self.direction = direction
end

---Sets whether the track of this blockade is closed.
---@param closed boolean Whether it is closed.
function Blockade:setClosed(closed)
    self.closed = closed
end

---Sets the trains admitted onto the closed track of this blockade.
---@param timetableIDs string[] The timetable IDs of the trains.
function Blockade:setAdmitted(timetableIDs)
    self.admitted = timetableIDs
end

return Blockade