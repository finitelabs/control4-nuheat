--- The nuheat_thermostat conformance rigs: the driver as it ships, behind a fake of the account binding alone.
--- Each rig is a Nuheat thermostat as the account driver relays it: the account writes each command to the cloud,
--- reads the thermostat back a while after, and hands the device object down on every read.

local Rig = require("thermostat_rig")
local Nuheat = require("nuheat.thermostat")
local constants = require("constants")

local ROOT = (debug.getinfo(1, "S").source:match("^@(.*)/") or ".") .. "/.."
local ACCOUNT = 5002
local CMD = constants.CMD
local MODE = Nuheat.MODE
-- The account answers a refresh at once, with the thermostat it last read.
local ANSWER_MS = 50
-- The account reads a thermostat back this long after writing it.
local READBACK_MS = 5000
-- The setpoint the thermostat's own schedule runs at.
local SCHEDULE_C = 21.5

--- @class NuheatRigCloud
--- @field applyMs integer How long after a write the cloud shows it.
--- @field drops integer How many writes the cloud drops before it takes one.
--- @field offline boolean A lost connection is the thermostat reported offline, not the account's goOffline.

--- @type NuheatRigCloud
local PROMPT = { applyMs = 1000, drops = 0, offline = false }
--- @type NuheatRigCloud
local DROPPING = { applyMs = 3000, drops = 1, offline = true }

--- A fake thermostat behind the driver's account binding.
--- @param h ThermostatRigHarness
--- @param cloud NuheatRigCloud
--- @param state ThermostatRigState
--- @return ThermostatRigDevice
local function device(h, cloud, state)
  local d = {
    SerialNumber = "1234567",
    Room = "Primary Bath",
    Online = true,
    Heating = true,
    Temperature = Nuheat.cToNuheat(state.temperature or 20.5),
    SetPointTemp = Nuheat.cToNuheat(state.heat or SCHEDULE_C),
    Mode = MODE.AUTO,
  }
  if state.hvacMode == "Off" then
    d.Mode, d.SetPointTemp = MODE.MANUAL, Nuheat.OFF_SENTINEL
  end
  local connected = true
  local dropsLeft = cloud.drops

  local function handOver()
    if connected then
      ReceivedFromProxy(ACCOUNT, CMD.UPDATE_THERMOSTAT, { JSON = JSON:encode(d) })
    end
  end

  local function authStatus()
    if connected then
      ReceivedFromProxy(ACCOUNT, CMD.AUTH_STATUS, { LINKED = "true", STATUS = "Linked", LINK = "" })
    end
  end

  --- @param settings table
  local function write(settings)
    if dropsLeft > 0 then
      dropsLeft = dropsLeft - 1
    else
      h.clock.at(cloud.applyMs, function()
        d.Mode = tonumber(settings.Mode)
        if d.Mode == MODE.AUTO then
          d.SetPointTemp = Nuheat.cToNuheat(SCHEDULE_C)
        else
          local c = math.max(Nuheat.MIN_C, math.min(Nuheat.MAX_C, tonumber(settings.SetPointTemp) / 100))
          d.SetPointTemp = Nuheat.cToNuheat(c)
        end
      end)
    end
    h.clock.at(READBACK_MS, handOver)
  end

  local prior = C4.SendToProxy
  C4.SendToProxy = function(self, id, cmd, params, ...)
    if tonumber(id) == ACCOUNT then
      if not connected then
        return
      end
      if cmd == CMD.SET_THERMOSTAT then
        write(JSON:decode(params.JSON))
      elseif cmd == CMD.REFRESH_THERMOSTAT then
        h.clock.at(ANSWER_MS, function()
          handOver()
          authStatus()
        end)
      end
      return
    end
    return prior(self, id, cmd, params, ...)
  end

  --- @type ThermostatRigDevice
  local fake = {}

  function fake.state()
    return {
      temperature = Nuheat.nuheatToC(d.Temperature),
      hvacMode = Nuheat.isOff(d) and "Off" or "Heat",
      heat = Nuheat.nuheatToC(d.SetPointTemp),
    }
  end

  function fake.set(change)
    if change.temperature then
      d.Temperature = Nuheat.cToNuheat(change.temperature)
    end
    if change.hvacMode == "Off" then
      d.Mode, d.SetPointTemp = MODE.MANUAL, Nuheat.OFF_SENTINEL
    elseif change.hvacMode == "Heat" then
      d.Mode, d.SetPointTemp = MODE.AUTO, Nuheat.cToNuheat(SCHEDULE_C)
    end
    if change.heat then
      d.Mode, d.SetPointTemp = MODE.HOLD, Nuheat.cToNuheat(change.heat)
    end
    h.clock.at(ANSWER_MS, handOver)
  end

  function fake.drop()
    if cloud.offline then
      d.Online = false
      handOver()
      connected = false
    else
      ReceivedFromProxy(ACCOUNT, CMD.GO_OFFLINE, {})
      connected = false
    end
  end

  function fake.back()
    connected = true
    d.Online = true
    h.clock.at(ANSWER_MS, function()
      handOver()
      authStatus()
    end)
  end

  return fake
end

--- A rig for one cloud. OnDriverInit is not called: its --#ifdef DRIVERCENTRAL arms are plain comments in
--- unpreprocessed source, so both would run and need the cloud client.
--- @param name string
--- @param cloud NuheatRigCloud
--- @return ThermostatRig
local function rig(name, cloud)
  --- @type ThermostatRig
  local r = { name = name, settleMs = READBACK_MS + cloud.drops * 12000 + cloud.applyMs + 1000 }
  function r.load(h, state)
    local fake = device(h, cloud, state or {})
    dofile(ROOT .. "/drivers/nuheat_thermostat/driver.lua")
    ShimLateInit()
    return fake
  end
  return r
end

return {
  version = Rig.VERSION,
  rigs = {
    nuheat_thermostat = {
      rig("a thermostat whose cloud takes each write", PROMPT),
      rig("a thermostat whose cloud drops a write and reports it offline", DROPPING),
    },
  },
}
