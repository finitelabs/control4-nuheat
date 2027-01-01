-- The nuheat account driver end to end against scripted services: Control4's
-- OAuth redirect server, Nuheat's identity server and the v1 OpenAPI. Covers
-- Link Account through to a thermostat handed to its companion, a companion's
-- write, a 429's pause, a thermostat leaving the account, and Unlink Account.
--
-- Run from the driver root:
--   make test
-- or:
--   ./test/run_test.sh test_account.lua

local T = require("testlib")

require("c4_shim")

local root = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. ".."
local DRIVER = root .. "/drivers/nuheat/driver.lua"

local constants = require("constants")
constants.CLIENT_ID = "test-client"
constants.C4_OAUTH_API_KEY = "c4-oauth-key"
constants.C4_LINK_API_KEY = ""
constants.C4_OAUTH_PRODUCTION = ""

local THERMOSTAT = {
  serialNumber = "1234567",
  name = "Master Bathroom Floor",
  setPointTemperature = 2333,
  mode = 1,
  online = true,
  isHeating = false,
  currentTemperature = 2378,
}

-- Loaded before the stubs below, which would otherwise be redefined when the
-- driver's requires first run these modules.
require("drivers-common-public.global.lib")
require("drivers-common-public.global.url")
require("drivers-common-public.global.timer")
require("nuheat.client")

-- ─── Scripted services ─────────────────────────────────────────────────────

local requests = {}
local thermostats = { THERMOSTAT }
local tokenStatus, stateStatus = 200, 200
--- While a table, token responses wait in it instead of arriving.
local heldTokens = nil
local apiStatus, apiHeaders = 200, {}
urlDo = function(method, url, data, headers, callback, context)
  table.insert(requests, { method = method, url = url, data = data, headers = headers })
  local code, body, responseHeaders = 404, nil, {}
  if url == "https://apps.control4driversdev.com/state" and method == "POST" then
    code, body = 200, { nonce = "nonce-1", expiresAt = os.time() + 300 }
  elseif url:find("^https://apps%.control4driversdev%.com/state%?") then
    code, body = stateStatus, { code = stateStatus == 200 and "auth-code" or nil }
  elseif url == constants.TOKEN_ENDPOINT and tokenStatus ~= 200 then
    code, body = tokenStatus, { error = "invalid_grant" }
  elseif url == constants.TOKEN_ENDPOINT then
    code, body = 200, { access_token = "access-1", refresh_token = "refresh-1", expires_in = 3600 }
  elseif url == constants.API_BASE .. "/api/v2/Thermostat" and method == "GET" then
    code, body, responseHeaders = apiStatus, apiStatus == 200 and thermostats or nil, apiHeaders
  elseif url:find("^" .. constants.API_BASE:gsub("%p", "%%%0") .. "/api/v2/Mode/") and method == "PUT" then
    code = 204
  end
  if heldTokens and url == constants.TOKEN_ENDPOINT then
    table.insert(heldTokens, function()
      callback(nil, code, responseHeaders, body, context, url)
    end)
    return
  end
  callback(nil, code, responseHeaders, body, context, url)
end

local timers = {}
SetTimer = function(name, delay, callback, repeating)
  timers[name] = { delay = delay, callback = callback, repeating = repeating }
end
CancelTimer = function(name)
  timers[name] = nil
end

local props = {}
-- As on a controller, an update is also seen in Properties.
C4.UpdateProperty = function(_, name, value)
  props[name] = value
  Properties[name] = value
end
local sends = {}
C4.SendToProxy = function(_, idBinding, command, tParams)
  table.insert(sends, { idBinding = idBinding, command = command, params = tParams })
end

local function lastSend(command)
  for i = #sends, 1, -1 do
    if sends[i].command == command then
      return sends[i]
    end
  end
end

local function lastRequest(method, pattern)
  for i = #requests, 1, -1 do
    if requests[i].method == method and requests[i].url:find(pattern) then
      return requests[i]
    end
  end
end

-- CheckMinimumVersion compares driver.xml's minimum against the controller's.
C4.GetDriverConfigInfo = function(_, key)
  return ({ minimum_os_version = "3.3.0", version = "20261023", model = "Nuheat" })[key]
end
C4.GetVersionInfo = function()
  return { version = "4.3.0" }
end

Properties["Poll Interval"] = "60 seconds"
Properties["Authentication URL"] = ""
Properties["Log Level"] = "3 - Info"
Properties["Log Mode"] = "Off"

-- Source, not a build: both sides of every #ifdef run, and the DriverCentral
-- licensing client would take over OnDriverLateInit. A product id keeps the
-- license gate from stopping the account at its load.
package.preload["cloud-client-byte"] = function()
  return {}
