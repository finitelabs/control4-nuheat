-- Nuheat account coordinator.
--
-- Owns the account's sign-in to the Nuheat OpenAPI (OAuth2 through Control4's
-- redirect service), polls the account's thermostats, and exposes a dynamic
-- PROXY binding per thermostat that the nuheat_thermostat companion drivers bind
-- to. Companions receive the device object over the binding (UPDATE_THERMOSTAT)
-- and push mutated settings back (setThermostat), which this driver writes.

--#ifndef DRIVERCENTRAL
DRIVER_GITHUB_REPO = "finitelabs/control4-nuheat"
--#endif

require("lib.utils")
require("drivers-common-public.global.handlers")
require("drivers-common-public.global.lib")
require("drivers-common-public.global.timer")

JSON = require("JSON")

local log = require("lib.logging")
local persist = require("lib.persist")
local bindings = require("lib.bindings")
local companions = require("lib.companions")
local embedded = require("lib.embedded")
local updateSettings = require("lib.update-settings")
--#ifdef DRIVERCENTRAL
local drivercentral = require("lib.drivercentral")
local supportCode = require("lib.support-code")
local diagnostics = require("lib.diagnostics")
--#endif
--#ifndef DRIVERCENTRAL
local driverFilenames = require("lib.driver-filenames")
local githubUpdater = require("lib.github-updater")
--#endif

local Client = require("nuheat.client")
local Thermostat = require("nuheat.thermostat")
local constants = require("constants")

--- Whether the license gate lets the account reach Nuheat. An OSS build has no gate.
--- @return boolean
local function licensed()
  --#ifdef DRIVERCENTRAL
  if not drivercentral:licensed() then
    return false
  end
  --#endif
  return true
end

--- Whether the license gate holds the account stopped, logged for an action it refuses.
--- @return boolean
local function stopped()
  if licensed() then
    return false
  end
  log:print("No active license: the Nuheat account stays stopped")
  return true
end

local NS = constants.BINDING_NAMESPACE
local CMD = constants.CMD

--- Poll interval when the property holds nothing usable.
local DEFAULT_POLL_S = 60
--- After a write, read back once the cloud has had time to apply it.
local WRITE_READBACK_S = 5

--- Runtime state (not persisted; rebuilt from the cloud).
local gState = {
  --- @type table<string, table> serial number -> latest device object
  devices = {},
}

--- Set true once OnDriverLateInit finishes; guards the property handlers from
--- firing while Composer replays the initial property values.
local gInitialized = false

--- Monotonic ids for thermostat refreshes, so a slow response that started before
--- a newer one (or before a write) can't overwrite the newer state.
local gRefreshIssued = 0
local gRefreshAccepted = 0

--- os.time() before which no poll is sent, set from a 429's Retry-After.
local gRateLimitedUntil = 0

local client

