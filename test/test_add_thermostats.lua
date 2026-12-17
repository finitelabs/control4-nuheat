-- The account driver's companions: a thermostat found for the first time gets one by itself, Add Thermostats gives
-- every thermostat one, each in the room its name names, an unconnected one is reused and renamed, a deleted one stays
-- deleted until the action, an update adds nothing for thermostats it had, and companions of thermostats that left the
-- account are renamed. Account Linked / Account Not Linked fire on real changes only.
--
-- Run from the driver root:
--   make test
-- or:
--   ./test/run_test.sh test_add_thermostats.lua

local T = require("testlib")

require("c4_shim")

local root = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. ".."
local DRIVER = root .. "/drivers/nuheat/driver.lua"

local constants = require("constants")
constants.CLIENT_ID = "test-client"
constants.C4_OAUTH_API_KEY = "c4-oauth-key"
constants.C4_LINK_API_KEY = ""
constants.C4_OAUTH_PRODUCTION = ""

local function thermostat(serial, name)
  return {
    serialNumber = serial,
    name = name,
    setPointTemperature = 2333,
    mode = 1,
    online = true,
    isHeating = false,
    currentTemperature = 2378,
  }
end

require("drivers-common-public.global.lib")
require("drivers-common-public.global.url")
require("drivers-common-public.global.timer")
require("nuheat.client")

-- ─── Scripted services ─────────────────────────────────────────────────────

local thermostats = {
  thermostat("111", "Master Bathroom Floor"),
  thermostat("222", "Kitchen"),
  thermostat("333", "Garage Slab"),
}
urlDo = function(method, url, _data, _headers, callback, context)
  local code, body = 404, nil
  if url == "https://apps.control4driversdev.com/state" and method == "POST" then
    code, body = 200, { nonce = "nonce-1", expiresAt = os.time() + 300 }
  elseif url:find("^https://apps%.control4driversdev%.com/state%?") then
    code, body = 200, { code = "auth-code" }
  elseif url == constants.TOKEN_ENDPOINT then
    code, body = 200, { access_token = "access-1", refresh_token = "refresh-1", expires_in = 3600 }
  elseif url == constants.API_BASE .. "/api/v2/Thermostat" and method == "GET" then
    code, body = 200, thermostats
  end
  callback(nil, code, {}, body, context, url)
end

local props = {}
C4.UpdateProperty = function(_, name, value)
  props[name] = value
  Properties[name] = value
end
C4.SendToProxy = function() end