end
require("lib.drivercentral").PRODUCT_ID = 999

local pushes = {}
ShimSetDevices({ [81] = { driverFileName = "control4_agent_notification.c4i", deviceName = "Push" } })
local sendToDevice = C4.SendToDevice
function C4:SendToDevice(id, command, params)
  if command == "SEND_NOTIFICATION" then
    table.insert(pushes, { id = id, params = params })
    return
  end
  return sendToDevice(self, id, command, params)
end

dofile(DRIVER)
OnDriverInit()
ShimLateInit()

T.section("a fresh driver waits to be linked")
T.contains("Account Status asks for Link Account", props["Account Status"], "Link Account")
T.eq("nothing polls", timers.NuheatPoll, nil)

T.section("Link Account signs in through Control4's redirect service")
EC.Link_Account()
local state = lastRequest("POST", "control4driversdev%.com/state$")
T.truthy("a state is registered on the development server", state)
T.eq("with the C4 OAuth API key", state and state.headers.Authorization, "c4-oauth-key")
T.contains(
  "the Authentication URL is Nuheat's authorize endpoint",
  props["Authentication URL"],
  constants.AUTH_ENDPOINT
)
T.contains("for this client", props["Authentication URL"], "client_id=test-client")
T.contains("with a PKCE challenge", props["Authentication URL"], "code_challenge_method=S256")
local challenge = props["Authentication URL"]:match("code_challenge=([%w%-_]+)")
T.truthy("base64url, unpadded", challenge and #challenge == 43)
local link = props["Authentication URL"]
Properties["Authentication URL"] = "edited"
OnPropertyChanged("Authentication URL")
T.eq("an edit to the link is undone", Properties["Authentication URL"], link)

timers["OAuth_Nuheat_Timer_CheckState"].callback()
local token = lastRequest("POST", "connect/token")
T.contains("the code is exchanged", token and token.data, "grant_type=authorization_code")
local verifier = token and token.data:match("code_verifier=([%w%-%._~]+)")
T.truthy("with the PKCE verifier", verifier)
T.eq(
  "whose SHA-256 is the challenge sent",
  verifier
    and (
      C4:Base64Encode(C4:Hash("SHA256", verifier, { return_encoding = "NONE" }))
        :gsub("%+", "-")
        :gsub("/", "_")
        :gsub("=", "")
    ),
  challenge
)
T.eq("and no client secret", token and token.data:match("client_secret=([^&]*)"), "")
T.eq("Account Status", props["Account Status"], "Linked")
T.eq("the link is cleared", props["Authentication URL"], "")
T.truthy("polling starts", timers.NuheatPoll and timers.NuheatPoll.repeating)
T.eq("every Poll Interval", timers.NuheatPoll.delay, 60 * 1000)

T.section("the account's thermostat is handed to its companion")
T.eq("the first read sets up a companion for the thermostat", props["Driver Status"], "Adding thermostat 1 of 1...")
local handoff = lastSend("updateThermostat")
T.truthy("UPDATE_THERMOSTAT is sent", handoff)
local device = JSON:decode(handoff.params.JSON)
T.eq("carrying the device object", device.SerialNumber, "1234567")
T.eq("named for the thermostat", device.Room, "Master Bathroom Floor")
local bindingId = handoff.idBinding

T.section("a companion's write is sent as a ThermostatUpdateModel")
requests = {}
device.SetPointTemp = 2500
device.Mode = 2
RFP.setThermostat(bindingId, "setThermostat", { JSON = JSON:encode(device) })
local put = lastRequest("PUT", "/api/v2/Mode/Hold$")
T.truthy("one PUT", put)
T.eq(
  "with the new setpoint and hold",
  JSON:decode(put.data),
  { serialNumber = "1234567", temperature = 2500, temperatureType = 0 }
)
T.eq("the write is not echoed to the companion", lastSend("updateThermostat"), handoff)
T.truthy("and a read-back is scheduled", timers.NuheatReadback)

T.section("a companion's refresh is answered with its thermostat and the link state")
sends = {}
RFP.refreshThermostat(bindingId, "refreshThermostat", {})
local again = lastSend("updateThermostat")
T.eq("UPDATE_THERMOSTAT to that binding", again and again.idBinding, bindingId)
T.eq("carrying the device object", again and JSON:decode(again.params.JSON).SerialNumber, "1234567")
local linkState = lastSend("authStatus")
T.eq("and the link state", linkState and linkState.params.LINKED, "true")
sends = {}
RFP.refreshThermostat(bindingId + 1, "refreshThermostat", {})
T.eq("a binding with no thermostat is not answered", #sends, 0)

T.section("while the license gate holds the account stopped, a refresh gets the link state only")
local DC = require("lib.drivercentral")
DC._licensed = false
sends = {}
RFP.refreshThermostat(bindingId, "refreshThermostat", {})
T.eq("the last device object is not handed over", lastSend("updateThermostat"), nil)
T.truthy("the link state is", lastSend("authStatus"))
DC._licensed = true

T.section("a 429 pauses polling for Retry-After")
apiStatus, apiHeaders = 429, { ["Retry-After"] = "120" }
timers.NuheatPoll.callback()
T.contains("Driver Status says so", props["Driver Status"], "Rate limited")
requests = {}
apiStatus, apiHeaders = 200, {}
timers.NuheatPoll.callback()
T.eq("the next poll inside the window sends nothing", #requests, 0)

T.section("a thermostat that leaves the account goes offline")
thermostats = {}
-- Past the rate-limit window from the section above.
local realTime = os.time
os.time = function()
  return realTime() + 3600
end
timers.NuheatPoll.callback()
os.time = realTime
T.truthy("GO_OFFLINE is sent", lastSend("goOffline"))
T.eq("Driver Status counts none", props["Driver Status"], "Connected (0 thermostats)")

T.section("every poll re-sends the link state with the device")
thermostats = { THERMOSTAT }
sends = {}
os.time = function()
  return realTime() + 3600
end
timers.NuheatPoll.callback()
os.time = realTime
local polled = lastSend("authStatus")
T.eq("to the thermostat's binding", polled and polled.idBinding, bindingId)
T.eq("linked", polled and polled.params.LINKED, "true")

T.section("a poll is skipped while the last one is still waiting")
local scripted = urlDo
local held = {}
urlDo = function(method, url, data, headers, callback, context)
  table.insert(requests, { method = method, url = url, data = data, headers = headers })
  table.insert(held, function()
    callback(nil, 200, {}, thermostats, context, url)
  end)
end
local function releaseHeld()
  local pending = held
  held = {}
  for _, release in ipairs(pending) do
    release()
  end
end
os.time = function()
  return realTime() + 3600
end
requests = {}
timers.NuheatPoll.callback()
T.eq("the first tick reads", #requests, 1)
timers.NuheatPoll.callback()
T.eq("the next tick sends nothing while it waits", #requests, 1)
EC.Refresh_Thermostats()
T.eq("Refresh Thermostats is not held back", #requests, 2)
releaseHeld()
timers.NuheatPoll.callback()
T.eq("once answered, polling resumes", #requests, 3)
releaseHeld()
urlDo = scripted

T.section("a failed poll says why in Driver Status")
apiStatus = 500
timers.NuheatPoll.callback()
T.contains("even with thermostats known", props["Driver Status"], "Error retrieving thermostats")
apiStatus = 200
timers.NuheatPoll.callback()
T.eq("and the next good poll clears it", props["Driver Status"], "Connected (1 thermostat)")

T.section("Refresh Thermostats can be programmed")
requests = {}
ExecuteCommand("Refresh Thermostats", {})
T.truthy("the command reads the thermostats", lastRequest("GET", "/api/v2/Thermostat$"))
os.time = realTime

T.section("the Account Linked condition tests the link")
T.truthy("Linked while linked", TC.ACCOUNT_LINKED("ACCOUNT_LINKED", { VALUE = "Linked", LOGIC = "EQUAL" }))
T.falsy("not Not Linked", TC.ACCOUNT_LINKED("ACCOUNT_LINKED", { VALUE = "Not Linked", LOGIC = "EQUAL" }))
T.truthy("and NOT_EQUAL inverts it", TC.ACCOUNT_LINKED("ACCOUNT_LINKED", { VALUE = "Not Linked", LOGIC = "NOT_EQUAL" }))

T.section("a new link that expires while linked keeps the account linked")
EC.Link_Account()
T.contains("a link is shown", props["Authentication URL"], constants.AUTH_ENDPOINT)
timers["OAuth_Nuheat_Timer_GetCodeStatusExpired"].callback()
T.eq("the link is cleared", props["Authentication URL"], "")
T.eq("Account Status is still Linked", props["Account Status"], "Linked")
T.truthy("and polling continues", timers.NuheatPoll)

T.section("a bound companion is told the link state")
sends = {}
OBC[bindingId](bindingId, "NUHEAT_THERMOSTAT", true)
local auth = lastSend("authStatus")
T.eq("on bind, to that binding", auth and auth.idBinding, bindingId)
T.eq("linked", auth and auth.params.LINKED, "true")

T.eq("setup and an expired replacement link stay quiet", #pushes, 0)
local now = realTime()
os.time = function(t)
  return t and realTime(t) or now
end

T.section("Unlink Account signs out and stops polling")
ShimPersistLand()
EC.Unlink_Account()
T.eq("Account Status", props["Account Status"], "Signed out")
T.eq("polling stops", timers.NuheatPoll, nil)
auth = lastSend("authStatus")
T.eq("the companion is told", auth and auth.params.LINKED, "false")
T.eq("why", auth and auth.params.STATUS, "Signed out")
T.truthy(
  "the condition reads Not Linked",
  TC.ACCOUNT_LINKED("ACCOUNT_LINKED", { VALUE = "Not Linked", LOGIC = "EQUAL" })
)

T.eq("manual unlink sends no push", #pushes, 0)
T.eq("manual unlink starts no timer", timers.NuheatLinkReminder, nil)

T.section("a sign-in link Control4 refuses is cleared, and says why")
stateStatus = 401
EC.Link_Account()
timers.OAuth_Nuheat_Timer_CheckState.callback()
stateStatus = 200
T.eq("the link is cleared", props["Authentication URL"], "")
T.eq("Account Status says why", props["Account Status"], "Control4's sign-in service refused the link")
auth = lastSend("authStatus")
T.eq("and so do the companions", auth and auth.params.STATUS, "Control4's sign-in service refused the link")

local function restartAccount()
  OnDriverDestroyed()
  T.eq("timer stopped", timers.NuheatLinkReminder, nil)
  ShimPersistLand()
  package.loaded["lib.persist"] = nil
  dofile(DRIVER)
  OnDriverInit()
  ShimLateInit()
end

T.section("Unlink Account while the sign-in is being renewed stays unlinked")
EC.Link_Account()
timers.OAuth_Nuheat_Timer_CheckState.callback()
T.eq("linked", props["Account Status"], "Linked")
ShimPersistLand()
heldTokens = {}
timers.OAuth_Nuheat_Timer_RefreshToken.callback()
T.eq("a renewal is on its way", #heldTokens, 1)
EC.Unlink_Account()
local renewal = heldTokens[1]
heldTokens = nil
renewal()
ShimPersistLand()
T.eq("Account Status", props["Account Status"], "Signed out")
T.eq("nothing polls", timers.NuheatPoll, nil)
restartAccount()
T.contains("nor after a restart", props["Account Status"], "Link Account")

T.section("Get Link pressed in the app starts a sign-in")
requests = {}
RFP.linkAccount(bindingId, "linkAccount", {})
T.truthy("a state is registered", lastRequest("POST", "control4driversdev%.com/state$"))
auth = lastSend("authStatus")
T.contains("the companion gets the link", auth and auth.params.LINK, constants.AUTH_ENDPOINT)
T.eq("still unlinked", auth and auth.params.LINKED, "false")

T.section("an expired link while a stored sign-in retries is not a rejection")
timers.OAuth_Nuheat_Timer_CheckState.callback()
restartAccount()
tokenStatus = 503
timers.OAuth_Nuheat_Timer_InitWithToken.callback()
EC.Link_Account()
timers.OAuth_Nuheat_Timer_GetCodeStatusExpired.callback()
T.eq("stored sign-in still pending", props["Account Status"], "Signing in...")
T.eq("no push while retrying", #pushes, 0)
T.eq("no reminder while retrying", timers.NuheatLinkReminder, nil)

T.section("one push on rejection and one every 24 hours across restarts")
tokenStatus = 400
timers.OAuth_Nuheat_Timer_RefreshToken.callback()
T.eq("one push", #pushes, 1)
T.eq("project push agent", pushes[1].id, 81)
T.eq("account identified", pushes[1].params.SUBJECT, "Test Device account disconnected")
T.contains("recovery instructions", pushes[1].params.MESSAGE, "Get Link")
T.eq("daily", timers.NuheatLinkReminder.delay, ONE_DAY)
EC.Link_Account()
timers.OAuth_Nuheat_Timer_GetCodeStatusExpired.callback()
T.eq("failed re-link stays quiet", #pushes, 1)
now = now + 3600
restartAccount()
T.eq("no restart push", #pushes, 1)
T.eq("remaining delay", timers.NuheatLinkReminder.delay, 23 * ONE_HOUR)
now = now + 23 * 3600
timers.NuheatLinkReminder.callback()
T.eq("second push", #pushes, 2)
T.eq("next day scheduled", timers.NuheatLinkReminder.delay, ONE_DAY)
tokenStatus = 200
EC.Link_Account()
timers.OAuth_Nuheat_Timer_CheckState.callback()
T.eq("relink cancels timer", timers.NuheatLinkReminder, nil)
ShimPersistLand()
T.eq("relink clears deadline", PersistGetValue("NuheatLinkReminder"), nil)

T.section("manual unlink cancels reminders after a rejected refresh")
tokenStatus = 400
timers.OAuth_Nuheat_Timer_RefreshToken.callback()
T.eq("a new rejection sends a push", #pushes, 3)
EC.Unlink_Account()
T.eq("unlink stays quiet", #pushes, 3)
T.eq("unlink cancels timer", timers.NuheatLinkReminder, nil)
ShimPersistLand()
T.eq("unlink clears deadline", PersistGetValue("NuheatLinkReminder"), nil)

T.section("Nuheat rejects a stored sign-in on startup without a push agent")
tokenStatus = 200
EC.Link_Account()
timers.OAuth_Nuheat_Timer_CheckState.callback()
restartAccount()
ShimSetDevices({})
tokenStatus = 400
timers.OAuth_Nuheat_Timer_InitWithToken.callback()
T.eq("missing agent keeps daily schedule", timers.NuheatLinkReminder.delay, ONE_DAY)
ShimSetDevices({ [82] = { driverFileName = "control4_agent_notification.c4i", deviceName = "Push" } })
now = now + 86400
timers.NuheatLinkReminder.callback()
T.eq("next day finds the new agent", pushes[4].id, 82)

T.section("reminders end a week after the first push")
for _ = 1, 6 do
  now = now + 86400
  timers.NuheatLinkReminder.callback()
end
T.eq("one push, then seven daily", #pushes, 10)
T.eq("then no timer", timers.NuheatLinkReminder, nil)
restartAccount()
T.eq("nor one after a restart", timers.NuheatLinkReminder, nil)

--- Link the account, then have Nuheat refuse its next refresh.
local function rejectSignIn()
  tokenStatus = 200
  EC.Link_Account()
  timers.OAuth_Nuheat_Timer_CheckState.callback()
  ShimPersistLand()
  tokenStatus = 400
  timers.OAuth_Nuheat_Timer_RefreshToken.callback()
end

T.section("a controller off for days sends one push, and a clock set back waits a day at most")
rejectSignIn()
T.eq("a push", #pushes, 11)
T.eq("Account Status says so in plain words", props["Account Status"], "Nuheat refused the sign-in")
now = now + 4 * 86400
restartAccount()
T.eq("one for the days missed", #pushes, 12)
now = now - 30 * 86400
restartAccount()
T.eq("none when the clock goes back", #pushes, 12)
T.eq("the next a day away", timers.NuheatLinkReminder.delay, ONE_DAY)
now = now + 86400
timers.NuheatLinkReminder.callback()
T.eq("and it is sent", #pushes, 13)

T.section("Sign-in Reminders off sends nothing")
local function reminders()
  return lastSend("authStatus").params.REMINDERS
end
Properties["Sign-in Reminders"] = "On"
RFP.setReminders(bindingId, "setReminders", { ON = "false" })
T.eq("turned off in the app: the property", props["Sign-in Reminders"], "Off")
T.eq("the reminders under way stop", timers.NuheatLinkReminder, nil)
restartAccount()
T.eq("and stay stopped", timers.NuheatLinkReminder, nil)
Properties["Sign-in Reminders"] = "Off"
rejectSignIn()
T.eq("a rejection is quiet", #pushes, 13)
T.eq("with no timer", timers.NuheatLinkReminder, nil)
T.eq("the companions are told", reminders(), "false")
RFP.setReminders(bindingId, "setReminders", { ON = "true" })
T.eq("turned on in the app: the property", props["Sign-in Reminders"], "On")
T.eq("the companions are told", reminders(), "true")
T.eq("no push for the sign-in already lost", #pushes, 13)
rejectSignIn()
T.eq("the next one is pushed", #pushes, 14)
EC.Reset_Driver({ ["Are You Sure?"] = "Yes" })
T.eq("reset cancels active reminders", timers.NuheatLinkReminder, nil)
T.eq("reset stays quiet", #pushes, 14)
os.time = realTime

T.section("a build without secrets says so")
constants.CLIENT_ID = "__NUHEAT_CLIENT_ID__"
dofile(DRIVER)
ShimLateInit()
T.eq("Driver Status", props["Driver Status"], "Not configured")
T.contains("Account Status", props["Account Status"], "no Nuheat API credentials")

T.finish()
