--- Nuheat Thermostat: a Control4 thermostat for one Nuheat Signature or Conductor floor-heating thermostat. It owns
--- no cloud session: the account driver polls the Nuheat OpenAPI and hands the device object down over the account
--- binding (RFP.updateThermostat / RFP.goOffline), and each command goes back up as the device object to write
--- (setThermostat).

require("lib.utils")
require("drivers-common-public.global.handlers")
require("drivers-common-public.global.lib")
require("drivers-common-public.global.timer")

JSON = require("JSON")

local log = require("lib.logging")
local values = require("lib.values")
local Thermostat = require("lib.thermostat")
local Nuheat = require("nuheat.thermostat")
local constants = require("constants")
--#ifdef DRIVERCENTRAL
local drivercentral = require("lib.drivercentral")
local updateSettings = require("lib.update-settings")
local supportCode = require("lib.support-code")
local diagnostics = require("lib.diagnostics")
--#endif

--- Consumer connection bound up to the Nuheat account driver.
local ACCOUNT_BINDING = 5002
--- Temperature value output connection.
local TEMP_OUTPUT_BINDING = 5010

--- How long a command's value shows before a handoff that disagrees is taken. The cloud can take tens of
--- seconds to apply a change, leaving a hold most of all, and the account polls it.
local CONFIRM_WAIT_MS = 60 * 1000
--- Resend an unconfirmed command this often: the cloud occasionally drops a write.
local RETRY_MS = 12 * 1000

--- The account status before the account driver tells it.
local WAITING_FOR_ACCOUNT = "Waiting for the Nuheat account driver"
--- The thermostat screen's banner while the account is not linked.
local NOT_LINKED_MESSAGE = "Sign in to Nuheat from Extras"

--- Set true at the end of OnDriverLateInit, after the boot-time property replay;
--- OPC.Driver_Status re-pins "Initializing" until then.
local gInitialized = false
--- The device object the account last handed over: each write is built on it. Nil until the first handoff.
--- @type table|nil
local gDevice = nil
--- Whether the thermostat has reported since the last load, bind or loss.
local gConnected = false
--- The account's link state, shown in the Nuheat Account extras.
--- `reminders` is nil until the account tells it.
--- @type { linked: boolean, status: string, link: string, reminders: boolean|nil }
local gAuth = { linked = false, status = WAITING_FOR_ACCOUNT, link = "" }

--- The thermostat beyond driver.xml: heat-only, on the heat setpoint, holding through the device's own schedule
--- modes.
--- @type ThermostatDevice
local DEVICE = {
  step = 0.5,
  temperatureStep = 0.5,
  feedback = { waitMs = CONFIRM_WAIT_MS, retryMs = RETRY_MS },
}

--- @param status string
local function updateStatus(status)
  UpdateProperty("Driver Status", status)
end

--- nuheat_thermostat's adapter: its transport is the account binding.
--- @class NuheatThermostatAdapter : ThermostatAdapter
local Adapter = {}
Adapter.__index = Adapter

--- Send the device object that applies one command up to the account, which writes it.
--- @param cmd ThermostatCommand
function Adapter:send(cmd)
  if cmd.kind == "extra" then
    if cmd.extra.id == "LinkNuheatAccount" then
      SendToProxy(ACCOUNT_BINDING, constants.CMD.LINK_ACCOUNT, {})
    elseif cmd.extra.id == "NuheatReminders" then
      SendToProxy(ACCOUNT_BINDING, constants.CMD.SET_REMINDERS, { ON = tostring(toboolean(cmd.extra.value)) })
    end
    return
  end
  if cmd.kind ~= "state" or not gDevice then
    return
  end
  local settings = Nuheat.write(gDevice, cmd)
  if not settings then
    log:warn("Command %s sets nothing the thermostat takes; dropped", cmd.id)
    return
  end
  SendToProxy(ACCOUNT_BINDING, constants.CMD.SET_THERMOSTAT, { JSON = JSON:encode(settings) })
end

