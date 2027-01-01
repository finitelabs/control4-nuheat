-- Tests for drivers/nuheat_thermostat/driver.lua: the thermostat companion as an adapter over the account binding,
-- then Auto Rename Driver naming it after its thermostat in the Nuheat app.
--
-- Run from the driver root:
--   make test
-- or:
--   ./test/run_test.sh test_nuheat_thermostat_driver.lua

local T = require("testlib")

require("c4_shim")

-- Tests for drivers/nuheat_thermostat/driver.lua as an adapter over the account binding: a handoff shown as the
-- thermostat and its properties, each command written up to the account on the device object as handed over, a
-- read the cloud has not caught up with, a thermostat the cloud reports offline, the account's goOffline, the
-- Nuheat Account extras and Get Link with or without a thermostat, and the account unbound and bound again. The conformance run covers what
-- the thermostat library does with the proxy.
do
  T.section("the companion loads and waits for the account")
  local F = require("c4_fixtures")

  local root = F.repoRoot()
  local xml = assert(io.open(root .. "/drivers/nuheat_thermostat/driver.xml")):read("*a")
  F.seedProperties(xml)
  F.answerConfig(xml)

  local clock = F.virtualClock()

  local PROXY, ACCOUNT = 5001, 5002

  local proxied = {}
  function C4:SendToProxy(idBinding, command, params)
    proxied[#proxied + 1] = { id = idBinding, command = command, params = params or {} }
  end
  local function sentTo(id)
    local out = {}
    for _, p in ipairs(proxied) do
      if p.id == id then
        out[#out + 1] = p.command
      end
    end
    return out
  end
  local function last(id, command)
    for i = #proxied, 1, -1 do
      if proxied[i].id == id and proxied[i].command == command then
        return proxied[i].params
      end
    end
  end
  --- The device object last written up to the account.
  local function written()
    local params = last(ACCOUNT, "setThermostat")
    return params and JSON:decode(params.JSON)
  end
  local function writes()
    local n = 0
    for _, command in ipairs(sentTo(ACCOUNT)) do
      if command == "setThermostat" then
        n = n + 1
      end
    end
    return n
  end

  local updates = {}
  function C4:UpdateProperty(name, value)
    updates[name] = value
    Properties[name] = value
  end

  local ok, err = T.capture(function()
    F.dofileBuild(root .. "/drivers/nuheat_thermostat/driver.lua", "oss")
    OnDriverInit()
    ShimLateInit()
  end)
  T.truthy("loads and starts", ok, err)
  T.eq("waits for the account", updates["Driver Status"], "Waiting for thermostat")
  T.eq("and asks it for the thermostat", sentTo(ACCOUNT), { "refreshThermostat" })

  local function device(over)
    local d = {
      SerialNumber = "1234567",
      Room = "Primary Bath",
      Online = true,
      Heating = true,
      Temperature = 2150,
      SetPointTemp = 2200,
      Mode = 1,
    }
    for k, v in pairs(over or {}) do
      d[k] = v
    end
    return d
  end
  local function handOver(d)
    ReceivedFromProxy(ACCOUNT, "updateThermostat", { JSON = JSON:encode(d) })
  end
  local function auth(linked, status, link, reminders)
    ReceivedFromProxy(
      ACCOUNT,
      "authStatus",
      { LINKED = tostring(linked), STATUS = status, LINK = link or "", REMINDERS = reminders }
    )
  end

  --- The attributes of the object with `id` in an extras XML string.
  local function object(x, id)
    return x:match('<object id="' .. id .. '"([^>]*)/>') or ""
  end

  T.section("the account's section shows before any thermostat is handed over")
  T.contains(
    "the Nuheat Account extras",
    (last(PROXY, "EXTRAS_SETUP_CHANGED") or {}).XML or "",
    '<section label="Nuheat Account">'
  )
  T.contains(
    "waiting for the account",
    object((last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or "", "NuheatAccountStatus"),
    'value="Waiting for the Nuheat account driver"'
  )
  T.eq("the banner points to Extras", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "Sign in to Nuheat from Extras" })
  proxied = {}
  auth(false, "Signed out")
  T.contains(
    "the account's status",
    object((last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or "", "NuheatAccountStatus"),
    'value="Signed out"'
  )
  T.contains(
    "Get Link shown",
    object((last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or "", "LinkNuheatAccount"),
    'hidden="False"'
  )
  T.eq("the thermostat is not connected by it", last(PROXY, "CONNECTION"), nil)
  ReceivedFromProxy(PROXY, "THERMOSTAT_EXTRA_LinkNuheatAccount", {})
  T.eq("Get Link goes to the account", sentTo(ACCOUNT), { "linkAccount" })
  auth(true, "Linked")
  T.eq("linked: the banner cleared", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "" })
  T.eq("and still not connected", last(PROXY, "CONNECTION"), nil)

  T.section("a handoff")
  handOver(device())
  T.eq("connects the thermostat", last(PROXY, "CONNECTION"), { CONNECTED = "true" })
  T.eq("Driver Status", updates["Driver Status"], "Online")
  T.eq("Serial ID", updates["Serial ID"], "1234567")
  T.eq("Thermostat Name", updates["Thermostat Name"], "Primary Bath")
  T.eq("the heat setpoint", last(PROXY, "HEAT_SETPOINT_CHANGED"), { SETPOINT = "22", SCALE = "C" })
  T.eq("heating", last(PROXY, "HVAC_STATE_CHANGED"), { STATE = "Heat" })
  T.eq("following the schedule", last(PROXY, "HOLD_MODE_CHANGED"), { MODE = "Off" })
  T.eq("the hold modes", last(PROXY, "ALLOWED_HOLD_MODES_CHANGED"), { MODES = "Off,Until Next,Permanent" })
  local setup = (last(PROXY, "EXTRAS_SETUP_CHANGED") or {}).XML or ""
  T.contains("the Nuheat Account extras", setup, '<section label="Nuheat Account">')
  T.contains("with Get Link", setup, 'buttontext="Get Link"')
  T.eq("linked: no banner", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "" })

  T.section("a setpoint is written up on the device object as handed over")
  ReceivedFromProxy(PROXY, "SET_SCALE", { SCALE = "CELSIUS" })
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_SETPOINT_HEAT", { CELSIUS = "24.5" })
  local w = written()
  T.eq("held until the next schedule event", w and w.Mode, 2)
  T.eq("at 24.5 C", w and w.SetPointTemp, 2450)
  T.eq("for the thermostat handed over", w and w.SerialNumber, "1234567")
  T.eq("shown at once", last(PROXY, "HEAT_SETPOINT_CHANGED"), { SETPOINT = "24.5", SCALE = "C" })

  T.section("a read the cloud has not caught up with")
  handOver(device())
  T.eq("does not put the setpoint back", last(PROXY, "HEAT_SETPOINT_CHANGED"), { SETPOINT = "24.5", SCALE = "C" })
  local before = writes()
  clock.run(12 * 1000)
  T.eq("the write is sent again 12 s on", writes(), before + 1)
  handOver(device({ Mode = 2, SetPointTemp = 2450 }))
  before = writes()
  clock.run(30 * 1000)
  T.eq("the read that carries it ends the resends", writes(), before)

  T.section("a read that never catches up gives way after a minute")
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_SETPOINT_HEAT", { CELSIUS = "26" })
  clock.run(59 * 1000)
  handOver(device({ Mode = 2, SetPointTemp = 2450 }))
  T.eq("still shown at 59 s", last(PROXY, "HEAT_SETPOINT_CHANGED"), { SETPOINT = "26", SCALE = "C" })
  clock.run(2 * 1000)
  T.eq("the cloud's at 61 s", last(PROXY, "HEAT_SETPOINT_CHANGED"), { SETPOINT = "24.5", SCALE = "C" })

  T.section("modes")
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_MODE_HVAC", { MODE = "Off" })
  T.eq("Off is written as Manual", written() and written().Mode, 3)
  T.eq("at 5 C", written() and written().SetPointTemp, 500)
  handOver(device({ Mode = 3, SetPointTemp = 500 }))
  T.eq("Standby shows as Off", last(PROXY, "HVAC_MODE_CHANGED"), { MODE = "Off" })
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_MODE_HVAC", { MODE = "Heat" })
  T.eq("Heat resumes the schedule", written() and written().Mode, 1)
  handOver(device({ Mode = 2, SetPointTemp = 2300 }))
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_MODE_HOLD", { MODE = "Permanent" })
  T.eq("Permanent is Manual", written() and written().Mode, 3)
  T.eq("at the setpoint shown", written() and written().SetPointTemp, 2300)

  T.section("the Nuheat Account extras follow the link state")
  auth(
    false,
    "Open the link to sign in to Nuheat",
    "https://identity.mynuheat.com/connect/authorize?client_id=x&state=y"
  )
  local state = (last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or ""
  T.contains("the status", object(state, "NuheatAccountStatus"), 'value="Open the link to sign in to Nuheat"')
  T.contains("Get Link hidden while the link waits", object(state, "LinkNuheatAccount"), 'hidden="True"')
  T.contains("the link shown", object(state, "NuheatAuthLink"), 'hidden="False"')
  T.contains("with & escaped", object(state, "NuheatAuthLink"), "client_id=x&amp;state=y")
  T.eq("the banner points to Extras", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "Sign in to Nuheat from Extras" })
  auth(false, "Signed out")
  state = last(PROXY, "EXTRAS_STATE_CHANGED").XML
  T.contains("no link yet: Get Link shown", object(state, "LinkNuheatAccount"), 'hidden="False"')
  T.contains("and the empty link hidden", object(state, "NuheatAuthLink"), 'hidden="True"')
  auth(true, "Linked")
  state = last(PROXY, "EXTRAS_STATE_CHANGED").XML
  T.contains("linked: Get Link hidden", object(state, "LinkNuheatAccount"), 'hidden="True"')
  T.eq("and the banner cleared", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "" })

  T.section("Get Link goes to the account")
  proxied = {}
  ReceivedFromProxy(PROXY, "THERMOSTAT_EXTRA_LinkNuheatAccount", {})
  T.eq("over the account binding", sentTo(ACCOUNT), { "linkAccount" })

  T.section("Sign-in Reminders is the account's setting, shown and changed in the extras")
  T.contains("hidden until the account gives it", object(state, "NuheatReminders"), 'hidden="True"')
  auth(true, "Linked", "", "true")
  state = last(PROXY, "EXTRAS_STATE_CHANGED").XML
  T.contains("shown", object(state, "NuheatReminders"), 'hidden="False"')
  T.contains("on", object(state, "NuheatReminders"), 'value="true"')
  proxied = {}
  ReceivedFromProxy(PROXY, "THERMOSTAT_EXTRA_NuheatReminders", { value = "false" })
  T.eq("turned off: the account is told", last(ACCOUNT, "setReminders"), { ON = "false" })
  auth(true, "Linked", "", "false")
  T.contains("off", object(last(PROXY, "EXTRAS_STATE_CHANGED").XML, "NuheatReminders"), 'value="false"')
  ReceivedFromProxy(PROXY, "THERMOSTAT_EXTRA_NuheatReminders", { value = "True" })
  T.eq("turned on: the account is told", last(ACCOUNT, "setReminders"), { ON = "true" })

  T.section("a thermostat the cloud reports offline")
  handOver(device({ Online = false }))
  T.eq("is not connected", last(PROXY, "CONNECTION"), { CONNECTED = "false" })
  T.eq("Driver Status", updates["Driver Status"], "Offline")
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_SETPOINT_HEAT", { CELSIUS = "25" })
  T.eq("a command then is not written", writes(), 0)
  handOver(device())
  T.eq("back online it connects", last(PROXY, "CONNECTION"), { CONNECTED = "true" })
  T.eq("Driver Status", updates["Driver Status"], "Online")

  T.section("the account's goOffline")
  ReceivedFromProxy(ACCOUNT, "goOffline", {})
  T.eq("is not connected", last(PROXY, "CONNECTION"), { CONNECTED = "false" })
  T.eq("Serial ID cleared", updates["Serial ID"], "")
  T.eq("Thermostat Name cleared", updates["Thermostat Name"], "")
  proxied = {}
  auth(false, "Signed out")
  T.eq("the link state that follows does not connect it", last(PROXY, "CONNECTION"), nil)
  T.contains(
    "but shows Get Link",
    object((last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or "", "LinkNuheatAccount"),
    'hidden="False"'
  )
  T.eq("and the banner", last(PROXY, "MESSAGE_CHANGED"), { MESSAGE = "Sign in to Nuheat from Extras" })
  ReceivedFromProxy(PROXY, "THERMOSTAT_EXTRA_LinkNuheatAccount", {})
  T.eq("Get Link goes to the account", sentTo(ACCOUNT), { "linkAccount" })
  proxied = {}
  ReceivedFromProxy(PROXY, "SET_MODE_HVAC", { MODE = "Off" })
  T.eq("a command then is not written", writes(), 0)

  T.section("the account unbound and bound again")
  handOver(device())
  OBC[ACCOUNT](ACCOUNT, "NUHEAT_THERMOSTAT", false)
  T.eq("unbound: not connected", last(PROXY, "CONNECTION"), { CONNECTED = "false" })
  T.eq("Driver Status", updates["Driver Status"], "Waiting for thermostat")
  T.contains(
    "the section waits for the account",
    object((last(PROXY, "EXTRAS_STATE_CHANGED") or {}).XML or "", "NuheatAccountStatus"),
    'value="Waiting for the Nuheat account driver"'
  )
  proxied = {}
  OBC[ACCOUNT](ACCOUNT, "NUHEAT_THERMOSTAT", true)
  T.eq("bound: the account is asked", sentTo(ACCOUNT), { "refreshThermostat" })
  handOver(device())
  T.eq("and its handoff connects", last(PROXY, "CONNECTION"), { CONNECTED = "true" })

  T.section("another thermostat bound does not show what the last one read")
  OBC[ACCOUNT](ACCOUNT, "NUHEAT_THERMOSTAT", false)
  proxied = {}
  OBC[ACCOUNT](ACCOUNT, "NUHEAT_THERMOSTAT", true)
  local other = device({ SerialNumber = "7654321" })
  other.Temperature = nil
  handOver(other)
  T.eq("the next one connects", last(PROXY, "CONNECTION"), { CONNECTED = "true" })
  T.eq("with no temperature until it gives one", last(PROXY, "TEMPERATURE_CHANGED"), nil)
  handOver(device())

  T.section("only the account binding hands over")
  proxied = {}
  ReceivedFromProxy(PROXY, "updateThermostat", { JSON = JSON:encode(device({ Online = false })) })
  T.eq("a handoff on another binding is ignored", last(PROXY, "CONNECTION"), nil)
end

-- The thermostat companion names itself after its thermostat in the Nuheat app
-- while Auto Rename Driver is On, and leaves its name alone when it is Off.
do
  local root = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. ".."
  local DRIVER = root .. "/drivers/nuheat_thermostat/driver.lua"

  local ACCOUNT_BINDING = 5002
  local PROXY_ID = 401

  C4.SendToProxy = function() end
  C4.GetProxyDevicesById = function()
    return tostring(PROXY_ID)
  end
  local names = { [PROXY_ID] = "Nuheat Thermostat" }
  local renames = 0
  C4.GetDeviceDisplayName = function(_, deviceId)
    return names[deviceId]
  end
  C4.RenameDevice = function(_, deviceId, name)
    renames = renames + 1
    names[deviceId] = name
  end
  C4.UpdateProperty = function(_, name, value)
    Properties[name] = value
  end
  C4.GetDriverConfigInfo = function(_, key)
    return ({ minimum_os_version = "3.3.0", version = "20261029", model = "Nuheat Thermostat" })[key]
  end
  C4.GetVersionInfo = function()
    return { version = "4.3.0" }
  end
  -- The block above named the thermostat; this one starts unnamed.
  Properties["Thermostat Name"] = ""
  Properties["Auto Rename Driver"] = "On"

  dofile(DRIVER)

  local function handoff(room)
    RFP.updateThermostat(ACCOUNT_BINDING, "updateThermostat", {
      JSON = JSON:encode({
        SerialNumber = "111",
        Room = room,
        SetPointTemp = 2333,
        Temperature = 2378,
        ScheduleMode = 1,
        Online = true,
        Heating = false,
      }),
    })
  end

  T.section("before any handoff")
  ShimLateInit()
  T.eq("the default name is kept", names[PROXY_ID], "Nuheat Thermostat")

  T.section("a handoff names the driver")
  handoff("Master Bathroom")
  T.eq("Thermostat Name shows the Nuheat name", Properties["Thermostat Name"], "Master Bathroom")
  T.eq("the proxy is renamed", names[PROXY_ID], "Master Bathroom")
  handoff("Master Bathroom")
  T.eq("only once", renames, 1)

  T.section("a rename in the Nuheat app follows")
  handoff("Primary Bath")
  T.eq("renamed again", names[PROXY_ID], "Primary Bath")

  T.section("a thermostat with no name")
  handoff("")
  T.eq("falls back to its serial", names[PROXY_ID], "Nuheat 111")

  T.section("Off keeps a custom name")
  Properties["Auto Rename Driver"] = "Off"
  OnPropertyChanged("Auto Rename Driver")
  names[PROXY_ID] = "Spa Floor"
  handoff("Master Bathroom")
  T.eq("not renamed", names[PROXY_ID], "Spa Floor")
  T.eq("Thermostat Name still updates", Properties["Thermostat Name"], "Master Bathroom")

  T.section("turning it back On renames now")
  Properties["Auto Rename Driver"] = "On"
  OnPropertyChanged("Auto Rename Driver")
  T.eq("renamed", names[PROXY_ID], "Master Bathroom")

  T.section("offline")
  RFP.goOffline(ACCOUNT_BINDING, "goOffline")
  names[PROXY_ID] = "Master Bathroom - REMOVED FROM NUHEAT"
  OnPropertyChanged("Auto Rename Driver")
  T.eq("a removed marker is left alone", names[PROXY_ID], "Master Bathroom - REMOVED FROM NUHEAT")
end

T.section("Show Only in This Room keeps the thermostat to the room it is in")
do
  local kept = 0
  local keepOnlyInThisRoom = KeepOnlyInThisRoom
  KeepOnlyInThisRoom = function()
    kept = kept + 1
  end
  EC.Show_Only_in_This_Room()
  KeepOnlyInThisRoom = keepOnlyInThisRoom
  T.eq("the action runs it once", kept, 1)
end

T.finish()
