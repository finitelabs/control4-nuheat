-- nuheat.thermostat's mapping between the v2 device object and the thermostat: the state a device object
-- reports (Off is Standby, Manual at 5 C) and the device object each command writes.
--
-- Run from the driver root:
--   make test
-- or:
--   ./test/run_test.sh test_thermostat.lua

local T = require("testlib")

require("c4_shim")
local Nuheat = require("nuheat.thermostat")

local MODE = Nuheat.MODE

local function device(overrides)
  local d = { SerialNumber = "1", Room = "Kitchen", Temperature = 2378, SetPointTemp = 2333, Mode = MODE.AUTO }
  for k, v in pairs(overrides or {}) do
    d[k] = v
  end
  return d
end

--- A state command as the library sends it: every aspect the thermostat has, with `sets` naming the changed ones.
local function command(sets, values)
  local cmd = { id = 1, kind = "state", sets = {}, hvacMode = "Heat", holdMode = "Off", heat = 23.5 }
  for _, aspect in ipairs(sets) do
    cmd.sets[aspect] = true
  end
  for k, v in pairs(values or {}) do
    cmd[k] = v
  end
  return cmd
end

T.section("the state a device object reports")
local r = Nuheat.report(device({ Heating = true }))
T.eq("temperature in C", r.temperature, 23.78)
T.eq("setpoint in C", r.heat, 23.33)
T.eq("Auto is Heat", r.hvacMode, "Heat")
T.eq("with no hold", r.holdMode, "Off")
T.eq("heating", r.hvacState, "Heat")
T.eq("idle is Off", Nuheat.report(device()).hvacState, "Off")
T.eq("Hold is Until Next", Nuheat.report(device({ Mode = MODE.HOLD })).holdMode, "Until Next")
T.eq("Manual is Permanent", Nuheat.report(device({ Mode = MODE.MANUAL })).holdMode, "Permanent")
local standby = Nuheat.report(device({ Mode = MODE.MANUAL, SetPointTemp = 500 }))
T.eq("Manual at 5 C is Standby, shown as Off", standby.hvacMode, "Off")
T.eq("and not a Permanent hold", standby.holdMode, "Off")
T.eq("a hold at 5 C is not Standby", Nuheat.report(device({ Mode = MODE.HOLD, SetPointTemp = 500 })).hvacMode, "Heat")
local bare = Nuheat.report(device({ Temperature = "n/a", SetPointTemp = "n/a" }))
T.eq("a missing temperature is not carried", bare.temperature, nil)
T.eq("nor a missing setpoint", bare.heat, nil)

T.section("a setpoint")
local w = Nuheat.write(device({ HoldUntil = "2026-12-03T10:00:00" }), command({ "heat" }, { heat = 25.5 }))
T.eq("in hundredths", w.SetPointTemp, 2550)
T.eq("holds until the next schedule event", w.Mode, MODE.HOLD)
T.eq("with no end time", w.HoldUntil, nil)
T.eq("on the device object as handed over", w.Room, "Kitchen")
T.eq(
  "keeps a permanent hold",
  Nuheat.write(device({ Mode = MODE.MANUAL }), command({ "heat" }, { holdMode = "Permanent", heat = 25 })).Mode,
  MODE.MANUAL
)
local fromStandby =
  Nuheat.write(device({ Mode = MODE.MANUAL, SetPointTemp = 500 }), command({ "heat" }, { hvacMode = "Off", heat = 25 }))
T.eq("from Standby it holds, turning heat back on", fromStandby.Mode, MODE.HOLD)
T.eq("at the new setpoint", fromStandby.SetPointTemp, 2500)
local base = device()
Nuheat.write(base, command({ "heat" }, { heat = 30 }))
T.eq("the device object handed over is left as it was", base.SetPointTemp, 2333)

T.section("a hold mode")
T.eq("Off resumes the schedule", Nuheat.write(device(), command({ "holdMode" }, { holdMode = "Off" })).Mode, MODE.AUTO)
local untilNext = Nuheat.write(device(), command({ "holdMode" }, { holdMode = "Until Next", heat = 22 }))
T.eq("Until Next is Hold", untilNext.Mode, MODE.HOLD)
T.eq("at the setpoint shown", untilNext.SetPointTemp, 2200)
T.eq(
  "Permanent is Manual",
  Nuheat.write(device(), command({ "holdMode" }, { holdMode = "Permanent" })).Mode,
  MODE.MANUAL
)
local noSetpoint = command({ "holdMode" }, { holdMode = "Until Next" })
noSetpoint.heat = nil
T.eq("a hold with no setpoint to hold writes nothing", Nuheat.write(device(), noSetpoint), nil)
T.eq("an unknown hold writes nothing", Nuheat.write(device(), command({ "holdMode" }, { holdMode = "Vacation" })), nil)

T.section("an HVAC mode")
local off = Nuheat.write(device(), command({ "hvacMode" }, { hvacMode = "Off" }))
T.eq("Off is Manual", off.Mode, MODE.MANUAL)
T.eq("at 5 C", off.SetPointTemp, Nuheat.OFF_SENTINEL)
T.eq("Heat resumes the schedule", Nuheat.write(off, command({ "hvacMode" }, { hvacMode = "Heat" })).Mode, MODE.AUTO)
T.eq("a command that sets nothing writes nothing", Nuheat.write(device(), command({})), nil)

T.section("displayName")
T.eq("the Nuheat name", Nuheat.displayName({ Room = "Kitchen", SerialNumber = 111 }), "Kitchen")
T.eq("the serial when unnamed", Nuheat.displayName({ Room = "", SerialNumber = 111 }), "Nuheat 111")
T.eq("the serial when missing", Nuheat.displayName({ SerialNumber = 111 }), "Nuheat 111")

T.finish()