--- Ask the account for the thermostat and the link state.
function Adapter:refresh()
  SendToProxy(ACCOUNT_BINDING, constants.CMD.REFRESH_THERMOSTAT, {})
end

local thermostat = Thermostat.new(setmetatable({}, Adapter), {
  api = 2,
  outputs = { temperature = TEMP_OUTPUT_BINDING },
  holds = "device",
  extras = {
    {
      label = "Nuheat Account",
      objects = {
        { type = "text", id = "NuheatAccountStatus", label = "Nuheat Account" },
        { type = "button", id = "LinkNuheatAccount", label = "Link Nuheat Account", buttontext = "Get Link" },
        { type = "text", id = "NuheatAuthLink", label = "Type this link into a web browser" },
        { type = "switch", id = "NuheatReminders", label = "Sign-in Reminders" },
      },
    },
  },
})

--- Show the account's link state, connected or not: the status always, Get Link while unlinked, and the link
--- while one waits to be opened. Sign-in Reminders hides until the account gives its setting.
local function showAuth()
  local linked, link, reminders = gAuth.linked, gAuth.link, gAuth.reminders
  thermostat:show({
    extras = { NuheatAccountStatus = gAuth.status, NuheatAuthLink = link, NuheatReminders = reminders == true },
    -- Get Link hides while a link waits. The link and the state behind it expire together, and the account then
    -- clears the link, so the button comes back with it.
    hidden = {
      LinkNuheatAccount = linked or link ~= "",
      NuheatAuthLink = linked or link == "",
      NuheatReminders = reminders == nil,
    },
    message = linked and "" or NOT_LINKED_MESSAGE,
  })
end

--- The thermostat can't be reached.
--- @param status string
local function lost(status)
  gConnected = false
  updateStatus(status)
  thermostat:lost()
end

-- ─── Naming ────────────────────────────────────────────────────────────────

--- With Auto Rename Driver on, name this driver after its thermostat in the
--- Nuheat app. Only while the account is handing it over, so a companion the
--- account marked as removed keeps that name.
local function applyThermostatName()
  local name = Properties["Thermostat Name"]
  if not gDevice or Properties["Auto Rename Driver"] ~= "On" or IsEmpty(name) then
    return
  end
  local proxyId = tonumber((tostring(C4:GetProxyDevicesById(C4:GetDeviceID()) or "")):match("^(%d+)"))
  RenameDevice(proxyId or C4:GetDeviceID(), name)
end

-- ─── Account handoff handlers (account → this companion) ────────────────────

--- The account hands over the current Nuheat thermostat object.
function RFP.updateThermostat(idBinding, _strCommand, tParams)
  log:trace("RFP.updateThermostat(%s)", idBinding)
  if idBinding ~= ACCOUNT_BINDING then
    return
  end
  local ok, device = pcall(JSON.decode, JSON, (tParams or {}).JSON or "")
  if not ok or type(device) ~= "table" then
    log:error("RFP.updateThermostat called with an invalid thermostat: %s", tParams)
    return
  end
  gDevice = device
  C4:UpdateProperty("Serial ID", tostring(device.SerialNumber))
  C4:UpdateProperty("Thermostat Name", Nuheat.displayName(device))
  applyThermostatName()
  if device.Online ~= true then
    lost("Offline")
    return
  end
  if not gConnected then
    gConnected = true
    updateStatus("Online")
  end
  thermostat:declare(DEVICE)
  thermostat:report(Nuheat.report(device))
end

--- The thermostat is gone, or the account is not linked.
function RFP.goOffline(idBinding, _strCommand)
  log:trace("RFP.goOffline(%s)", idBinding)
  if idBinding ~= ACCOUNT_BINDING then
    return
  end
  gDevice = nil
  C4:UpdateProperty("Serial ID", "")
  C4:UpdateProperty("Thermostat Name", "")
  lost("Offline")
end