--- All nuheat account instances on this controller, sorted by device id. Used
--- for leader election (lowest id is the leader that runs updates).
--- @return integer[]
local function getAccountDriverIds()
  local drivers = C4:GetDevicesByC4iName(C4:GetDriverFileName()) or {}
  local ids = {}
  for id in pairs(drivers) do
    ids[#ids + 1] = tonumber(id)
  end
  table.sort(ids)
  return ids
end

-- ─── Companion handoff ─────────────────────────────────────────────────────

--- Push a thermostat's current object to its bound companion (if any).
--- @param serial string
local function handoff(serial)
  local device = gState.devices[serial]
  local binding = bindings:getDynamicBinding(NS, serial)
  if not device or not binding then
    return
  end
  SendToProxy(binding.bindingId, CMD.UPDATE_THERMOSTAT, { JSON = JSON:encode(device) })
end

--- Link state as the companions show it in the app's extras.
local gAuth = { linked = false, status = "Not linked", link = "" }

--- Send the link state to one binding's companion, or to every thermostat binding.
--- @param bindingId integer|nil
local function pushAuth(bindingId)
  local params = {
    LINKED = tostring(gAuth.linked),
    STATUS = gAuth.status,
    LINK = gAuth.link,
    REMINDERS = tostring(Properties["Sign-in Reminders"] ~= "Off"),
  }
  if bindingId then
    SendToProxy(bindingId, CMD.AUTH_STATUS, params)
    return
  end
  for _, binding in pairs(bindings:getDynamicBindings(NS)) do
    SendToProxy(binding.bindingId, CMD.AUTH_STATUS, params)
  end
end

--- Tell a thermostat's companion it is gone.
--- @param serial string
local function goOffline(serial)
  local binding = bindings:getDynamicBinding(NS, serial)
  if binding then
    SendToProxy(binding.bindingId, CMD.GO_OFFLINE, {})
  end
end

--- Resolve the serial number behind a dynamic binding id.
--- @param idBinding integer
--- @return string|nil serial
local function serialForBinding(idBinding)
  for serial, binding in pairs(bindings:getDynamicBindings(NS)) do
    if binding.bindingId == idBinding then
      return serial
    end
  end
  return nil
end

-- ─── Thermostat discovery ──────────────────────────────────────────────────

--- Store a device, ensure its provider binding exists, register a bind handler
--- that hands the device off when a companion connects, and push the current
--- state to any companion already bound.
--- @param device table
local function ingestThermostat(device)
  local serial = tostring(device.SerialNumber)
  if serial == "nil" or serial == "" then
    return
  end
  gState.devices[serial] = device
  local binding = bindings:getOrAddDynamicBinding(
    NS,
    serial,
    "PROXY",
    true,
    Thermostat.displayName(device),
    constants.THERMOSTAT_CLASS
  )
  if binding then
    OBC[binding.bindingId] = function(_idBinding, _strClass, bIsBound)
      if bIsBound then
        handoff(serial)
        pushAuth(binding.bindingId)
      end
    end
    -- With every handoff, so a companion that re-initialized shows the real state.
    pushAuth(binding.bindingId)
  end
  handoff(serial)
end

local function connectedStatus(count)
  return string.format("Connected (%d thermostat%s)", count, count == 1 and "" or "s")
end

--- Set once a refresh has listed the account's thermostats, so Add Thermostats
--- can tell a thermostat that left the account from one not read yet.
local gListed = false

-- ─── Companion drivers ─────────────────────────────────────────────────────

local COMPANION_DRIVER = "nuheat_thermostat.c4z"
--- The companion's consumer binding for this driver's thermostat bindings.
local COMPANION_BINDING = 5002
local REMOVED_SUFFIX = " - REMOVED FROM NUHEAT"

--- The thermostats a setup by itself started with since start, so a refresh that lists no new one starts none.
--- @type table<string, boolean>
local gOffered = {}

--- Give the account's thermostats a companion driver each: the one it had, an unconnected one in the project, renamed
--- for the thermostat, or a new one in the room its name names, else this driver's. One at a time, a few seconds
--- apart. By itself, only thermostats not set up before get one, so a companion the integrator deletes stays deleted;
--- Add Thermostats gives every thermostat one.
--- @param auto? boolean Whether this driver started it, not the Add Thermostats action.
--- @return boolean started Whether a setup started: not while another runs or before the account is read.
local function addThermostats(auto)
  if companions.running then
    if not auto then
      log:info("Add Thermostats is already running")
    end
    return false
  end
  if not client:isAuthenticated() or not gListed then
    if not auto then
      C4:UpdateProperty("Driver Status", "Link the account before adding thermostats")
    end
    return false
  end
  -- A thermostat no longer on the account has its companion renamed, so the integrator can find and delete it.
  local gone = {}
  for serial, binding in pairs(bindings:getDynamicBindings(NS)) do
    gone[binding.bindingId] = gState.devices[serial] == nil
  end
  companions:markGone(gone, REMOVED_SUFFIX)
  local needs = {}
  for serial, device in pairs(gState.devices) do
    local binding = bindings:getDynamicBinding(NS, serial)
    if binding then
      local name = Thermostat.displayName(device)
      needs[#needs + 1] = {
        binding = binding.bindingId,
        file = COMPANION_DRIVER,
        consumer = COMPANION_BINDING,
        class = constants.THERMOSTAT_CLASS,
        name = name,
        room = companions.roomNamed(name),
        key = serial,
      }
    end
  end
  table.sort(needs, function(a, b)
    return a.name < b.name
  end)
  local options = {
    spares = "any",
    renameSpares = true,
    progress = function(done, total)
      C4:UpdateProperty("Driver Status", string.format("Adding thermostat %d of %d...", done, total))
    end,
  }
  local run = auto and companions:setupNew(needs, options) or companions:setup(needs, options)
  run:next(function(result)
    if #result.missing > 0 then
      C4:UpdateProperty("Driver Status", "Load the Nuheat Thermostat driver on the controller first")
    elseif result.failed > 0 then
      C4:UpdateProperty("Driver Status", string.format("%d thermostat(s) got no driver", result.failed))
    elseif not auto and result.kept == #needs and #needs > 0 then
      C4:UpdateProperty("Driver Status", "Every thermostat already has a driver")
    else
      C4:UpdateProperty("Driver Status", connectedStatus(TableLength(gState.devices)))
    end
  end, function(err)
    log:warn("Add Thermostats failed: %s", tostring(err))
  end)
  return true
end

--- Read every thermostat on the account. Responses are accepted in issue order
--- only, and a thermostat the account no longer lists is taken offline.
--- @return Deferred|nil refresh Settles when the read does; nil when none was sent.
local function refreshThermostats()
  if not client:isAuthenticated() or not licensed() then
    return nil
  end
  if os.time() < gRateLimitedUntil then
    log:debug("Skipping a refresh: rate limited for %ds more", gRateLimitedUntil - os.time())
    return nil
  end
  gRefreshIssued = gRefreshIssued + 1
  local refreshId = gRefreshIssued
  return client:getThermostats():next(function(devices)
    if refreshId < gRefreshAccepted then
      log:trace("Discarding stale thermostat refresh %d (accepted %d)", refreshId, gRefreshAccepted)
      return
    end
    gRefreshAccepted = refreshId
    gListed = true
    local listed, fresh = {}, false
    for _, device in ipairs(devices) do
      local serial = tostring(device.SerialNumber)
      listed[serial] = true
      fresh = fresh or not gOffered[serial]
      ingestThermostat(device)
    end
    for serial in pairs(gState.devices) do
      if not listed[serial] then
        log:info("Thermostat %s is no longer on the account", serial)
        gState.devices[serial] = nil
        goOffline(serial)
      end
    end
    C4:UpdateProperty("Driver Status", connectedStatus(#devices))
    -- A thermostat counts as offered only once a setup started with it, not while another ran.
    if fresh and addThermostats(true) then
      for serial in pairs(listed) do
        gOffered[serial] = true
      end
    end
  end, function(err)
    if refreshId < gRefreshAccepted or not client:isAuthenticated() then
      return
    end
    log:warn("Refreshing thermostats failed: %s", err.message)
    if err.retryAfter then
      gRateLimitedUntil = os.time() + err.retryAfter
      C4:UpdateProperty("Driver Status", string.format("Rate limited by Nuheat; retrying in %ds", err.retryAfter))
    else
      C4:UpdateProperty("Driver Status", "Error retrieving thermostats: " .. tostring(err.message))
    end
  end)
end

--- Whether a scheduled poll is still waiting on Nuheat.
local gPollInFlight = false

--- A scheduled poll, skipped while the last one is outstanding so a slow cloud
--- does not collect requests. Write read-backs and Refresh Thermostats are not
--- held back by this.
local function pollTick()
  if gPollInFlight then
    log:debug("Skipping a poll: the last one has not finished")
    return
  end
  local refresh = refreshThermostats()
  if refresh == nil then
    return
  end
  gPollInFlight = true
  local function done()
    gPollInFlight = false
  end
  refresh:next(done, done)
end

--- The poll interval in seconds, from the Poll Interval property.
--- @return integer
local function pollIntervalS()
  return tonumber((Properties["Poll Interval"] or ""):match("^(%d+)")) or DEFAULT_POLL_S
end

local function startPolling()
  if not licensed() then
    return
  end
  SetTimer("NuheatPoll", pollIntervalS() * ONE_SECOND, pollTick, true)
end

local function stopPolling()
  CancelTimer("NuheatPoll")
end

-- ─── Sign-in ───────────────────────────────────────────────────────────────

--- driver.xml event ids.
local EVENT = { ACCOUNT_LINKED = 1, ACCOUNT_NOT_LINKED = 2 }

--- Tests whether the account is linked to Nuheat.
--- @param strConditionName string
--- @param tParams table VALUE ("Linked" or "Not Linked") and LOGIC.
--- @return boolean result
function TC.ACCOUNT_LINKED(strConditionName, tParams)
  log:trace("TC.ACCOUNT_LINKED(%s, %s)", strConditionName, tParams)
  local test = Select(tParams, "VALUE") == "Linked"
  if Select(tParams, "LOGIC") == "NOT_EQUAL" then
    return test ~= gAuth.linked
  end
  return test == gAuth.linked
end

--- Whether the account was linked at the last change: nil until the first
--- change after start-up, false when start-up found no stored sign-in.
--- @type boolean|nil
local gWasLinked = nil

-- ─── Sign-in reminders ─────────────────────────────────────────────────────

--- The reminders' timer, and the persist key of those still owed.
local REMINDER = "NuheatLinkReminder"
--- Days of reminders after the first push.
local REMINDER_DAYS = 7
local DAY_S = ONE_DAY / ONE_SECOND

--- Reminders still owed.
--- @class NuheatReminder
--- @field due integer os.time() of the next push.
--- @field left integer Pushes left to send.

--- Stop the reminders and forget any still owed.
local function clearReminder()
  CancelTimer(REMINDER)
  persist:delete(REMINDER)
end

--- Ask the Push Notification agent to tell the homeowner how to sign in again.
local function sendReminder()
  local id = tonumber((next(C4:GetDevicesByC4iName("control4_agent_notification.c4i") or {})))
  if not id then
    log:warn("Cannot send a sign-in reminder: the project has no Push Notification agent")
    return
  end
  SendToDevice(id, "SEND_NOTIFICATION", {
    SUBJECT = C4:GetDeviceData(C4:GetDeviceID(), "name") .. " account disconnected",
    MESSAGE = "To sign in again, open a Nuheat thermostat in Control4, go to Extras and press Get Link. "
      .. "Then type the link it shows into a web browser.",
    SEVERITY = 2,
    CATEGORY = 2,
    ADD_TIMESTAMP = 1,
  })
end

--- Send the reminder that is due and wait for the next. Days the controller was off count as one.
local function scheduleReminder()
  --- @type NuheatReminder|nil
  local reminder = persist:get(REMINDER)
  if not reminder then
    return
  end
  local now = os.time()
  local send = reminder.due <= now
  if send then
    reminder.left = reminder.left - 1
    reminder.due = now + DAY_S
  end
  -- A deadline saved while the clock ran ahead is never more than a day away.
  reminder.due = math.min(reminder.due, now + DAY_S)
  if reminder.left > 0 then
    persist:set(REMINDER, reminder)
    SetTimer(REMINDER, (reminder.due - now) * ONE_SECOND, scheduleReminder)
  else
    clearReminder()
  end
  if send then
    sendReminder()
  end
end

--- Nuheat ended the sign-in: remind now, then daily for REMINDER_DAYS.
local function startReminder()
  if Properties["Sign-in Reminders"] == "Off" then
    return
  end
  persist:set(REMINDER, { due = os.time(), left = 1 + REMINDER_DAYS })
  scheduleReminder()
end

-- ─── Link state ────────────────────────────────────────────────────────────

--- @param authenticated boolean
--- @param reason string|nil
--- @param rejected? boolean Whether Nuheat refused the sign-in, not a sign-out or a link left unused.
local function onAuthChanged(authenticated, reason, rejected)
  -- A sign-in or refresh already in flight when the gate stopped the account changes nothing until a license is back.
  if not licensed() then
    return
  end
  gAuth = { linked = authenticated, status = authenticated and "Linked" or (reason or "Not linked"), link = "" }
  pushAuth()
  -- A stored sign-in restored at start-up is not news; a first link, a recovery
  -- and any loss are.
  local lostLink = not authenticated and gWasLinked ~= false
  if authenticated and gWasLinked == false then
    C4:FireEventByID(EVENT.ACCOUNT_LINKED)
  elseif lostLink then
    C4:FireEventByID(EVENT.ACCOUNT_NOT_LINKED)
  end
  gWasLinked = authenticated
  if authenticated then
    -- Every token refresh lands here, and a clear writes to storage.
    if persist:get(REMINDER) then
      clearReminder()
    end
    C4:UpdateProperty("Account Status", "Linked")
    UpdateProperty("Authentication URL", "")
    refreshThermostats()
    startPolling()
    return
  end
  stopPolling()
  C4:UpdateProperty("Account Status", gAuth.status)
  C4:UpdateProperty("Driver Status", "Not connected")
  for serial in pairs(gState.devices) do
    goOffline(serial)
  end
  gState.devices = {}
  gListed = false
  if lostLink and rejected then
    startReminder()
  end
end

--- @param link string
local function onLink(link)
  UpdateProperty("Authentication URL", link)
  gAuth.link = link or ""
  if not IsEmpty(link) then
    gAuth.status = "Open the link to sign in to Nuheat"
    C4:UpdateProperty("Account Status", "Open the Authentication URL to sign in to Nuheat")
  elseif gAuth.linked then
    gAuth.status = "Linked"
    C4:UpdateProperty("Account Status", "Linked")
  elseif gWasLinked == nil then
    gAuth.status = "Signing in..."
    C4:UpdateProperty("Account Status", gAuth.status)
  end
  pushAuth()
end

--#ifdef DRIVERCENTRAL
-- The sign-in grant runs these under a guard that only prints an error.
onAuthChanged = diagnostics:wrap(onAuthChanged, "onAuthChanged")
onLink = diagnostics:wrap(onLink, "onLink")
--#endif

client = Client:new({ onLink = onLink, onAuthChanged = onAuthChanged, allowed = licensed })

--#ifndef DRIVERCENTRAL
--- Update the driver(s) from the GitHub repository.
--- @param forceUpdate? boolean Force the update even if already up to date.
function UpdateDrivers(forceUpdate)
  log:trace("UpdateDrivers(%s)", forceUpdate)
  githubUpdater
    :updateAll(DRIVER_GITHUB_REPO, driverFilenames, Properties["Update Channel"] == "Prerelease", forceUpdate)
    :next(function(updatedDrivers)
      if updatedDrivers and #updatedDrivers > 0 then
        log:info("Updated driver(s): %s", table.concat(updatedDrivers, ","))
      end
    end, function(err)
      log:warn("Driver update failed: %s", err)
    end)
end
--#endif

-- ─── Lifecycle ─────────────────────────────────────────────────────────────

function OnDriverInit()
  --#ifdef DRIVERCENTRAL
  drivercentral:startClient()
  --#else
  C4:AllowExecute(true)
  --#endif
  gInitialized = false
  log:setLogName(C4:GetDeviceData(C4:GetDeviceID(), "name"))
  log:setLogLevel(Properties["Log Level"])
  log:setLogMode(Properties["Log Mode"])
  log:trace("OnDriverInit()")

  -- Re-add persisted dynamic bindings. This must happen here, not in
  -- OnDriverLateInit: Director resolves stored connections before LateInit
  -- (see src/lib/bindings.lua).
  bindings:restoreBindings()
end

--- Sign in with a stored token and poll, as a load does.
local function startAccount()
  UpdateProperty("Authentication URL", "")
  if not client:isConfigured() then
    C4:UpdateProperty("Account Status", "This build has no Nuheat API credentials")
    C4:UpdateProperty("Driver Status", "Not configured")
    gAuth.status = "This build has no Nuheat API credentials"
    pushAuth()
    return
  end
  if client:start() then
    -- The refresh's outcome tells the companions, a moment from now.
    C4:UpdateProperty("Account Status", "Signing in...")
    C4:UpdateProperty("Driver Status", "Connecting")
  else
    gWasLinked = false
    C4:UpdateProperty("Account Status", "Not linked: run the Link Account action")
    C4:UpdateProperty("Driver Status", "Not connected")
    -- Companions keep the last state they were sent, which an update or a
    -- removed sign-in can leave saying Linked.
    pushAuth()
    scheduleReminder()
  end
end

--#ifdef DRIVERCENTRAL
--- The license gate stopped the account: nothing reaches Nuheat and the thermostats go offline until a license is back.
local function stopAccount()
  CancelTimer(REMINDER)
  stopPolling()
  CancelTimer("NuheatReadback")
  client:stop()
  for serial in pairs(gState.devices) do
    goOffline(serial)
  end
  gAuth.status = drivercentral.UNLICENSED_STATUS
  pushAuth()
  C4:UpdateProperty("Account Status", drivercentral.UNLICENSED_STATUS)
  C4:UpdateProperty("Driver Status", drivercentral.UNLICENSED_STATUS)
end
--#endif

function OnDriverLateInit()
  log:trace("OnDriverLateInit()")
  if not CheckMinimumVersion("Driver Status") then
    return
  end
  -- Thermostats with a binding already, from before this driver kept a record, are set up already or by hand.
  local known = {}
  for serial in pairs(bindings:getDynamicBindings(NS)) do
    known[#known + 1] = serial
  end
  companions:begin(known)
  embedded:install()

  -- The router runs each handler in its own xpcall and reports its error, so the rest still run.
  for p, _ in pairs(Properties) do
    OnPropertyChanged(p)
  end

  --#ifndef DRIVERCENTRAL
  -- Auto-update: only the leader account instance checks, at most every 30 min,
  -- and only when Automatic Updates is On. The DriverCentral build lets
  -- cloud-client-byte own updates instead.
  SetTimer("UpdateCheck", 30 * ONE_MINUTE, function()
    local isLeader = Select(getAccountDriverIds(), 1) == C4:GetDeviceID()
    if isLeader and toboolean(Properties["Automatic Updates"]) then
      log:info("Checking for driver update (leader instance)")
      UpdateDrivers()
    end
  end, true)
  --#endif

  gInitialized = true
  --#ifdef DRIVERCENTRAL
  drivercentral:startGate(diagnostics:wrap(function(isLicensed)
    if isLicensed then
      startAccount()
    else
      stopAccount()
    end
  end, "LicenseGate"))
  if not licensed() then
    return
  end
  --#endif
  startAccount()
end

--#ifdef DRIVERCENTRAL
OnDriverLateInit = diagnostics:wrapLateInit(OnDriverLateInit)
--#endif

function OnDriverDestroyed()
  CancelTimer(REMINDER)
  stopPolling()
  CancelTimer("UpdateCheck")
  CancelTimer("NuheatReadback")
end

-- ─── Property handlers (OPC dispatch) ──────────────────────────────────────

function OPC.Driver_Status(_v)
  if not gInitialized then
    UpdateProperty("Driver Status", "Initializing", false)
  end
end

--- Writable only so Composer lets the link be selected and copied; an edit is undone.
function OPC.Authentication_URL(propertyValue)
  if propertyValue ~= gAuth.link then
    UpdateProperty("Authentication URL", gAuth.link)
  end
end

function OPC.Sign_in_Reminders(propertyValue)
  if not gInitialized then
    return
  end
  if propertyValue == "Off" then
    clearReminder()
  end
  pushAuth()
end

function OPC.Driver_Version(_v)
  C4:UpdateProperty("Driver Version", C4:GetDriverConfigInfo("version"))
end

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

function OPC.Poll_Interval(_v)
  if gInitialized and client:isAuthenticated() then
    startPolling()
  end
end

function OPC.Automatic_Updates(propertyValue)
  if gInitialized then
    updateSettings:share("Automatic Updates", propertyValue)
  end
end

--#ifndef DRIVERCENTRAL
function OPC.Update_Channel(propertyValue)
  if gInitialized then
    updateSettings:share("Update Channel", propertyValue)
  end
end
--#endif

-- ─── Messages from a companion (RFP dispatch) ──────────────────────────────

--- Serial numbers with a write in flight, and the newest settings that arrived
--- while it was. The companion re-pushes its intended state until the cloud
--- confirms it, so without coalescing one user action stacks several writes.
--- @type table<string, boolean>
local gWriteInFlight = {}
--- @type table<string, table>
local gQueuedWrite = {}

--- @param serial string
--- @param settings table
local function writeThermostat(serial, settings)
  gWriteInFlight[serial] = true
  local function done()
    gWriteInFlight[serial] = nil
    local queued = gQueuedWrite[serial]
    if queued then
      gQueuedWrite[serial] = nil
      if client:isAuthenticated() then
        writeThermostat(serial, queued)
      end
    end
  end
  client:setThermostat(settings):next(function(written)
    -- Take the next refresh slot so a read already in flight, which may carry
    -- the pre-write state, is discarded when it lands.
    gRefreshIssued = gRefreshIssued + 1
    gRefreshAccepted = gRefreshIssued
    -- Not handed back: the companion already shows it, and an echo would read as
    -- the cloud confirming the write and end its wait before the cloud has.
    gState.devices[serial] = written
    SetTimer("NuheatReadback", WRITE_READBACK_S * ONE_SECOND, refreshThermostats)
    done()
  end, function(err)
    log:warn("Writing thermostat %s failed: %s", serial, err.message)
    if err.retryAfter then
      gRateLimitedUntil = os.time() + err.retryAfter
    end
    done()
  end)
end

--- A companion pushes mutated settings for this driver to write.
--- @param idBinding integer
--- @param _strCommand string
--- @param tParams table
function RFP.setThermostat(idBinding, _strCommand, tParams)
  log:trace("RFP.setThermostat(%s)", idBinding)
  local serial = serialForBinding(idBinding)
  if not serial or not client:isAuthenticated() or stopped() then
    return
  end
  local ok, settings = pcall(JSON.decode, JSON, (tParams or {}).JSON or "")
  if not ok or type(settings) ~= "table" then
    return
  end
  settings.SerialNumber = serial
  if gWriteInFlight[serial] then
    log:trace("Write already in flight for %s; coalescing", serial)
    gQueuedWrite[serial] = settings
    return
  end
  writeThermostat(serial, settings)
end

--- A companion asks for its thermostat and the link state again.
--- @param idBinding integer
function RFP.refreshThermostat(idBinding)
  log:trace("RFP.refreshThermostat(%s)", idBinding)
  local serial = serialForBinding(idBinding)
  if not serial then
    return
  end
  -- A stopped account sent goOffline; what it last read is not handed over again.
  if not stopped() then
    handoff(serial)
  end
  pushAuth(idBinding)
end

--- A customer pressed Get Link in a thermostat's extras in the Control4 app.
function RFP.linkAccount(idBinding)
  log:trace("RFP.linkAccount(%s)", idBinding)
  EC.Link_Account()
end

--- A customer turned Sign-in Reminders on or off in a thermostat's extras.
function RFP.setReminders(idBinding, _strCommand, tParams)
  log:trace("RFP.setReminders(%s, %s)", idBinding, tParams)
  UpdateProperty("Sign-in Reminders", toboolean((tParams or {}).ON) and "On" or "Off", true)
end

-- ─── Actions (EC dispatch) ─────────────────────────────────────────────────

function EC.Link_Account()
  log:trace("EC.Link_Account()")
  if stopped() then
    return
  end
  if not client:link() then
    C4:UpdateProperty("Account Status", "This build has no Nuheat API credentials")
    return
  end
  C4:UpdateProperty("Account Status", "Preparing a sign-in link...")
end

function EC.Unlink_Account()
  log:trace("EC.Unlink_Account()")
  clearReminder()
  client:unlink()
end

function EC.Refresh_Thermostats()
  log:trace("EC.Refresh_Thermostats()")
  if stopped() then
    return
  end
  refreshThermostats()
end

function EC.Add_Thermostats()
  log:trace("EC.Add_Thermostats()")
  if stopped() then
    return
  end
  addThermostats()
end

function EC.Reset_Driver(tParams)
  log:trace("EC.Reset_Driver()")
  if (tParams or {})["Are You Sure?"] == "Yes" then
    for serial in pairs(gState.devices) do
      goOffline(serial)
    end
    bindings:reset()
    companions:reset()
    gState.devices = {}
    gOffered = {}
    clearReminder()
    client:unlink()
    --#ifdef DRIVERCENTRAL
    UpdateProperty("Cloud Monitoring", "Enabled", true)
    --#endif
  end
end

--- An update setting changed on another item.
function EC.SET_UPDATE_SETTING(params)
  log:trace("EC.SET_UPDATE_SETTING(%s)", params)
  updateSettings:take(params)
end

--#ifdef DRIVERCENTRAL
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

--#ifndef DRIVERCENTRAL
function EC.Update_Drivers()
  log:trace("EC.Update_Drivers()")
  UpdateDrivers(true)
end
--#endif
