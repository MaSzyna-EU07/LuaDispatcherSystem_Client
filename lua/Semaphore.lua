local Class = require("lua.core.class")
local SemaphoreType = require("lua.core.Enums.SemaphoreType")
local Speed = require("lua.core.Enums.Speed")
local SpeedUtils = require("lua.core.Utils.SpeedUtils")

---@class Semaphore
local Semaphore = Class:derive("Semaphore")

---Creates a semaphore.
---@param id string Full semaphore name, e.g. `"sta1_C"`.
---@param data table The semaphore data, loaded from the file.
function Semaphore:new(id, data)
	self.id = id
	self.type = data.type or SemaphoreType.SEM
	---The next semaphore or the speed on it, or `nil` if it is not known.
	---@type Semaphore|integer?
	self.next = Speed.STOP
	self.speed = self:getStopSpeed()
	self.image = self.speed == Speed.STOP and "s1" or "ms1"
	---@type boolean
	self.w24 = false
	---@type boolean?
	self.w26 = nil
	---Whether the scenery has an event for any image of this semaphore which lets a train go past it, once known, see `:canShowProceed()`.
	---@type boolean?
	self.proceedEvents = nil
end

function Semaphore:__tostring()
	return string.format("S[%s : image=%s]", self.id, self.image)
end

---Returns whether the scenery has an event for any image of this semaphore which lets a train go past it (see `SpeedUtils.getProceedImages()`),
---as the server has asked the simulator (see `Objects.simEvents`): `false` once it has been told that there is none, e.g. as the semaphore
---is drawn with a wrong ID, so that it cannot show a signal to go on in the simulator, or `nil` if that is not known. Once known, it is kept,
---as the events of the scenery do not change during a session.
---@param shape boolean? Whether it is a shape semaphore (`Tile.semaphoreShape`).
---@return boolean?
function Semaphore:canShowProceed(shape)
	if self.proceedEvents ~= nil then
		return self.proceedEvents
	end
	local key = _Utils.deviceKey(self.id)
	for i, image in ipairs(SpeedUtils.getProceedImages(self.type == SemaphoreType.TM, shape)) do
		local exists = _Obj.simEvents[key .. "_" .. image]
		if exists then
			self.proceedEvents = true
			return true
		elseif exists == nil then
			return nil
		end
	end
	self.proceedEvents = false
	return false
end

---Sets the speed on this semaphore.
---@param speed integer Speed on this semaphore.
function Semaphore:setSpeed(speed)
	self.speed = speed
end

---Sets the next semaphore, if any.
---@param next Semaphore|Speed|integer? The next semaphore or the speed on it, or `nil` if it is not known.
function Semaphore:setNext(next)
	self.next = next
end

---Sets the image on this semaphore.
---@param image string The semaphore image.
function Semaphore:setImage(image)
	self.image = image
end

---Sets whether this semaphore shows the W24 sign, as the server has sent it (`SET_SEMAPHORE_SIGNS`).
---@param w24 boolean Whether the semaphore shows the W24 sign.
function Semaphore:setW24(w24)
	self.w24 = w24
end

---Sets the tracks the route from this semaphore leads to out of the schematic, shown by the W26 sign, as the server has sent it
---(`SET_SEMAPHORE_SIGNS`), see `Itinerary.w26`.
---@param w26 boolean? `true` for suburban tracks, `false` for long-distance ones, `nil` if the route does not lead out of the schematic.
function Semaphore:setW26(w26)
	self.w26 = w26
end

---Returns the stop speed, `Ms1` if this is a shunting semaphore, or `S1` otherwise.
---@private
---@return Speed
function Semaphore:getStopSpeed()
	return self.type == SemaphoreType.TM and Speed.MS1 or Speed.STOP
end

---Returns whether this semaphore is currently displaying a stop signal.
---@return boolean
function Semaphore:isStop()
	return self.speed == Speed.STOP or self.speed == Speed.S1A or self.speed == Speed.MS1
end

---Returns whether this semaphore is currently not displaying anything.
---@return boolean
function Semaphore:isDim()
	return self.speed == Speed.DIM
end

return Semaphore