--- The account's link state for the extras.
function RFP.authStatus(idBinding, _strCommand, tParams)
  log:trace("RFP.authStatus(%s)", idBinding)
  if idBinding ~= ACCOUNT_BINDING then
    return
  end
  tParams = tParams or {}
  gAuth = {
    linked = toboolean(tParams.LINKED),
    status = tParams.STATUS or "",
    link = tParams.LINK or "",
    reminders = tParams.REMINDERS and toboolean(tParams.REMINDERS),
  }
  showAuth()
end

OBC[ACCOUNT_BINDING] = function(_, _, bIsBound)
  log:trace("OBC[ACCOUNT_BINDING](%s)", bIsBound)
  if not toboolean(bIsBound) then
    gDevice = nil
    gAuth = { linked = false, status = WAITING_FOR_ACCOUNT, link = "" }
    lost("Waiting for thermostat")
    showAuth()
    return
  end
  -- Another thermostat may be bound: it shows once the account hands it over. At a start, late init asks.
  if gInitialized then
    gDevice, gConnected = nil, false
    updateStatus("Waiting for thermostat")
    thermostat:bound()
  end
end

-- ─── Property + lifecycle ──────────────────────────────────────────────────

function OPC.Log_Level(propertyValue)
  log:setLogLevel(propertyValue)
end

function OPC.Log_Mode(propertyValue)
  log:setLogMode(propertyValue)
  CancelTimer("LogMode")
  if not log:isEnabled() then
    return
  end
  SetTimer("LogMode", 3 * ONE_HOUR, function()
    UpdateProperty("Log Mode", "Off", true)
  end)
end

function OPC.Driver_Status(_v)
  if not gInitialized then
    UpdateProperty("Driver Status", "Initializing", false)
  end
end

function OPC.Auto_Rename_Driver(_v)
  applyThermostatName()
end

function OPC.Driver_Version()
  C4:UpdateProperty("Driver Version", C4:GetDriverConfigInfo("version"))
end

--#ifdef DRIVERCENTRAL
function OPC.Automatic_Updates(propertyValue)
  if gInitialized then
    updateSettings:share("Automatic Updates", propertyValue)
  end
end

--- An update setting changed on another item.
function EC.SET_UPDATE_SETTING(params)
  log:trace("EC.SET_UPDATE_SETTING(%s)", params)
  updateSettings:take(params)
end

--- Not logged: the value is the code.
function OPC.Support_Code(propertyValue)
  supportCode:enter(propertyValue)
end

--- Turns Cloud Monitoring on or off.
--- @param propertyValue string
function OPC.Cloud_Monitoring(propertyValue)
  diagnostics:setEnabled(propertyValue == "Enabled")
end

--- Prints a diagnostics report, and sends it while Cloud Monitoring is on.
function EC.DiagnosticsSnapshot()
  diagnostics:dumpSnapshot()
end
--#endif

--- Shows the thermostat only in the room it is in, and connects it to no other room.
function EC.Show_Only_in_This_Room()
  log:trace("EC.Show_Only_in_This_Room()")
  KeepOnlyInThisRoom()
end

function OnDriverInit()
  --#ifdef DRIVERCENTRAL
  drivercentral:startClient()
  --#else
  C4:AllowExecute(true)
  --#endif
  gInitialized = false
  gDevice, gConnected = nil, false
  log:setLogName(C4:GetDeviceData(C4:GetDeviceID(), "name"))
  log:setLogLevel(Properties["Log Level"])
  log:setLogMode(Properties["Log Mode"])
  log:trace("OnDriverInit()")
  values:restoreValues()
end

function OnDriverLateInit()
  log:trace("OnDriverLateInit()")
  if not CheckMinimumVersion("Driver Status") then
    return
  end
  -- The router runs each handler in its own xpcall and reports its error, so the rest still run.
  for p, _ in pairs(Properties) do
    OnPropertyChanged(p)
  end
  gInitialized = true
  updateStatus("Waiting for thermostat")
  showAuth()
  thermostat:start()
end

--#ifdef DRIVERCENTRAL
OnDriverLateInit = diagnostics:wrapLateInit(OnDriverLateInit)
--#endif
