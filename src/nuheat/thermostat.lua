--- Nuheat thermostat state model: the v2 device object as the thermostat shows it, and the device object the
--- account writes for a thermostat command.
---
--- Pure logic (no C4 or HTTP side effects), so it is unit-testable. The device object is the one nuheat.client
--- builds from the OpenAPI's ThermostatModel.

require("lib.utils") -- tofinite

local M = {}

--- Nuheat wire temperatures are Celsius × 100 (hundredths of a degree C).
local NUHEAT_SCALE = 100
--- OpenAPI v2 thermostat mode: follow the schedule, hold until the next
--- schedule event (or a holdUntil within 24 hours), or Manual, which holds
--- indefinitely and is the API's permanent hold.
M.MODE = { AUTO = 1, HOLD = 2, MANUAL = 3 }
--- Standby (Off) is Manual at the 5.00 °C minimum (== 500), as Chemelex
--- documents it; the Nuheat app shows that as Standby.
M.OFF_SENTINEL = 500
--- Setpoint bounds. The OpenAPI reports none, so these are Nuheat's floor
--- range: 5–40 °C / 41–104 °F.
M.MIN_C, M.MAX_C = 5, 40
--- The hold modes: "Until Next" holds until the next schedule event, "Permanent" holds indefinitely.
M.HOLD_MODES = { "Off", "Until Next", "Permanent" }

--- Hold mode -> schedule mode. "Off" resumes the schedule (Auto).
local HOLD_TO_MODE = {
  ["Off"] = M.MODE.AUTO,
  ["Until Next"] = M.MODE.HOLD,
  ["Permanent"] = M.MODE.MANUAL,
}

--- Converts a Nuheat wire value to Celsius.
--- @param n any Nuheat wire value (°C × 100)
--- @return number|nil celsius
function M.nuheatToC(n)
  local v = tofinite(n)
  if v == nil then
    return nil
  end
  return v / NUHEAT_SCALE
end

--- Converts Celsius to a Nuheat wire value.
--- @param c number Celsius
--- @return integer nuheat Wire value (°C × 100, rounded)
function M.cToNuheat(c)
  return math.floor(c * NUHEAT_SCALE + 0.5)
end

--- A thermostat's display name: its Nuheat name, or its serial number.
--- @param v table Device object from nuheat.client.
--- @return string
function M.displayName(v)
  return type(v.Room) == "string" and v.Room ~= "" and v.Room or ("Nuheat " .. tostring(v.SerialNumber))
end

--- Whether the device is in Standby: Manual at the minimum.
--- @param v table Device object.
--- @return boolean
function M.isOff(v)
  return tonumber(v.Mode) == M.MODE.MANUAL and tonumber(v.SetPointTemp) == M.OFF_SENTINEL
end

--- The device's state as the thermostat shows it. Standby is Off, with no hold; Hold is Until Next and Manual
--- is Permanent.
--- @param v table Device object.
--- @return ThermostatReport
function M.report(v)
  local mode = tonumber(v.Mode)
  local off = M.isOff(v)
  local hold = "Off"
  if mode == M.MODE.HOLD then
    hold = "Until Next"
  elseif mode == M.MODE.MANUAL and not off then
    hold = "Permanent"
  end
  --- @type ThermostatReport
  return {
    kind = "push",
    temperature = M.nuheatToC(v.Temperature),
    heat = M.nuheatToC(v.SetPointTemp),
    hvacMode = off and "Off" or "Heat",
    holdMode = hold,
    hvacState = v.Heating == true and "Heat" or "Off",
  }
end

--- The device object that applies a state command, built on the one last handed over. Off is Standby; Heat
--- resumes the schedule; a setpoint holds until the next schedule event, or keeps a permanent hold at the new
--- temperature, and from Standby it turns heating back on; a hold mode holds the setpoint shown.
--- @param base table The device object as last handed over.
--- @param cmd ThermostatCommand
--- @return table|nil settings Nil when the command sets nothing the device takes.
function M.write(base, cmd)
  local out = {}
  for k, v in pairs(base) do
    out[k] = v
  end
  out.HoldUntil = nil
  local sets = cmd.sets or {}
  local heat = tofinite(cmd.heat)
  local setpoint = heat and M.cToNuheat(heat) or nil
  if sets.hvacMode and cmd.hvacMode == "Off" then
    out.Mode, out.SetPointTemp = M.MODE.MANUAL, M.OFF_SENTINEL
  elseif sets.heat and setpoint then
    out.Mode = cmd.holdMode == "Permanent" and M.MODE.MANUAL or M.MODE.HOLD
    out.SetPointTemp = setpoint
  elseif sets.holdMode and HOLD_TO_MODE[cmd.holdMode] then
    out.Mode = HOLD_TO_MODE[cmd.holdMode]
    if out.Mode ~= M.MODE.AUTO then
      if not setpoint then
        return nil
      end
      out.SetPointTemp = setpoint
    end
  elseif sets.hvacMode and cmd.hvacMode == "Heat" then
    out.Mode = M.MODE.AUTO
  else
    return nil
  end
  return out
end

return M
