<!-- Copyright 2026 Finite Labs, LLC. Licensed under the GNU AGPL-3.0. -->

<style>
@media print {
   .noprint {
      visibility: hidden;
      display: none;
   }
   * {
        -webkit-print-color-adjust: exact;
        print-color-adjust: exact;
    }
}
</style>

<img alt="Nuheat Thermostat" src="./images/header.png" width="500"/>

______________________________________________________________________

# <span style="color:#FF0547">Overview</span>

> DISCLAIMER: This software is neither affiliated with nor endorsed by either
> Control4 or Nuheat (Chemelex).

A Control4 thermostat for one Nuheat Signature or Conductor floor-heating
thermostat, used with the **Nuheat** driver.

# <span style="color:#FF0547">Index</span>

<div style="font-size: small">

- [System Requirements](#system-requirements)
- [Features](#features)
- [Compatibility](#compatibility)
- [Installer Setup](#installer-setup)
  - [Adding the Driver](#adding-the-driver)
  - [Driver Properties](#driver-properties)
    <!-- #ifdef DRIVERCENTRAL -->
    - [Cloud Settings](#cloud-settings)
    <!-- #endif -->
    - [Driver Settings](#driver-settings)
  - [Driver Actions](#driver-actions)
  - [Connections](#connections)
- [Schedules and Holds](#schedules-and-holds)
- [Linking from the Control4 App](#linking-from-the-control4-app)

<!-- #ifdef DRIVERCENTRAL -->

- [Developer Information](#developer-information)

<!-- #endif -->

- [Support](#support)
- [Changelog](#changelog)

</div>

# <span style="color:#FF0547">System Requirements</span>

- Control4 OS 3.3+
- The **Nuheat** driver, linked to the account the thermostat is on

# <span style="color:#FF0547">Features</span>

- Floor temperature, heat setpoint, and Heat or Off mode
- Until Next and Permanent holds
- Fahrenheit or Celsius, chosen in Navigator
- Floor temperature as a connection for other drivers

# <span style="color:#FF0547">Compatibility</span>

Works with the Nuheat Signature and Conductor thermostats on the **Nuheat**
driver's account. They only heat, so there is no Cool or Auto mode. The setpoint
ranges from 41 to 104 °F (5 to 40 °C).

# <span style="color:#FF0547">Installer Setup</span>

## Adding the Driver

1. Add the **Nuheat** driver and link the account (see that driver's
   documentation).
1. The Nuheat driver adds a **Nuheat Thermostat** for each thermostat on the
   account and connects it. If one is missing, run the Nuheat driver's **Add
   Thermostats** action.
1. Check that it is in the right room, then run
   [Show Only in This Room](#show-only-in-this-room).
1. To add one by hand, add a **Nuheat Thermostat** and bind its
   [Nuheat Thermostat](#nuheat-thermostat-consumer) connection. If Composer's
   Search tab doesn't list it, install `nuheat_thermostat.c4z` from the same
   download as the Nuheat driver first.

## Driver Properties

<!-- #ifdef DRIVERCENTRAL -->

### Cloud Settings

#### Cloud Status (read-only)

Displays the DriverCentral cloud license status.

#### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates via DriverCentral. Changing it on
the Nuheat driver or any Nuheat Thermostat driver changes it on all of them.

<!-- #endif -->

### Driver Settings

#### Driver Status (read-only)

Displays the current status of the driver.

<div style="font-size: small">

| Status                   | Meaning                                                                                                                                                               |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Online`                 | The thermostat is connected.                                                                                                                                          |
| `Offline`                | Nuheat reports the thermostat offline, it was removed from the account, or the account isn't linked. Check the thermostat's Wi-Fi and the **Nuheat** driver's status. |
| `Waiting for thermostat` | Nothing has come from the **Nuheat** driver yet. Check that the [Nuheat Thermostat](#nuheat-thermostat-consumer) connection is bound and that driver is `Connected`.  |

</div>

#### Driver Version (read-only)

Displays the current version of the driver.

#### Thermostat Name (read-only)

Displays the thermostat's name in the Nuheat app.

#### Auto Rename Driver \[ Off | **_On_** \]

When On, this driver is named after its thermostat in the Nuheat app, and is
renamed when the thermostat is renamed there. Set it to Off to give the driver a
name of your own.

#### Serial ID (read-only)

Displays the serial number of the Nuheat thermostat this driver is connected to.

<!-- #ifdef DRIVERCENTRAL -->

#### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug \]

Sets the logging level. Default is `3 - Info`. While a Support Code has
Composer's Lua tab open, it also offers `5 - Trace` and `6 - Ultra`.

<!-- #else -->

#### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug | 5 - Trace | 6 - Ultra \]

Sets the logging level. Default is `3 - Info`.

<!-- #endif -->

#### Log Mode \[ **_Off_** | Print | Log | Print and Log \]

Sets the logging mode. Default is `Off`. It goes back to `Off` after 3 hours.

<!-- #ifdef DRIVERCENTRAL -->

#### Support Code

Leave it blank unless Finite Labs support gives you a code: for an hour, it
opens Composer's Lua tab to this driver and adds `5 - Trace` and `6 - Ultra` to
Log Level.

#### Cloud Monitoring \[ Disabled | **_Enabled_** \]

When Enabled, the driver sends Finite Labs a short report once an hour, and a
report of each error it hits, at most 10 a minute, so problems in the driver can
be found and fixed. Set it to Disabled to send nothing.

A report holds the controller's MAC address and OS version, the driver's name,
version, device ID and DriverCentral license status, how much memory the driver
uses, and the sizes of its largest internal tables. An error report also holds
the error message and where in the driver it happened. Before a message is sent,
anything in it that looks like a password, token, key, network address or email
address is removed.

The Diagnostics Snapshot action prints a report in the Lua output, and sends it
only while Cloud Monitoring is Enabled.

<!-- #endif -->

## Driver Actions

### Show Only in This Room

Shows this thermostat in the room it is in, and hides it in every other room.
Run it again after moving the thermostat to another room. The room doesn't use
it as the room's own thermostat, because it reads the floor.

## Connections

### Nuheat Thermostat (consumer)

Connects this driver to its thermostat on the **Nuheat** driver. It is normally
bound for you.

### Temperature (provider)

Gives the floor temperature to another driver that takes a temperature
connection.

# <span style="color:#FF0547">Schedules and Holds</span>

The thermostat follows its own weekly schedule, which is set in the Nuheat app.
Nuheat doesn't let other systems edit it, so it isn't shown in Control4.

Changing the temperature holds it until the next scheduled event. If a Permanent
hold is on, it stays on at the new temperature. Set the hold to Off to go back
to the schedule.

Off mode holds the thermostat at 41 °F (5 °C), which the Nuheat app shows as
Standby. Turning it back to Heat resumes the schedule. Changing the temperature
while it is Off turns the heat on until the next scheduled event.

# <span style="color:#FF0547">Linking from the Control4 App</span>

While the Nuheat account isn't linked, the thermostat shows "Sign in to Nuheat
from Extras". To link it from the Control4 app, open the thermostat, go to
**Extras**, press **Get Link**, type the link it shows into a web browser within
ten minutes, and sign in to Nuheat. Every thermostat on the account then
reconnects.

**Sign-in Reminders**, also in Extras, turns the push notifications about a lost
sign-in on or off. It is the **Nuheat** driver's setting, so changing it on one
thermostat changes it on every thermostat on the account.

The first link is made from the **Nuheat** driver, before any thermostat is
added.

<!-- #ifdef DRIVERCENTRAL -->

# <span style="color:#FF0547">Developer Information</span>

<p align="center">
<img alt="Finite Labs" src="./images/finite-labs-logo.png" width="400"/>
</p>

Copyright © 2026 Finite Labs LLC

All information contained herein is, and remains the property of Finite Labs LLC
and its suppliers, if any. The intellectual and technical concepts contained
herein are proprietary to Finite Labs LLC and its suppliers and may be covered
by U.S. and Foreign Patents, patents in process, and are protected by trade
secret or copyright law. Dissemination of this information or reproduction of
this material is strictly forbidden unless prior written permission is obtained
from Finite Labs LLC. For the latest information, please visit
https://drivercentral.io/platforms/control4-drivers/utility/nuheat

<!-- #endif -->

# <span style="color:#FF0547">Support</span>

<!-- #ifdef DRIVERCENTRAL -->

If you have any questions or issues integrating this driver with Control4, you
can contact us at [%%SUPPORT_EMAIL%%](mailto:__SUPPORT_EMAIL__) or call/text us
at [%%SUPPORT_PHONE%%](tel:__SUPPORT_PHONE__).

<!-- #else -->

If you have any questions or issues integrating this driver with Control4, you
can file an issue on GitHub:

https://github.com/finitelabs/control4-nuheat/issues/new

<a href="https://www.buymeacoffee.com/derek.miller" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

<!-- #endif -->

<!-- #embed-changelog -->