local events = {}
local EVENT_NAMES = { "Account Linked", "Account Not Linked" }
C4.FireEventByID = function(_, id)
  events[#events + 1] = EVENT_NAMES[id]
end

RefreshNavs = function() end

local told = {}
local sendToDevice = C4.SendToDevice
C4.SendToDevice = function(self, deviceId, command, params, ...)
  if command == "SET_DEVICE_HIDDEN_STATE" then
    told[#told + 1] = { room = deviceId, proxy = params.DEVICE_ID, hidden = params.IS_HIDDEN }
  end
  return sendToDevice(self, deviceId, command, params, ...)
end

-- ─── A project: rooms, an unconnected companion, and this driver ────────────

local ME = C4:GetDeviceID()
local FILE = "nuheat_thermostat.c4z"
local ACCOUNT_ROOM, MASTER, KITCHEN, BATH = 19, 40, 41, 42
local SPARE = 800

--- The project as it starts: four rooms and one companion the integrator added and connected to nothing.
local function project()
  ShimSetDevices({
    [ACCOUNT_ROOM] = { deviceName = "Utility", driverFileName = "roomdevice.c4i" },
    [MASTER] = { deviceName = "Master Bathroom", driverFileName = "roomdevice.c4i" },
    [KITCHEN] = { deviceName = "Kitchen", driverFileName = "roomdevice.c4i" },
    [BATH] = { deviceName = "Bathroom", driverFileName = "roomdevice.c4i" },
    [SPARE] = {
      deviceName = "Nuheat Thermostat",
      driverFileName = FILE,
      roomId = BATH,
      proxies = { [SPARE + 1] = true },
    },
    [SPARE + 1] = { deviceName = "Nuheat Thermostat", driverFileName = "thermostatV2.c4i", roomId = BATH },
    [ME] = { deviceName = "Nuheat", driverFileName = "nuheat.c4z", roomId = ACCOUNT_ROOM },
  })
  ShimSetRoom(ACCOUNT_ROOM)
  ShimSetDriverFiles({ FILE })
end

--- The companion bound to a thermostat's binding, and its proxy.
--- @param serial string
--- @return integer|nil companion
--- @return integer|nil proxy
local function companionOf(serial)
  local binding = require("lib.bindings"):getDynamicBinding(constants.BINDING_NAMESPACE, serial)
  local id = binding and next(C4:GetBoundConsumerDevices(ME, binding.bindingId) or {})
  return id, id and tonumber((C4:GetProxyDevicesById(id)))
end

--- @param deviceId integer
--- @return integer|nil
local function roomOf(deviceId)
  local device = deviceId and C4:GetDevices({ DeviceIds = tostring(deviceId) })[deviceId]
  return device and device.roomId
end

--- Answers every add and fires the setup's own timers, not the account's, until the setup under way ends.
local function settle()
  local companions = require("lib.companions")
  for _ = 1, 50 do
    ShimAnswerAdds()
    local names = {}
    for name in pairs(rawget(_G, "Timer") or {}) do
      if type(name) == "string" and not name:find("^Nuheat") and not name:find("^OAuth") and name ~= "UpdateCheck" then
        names[#names + 1] = name
      end
    end
    if #names > 0 then
      ShimFireTimers(unpack(names))
    end
    if not companions.running and ShimPendingAdds() == 0 then
      break
    end
  end
end

--- A poll of the account, and whatever setup it starts, to its end.
local function poll()
  ShimFireTimers("NuheatPoll")
  settle()
end

--- @return integer count The companions of the driver file in the project.
local function companionCount()
  local n = 0
  for _ in pairs(C4:GetDevicesByC4iName(FILE) or {}) do
    n = n + 1
  end
  return n
end

C4.GetDriverConfigInfo = function(_, key)
  return ({ minimum_os_version = "3.3.0", version = "20261025", model = "Nuheat" })[key]
end
C4.GetVersionInfo = function()
  return { version = "4.3.0" }
end
Properties["Poll Interval"] = "60 seconds"
Properties["Authentication URL"] = ""
Properties["Log Level"] = "3 - Info"
Properties["Log Mode"] = "Off"
package.preload["cloud-client-byte"] = function()
  return {}
end
-- A product id keeps the license gate from stopping the account at its load.
require("lib.drivercentral").PRODUCT_ID = 999

project()
dofile(DRIVER)
OnDriverInit()
ShimLateInit()

T.section("before linking")
EC.Add_Thermostats()
T.contains("Add Thermostats asks for a link", props["Driver Status"], "Link the account")
T.eq("and adds nothing", ShimPendingAdds(), 0)

T.section("a first link fires Account Linked, and the first read sets up every thermostat by itself")
EC.Link_Account()
ShimFireTimers("OAuth_Nuheat_Timer_CheckState")
settle()
T.eq("Account Status", props["Account Status"], "Linked")
T.eq("one event", events, { "Account Linked" })
local spareFor = select(1, companionOf("333"))
T.eq("the unconnected companion is reused for the first by name, Garage Slab", spareFor, SPARE)
T.eq("and renamed for it", C4:GetDeviceDisplayName(SPARE + 1), "Garage Slab")
T.eq("it is left in the room it was in", roomOf(SPARE), BATH)
local kitchen, kitchenProxy = companionOf("222")
T.truthy("Kitchen gets a new one", kitchen and kitchen ~= SPARE)
T.eq("in the room of the same name", roomOf(kitchen), KITCHEN)
T.eq("named for the thermostat", C4:GetDeviceDisplayName(kitchenProxy), "Kitchen")
local bath, bathProxy = companionOf("111")
T.eq("Master Bathroom Floor goes in Master Bathroom, not Bathroom", roomOf(bath), MASTER)
T.eq("named for it", C4:GetDeviceDisplayName(bathProxy), "Master Bathroom Floor")
local hidden = false
for _, t in ipairs(told) do
  hidden = hidden or t.hidden
end
T.eq("no room is told to hide one", hidden, false)
T.eq("Driver Status when done", props["Driver Status"], "Connected (3 thermostats)")
T.eq("three companions in all", companionCount(), 3)

T.section("a poll that finds nothing new adds nothing, and the action adds nothing either")
poll()
T.eq("no new companion from the poll", companionCount(), 3)
EC.Add_Thermostats()
T.contains("Driver Status says so", props["Driver Status"], "already has a driver")
settle()
T.eq("none from the action", companionCount(), 3)

T.section("a new thermostat gets one by itself, in the account's room when no room name matches")
thermostats[#thermostats + 1] = thermostat("444", "Sunroom")
poll()
local sun = companionOf("444")
T.truthy("Sunroom gets one", sun)
T.eq("in the account driver's room", roomOf(sun), ACCOUNT_ROOM)
T.eq("four in all", companionCount(), 4)

T.section("a room's name only counts as whole words")
thermostats[#thermostats + 1] = thermostat("446", "Kitchenette Floor")
poll()
T.eq("Kitchenette Floor doesn't go in Kitchen", roomOf(companionOf("446")), ACCOUNT_ROOM)

T.section("a thermostat found while a setup runs gets one when that setup ends")
thermostats[#thermostats + 1] = thermostat("447", "Hall")
ShimFireTimers("NuheatPoll")
T.truthy("a setup is under way", require("lib.companions").running)
thermostats[#thermostats + 1] = thermostat("448", "Landing")
ShimFireTimers("NuheatPoll")
settle()
poll()
T.truthy("the first gets one", companionOf("447"))
T.truthy("so does the one found while it ran, at the next read", companionOf("448"))

T.section("a companion the integrator deletes stays deleted until Add Thermostats")
C4:Unbind(sun, 5002)
ShimSetDeviceHidden(sun, true)
thermostats[#thermostats + 1] = thermostat("555", "Office")
poll()
T.truthy("the next new thermostat gets one", companionOf("555"))
T.eq("the deleted one isn't added back by itself", companionOf("444"), nil)
EC.Add_Thermostats()
settle()
T.truthy("the action adds it back", companionOf("444"))

T.section("a thermostat that leaves the account is marked")
table.remove(thermostats, 2)
poll()
EC.Add_Thermostats()
settle()
T.eq("its companion is renamed", C4:GetDeviceDisplayName(kitchenProxy), "Kitchen - REMOVED FROM NUHEAT")
EC.Add_Thermostats()
settle()
T.eq("only once", C4:GetDeviceDisplayName(kitchenProxy), "Kitchen - REMOVED FROM NUHEAT")

T.section("a thermostat that comes back gets its name back")
local before = companionCount()
table.insert(thermostats, 2, thermostat("222", "Kitchen"))
poll()
EC.Add_Thermostats()
settle()
T.eq("the suffix is removed", C4:GetDeviceDisplayName(kitchenProxy), "Kitchen")
T.eq("and no new companion is added", companionCount(), before)

T.section("losing the sign-in fires Account Not Linked once")
events = {}
EC.Unlink_Account()
T.eq("one event", events, { "Account Not Linked" })
EC.Unlink_Account()
T.eq("not again while unlinked", events, { "Account Not Linked" })

T.section("a restart with no stored sign-in")
events = {}
local authSends = {}
C4.SendToProxy = function(_, idBinding, command, tParams)
  if command == "authStatus" then
    authSends[#authSends + 1] = { idBinding = idBinding, linked = tParams.LINKED }
  end
end
dofile(DRIVER)
OnDriverInit()
ShimLateInit()
T.eq("fires no event", events, {})
T.eq("tells each restored thermostat binding", #authSends, 8)
T.eq("that the account is not linked", authSends[1] and authSends[1].linked, "false")

T.section("an item updated from a version with no record adds nothing for the thermostats it had")
C4.SendToProxy = function() end
persist = require("lib.persist")
persist:delete("CompanionsSetUp")
C4:Unbind(select(1, companionOf("111")), 5002)
dofile(DRIVER)
OnDriverInit()
ShimLateInit()
EC.Link_Account()
ShimFireTimers("OAuth_Nuheat_Timer_CheckState")
settle()
T.eq("a thermostat it had a binding for, left unconnected, gets none by itself", companionOf("111"), nil)
thermostats[#thermostats + 1] = thermostat("666", "Den")
poll()
T.truthy("one found after the update does", companionOf("666"))

T.section("Reset Driver forgets every thermostat, so the next read sets them up again")
EC.Reset_Driver({ ["Are You Sure?"] = "Yes" })
T.eq("the record is empty", require("lib.persist"):get("CompanionsSetUp"), {})

T.finish()
