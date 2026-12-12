local Class = require("lua.core.class")

---@class Track
local Track = Class:derive("Track")

---Creates a track.
---@param id string Full track name, e.g. `"sta1_Iz1"`.
function Track:new(id)
	self.id = id
	self.occupied = false
	self.reserved = false
	---@type Semaphore?
	self.semaphore = nil
	---@type table<string, integer>
	self.vehicles = {}
	---The length of the isolated circuit of this track in meters, as the simulator gives it, if it does (since protocol 5.16).
	---@type number?
	self.simLength = nil
	---Whether the simulator has an isolated circuit of this track, i.e. one with a track of the scenery in it, as it tells the server
	---(since protocol 5.16; a server which tells about all the tracks of the schematics asks for each one), or `nil` if it is not known.
	---Without one, no train is ever seen on this track.
	---@type boolean?
	self.simCircuit = nil
end

function Track:__tostring()
	return string.format("T[%s : occupied=%s reserved=%s]", self.id, self.occupied, self.reserved)
end

---Returns whether this track is neither reserved nor occupied.
---@return boolean
function Track:isClear()
	return not (self.occupied or self.reserved)
end

function Track:setOccupied(occupied)
	self.occupied = occupied
end

function Track:setReserved(reserved)
	self.reserved = reserved
end

function Track:incVehicle(vehicle)
	self.vehicles[vehicle] = (self.vehicles[vehicle] or 0) + 1
end

function Track:decVehicle(vehicle)
	if not self.vehicles[vehicle] then
		-- The server and the client counts have diverged. Nothing to remove.
		return
	end
	self.vehicles[vehicle] = self.vehicles[vehicle] > 1 and self.vehicles[vehicle] - 1 or nil
end

---Assigns or unassigns this Track from a semaphore.
---@param semaphore Semaphore? Which Semaphore this Track should belong to right now.
function Track:setSemaphore(semaphore)
	self.semaphore = semaphore
end

return Track