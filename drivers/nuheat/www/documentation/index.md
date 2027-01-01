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

<img alt="Nuheat" src="./images/header.png" width="500"/>

______________________________________________________________________

# <span style="color:#FF0547">Overview</span>

> DISCLAIMER: This software is neither affiliated with nor endorsed by either
> Control4 or Nuheat (Chemelex).

Control [Nuheat Signature and Conductor](https://www.nuheat.com) floor-heating
thermostats from Control4. Link the homeowner's Nuheat account once, and the
driver adds a Control4 thermostat for each one on it, with its floor
temperature, setpoint, mode and hold.

You or the homeowner sign in on Nuheat's own page, so the Nuheat password is
never entered in Control4.

# <span style="color:#FF0547">Index</span>

<div style="font-size: small">

- [System Requirements](#system-requirements)
- [Included Drivers](#included-drivers)
  - [Nuheat](#nuheat)
  - [Nuheat Thermostat](#nuheat-thermostat)
- [Compatibility](#compatibility)
- [Installer Setup](#installer-setup)
  <!-- #ifdef DRIVERCENTRAL -->
  - [DriverCentral Cloud Setup](#drivercentral-cloud-setup)
  <!-- #endif -->
  - [Driver Installation](#driver-installation)
  - [Linking the Homeowner's Nuheat Account](#linking-the-homeowners-nuheat-account)
  - [Driver Setup](#driver-setup)
    - [Driver Properties](#driver-properties)
      - [Cloud Settings](#cloud-settings)
      - [Account Settings](#account-settings)
      - [Driver Settings](#driver-settings)
      - [Nuheat Settings](#nuheat-settings)
    - [Driver Actions](#driver-actions)
  - [Connections](#connections)
  - [Programming Reference](#programming-reference)

<!-- #ifdef DRIVERCENTRAL -->

- [Developer Information](#developer-information)

<!-- #endif -->

- [Support](#support)
- [Changelog](#changelog)

</div>

# <span style="color:#FF0547">System Requirements</span>

- Control4 OS 3.3+
- A Nuheat account with at least one Signature or Conductor thermostat set up in
  the Nuheat app
- Internet access from the Control4 controller

# <span style="color:#FF0547">Included Drivers</span>

## Nuheat

The account driver, and the only one you add. It links to the Nuheat account and
adds a **Nuheat Thermostat** driver for each thermostat on it.

**Key features:**

- One sign-in for every thermostat on the account, from a short link you can
  send to the homeowner
- Finds the thermostats, then adds, connects and names a driver for each
- Events and a conditional for the account being linked or not

## Nuheat Thermostat

A Control4 thermostat for one Nuheat thermostat.

**Key features:**

- Floor temperature, heat setpoint, and Heat or Off mode
- Until Next and Permanent holds
- Floor temperature as a connection for other drivers

# <span style="color:#FF0547">Compatibility</span>

This driver works with Nuheat Signature and Nuheat Conductor thermostats.

Nuheat doesn't let other systems edit a thermostat's schedule, so it isn't shown
in Control4. Set it in the Nuheat app, and it keeps running on the thermostat.

# <span style="color:#FF0547">Installer Setup</span>

> ⚠️ Only a **_single_** Nuheat driver is required per Nuheat account.

<!-- #ifdef DRIVERCENTRAL -->

## DriverCentral Cloud Setup

> If you already have the
> [DriverCentral Cloud driver](https://drivercentral.io/platforms/control4-drivers/utility/drivercentral-cloud-driver/)
> installed in your project you can continue to
> [Driver Installation](#driver-installation).

This driver relies on the DriverCentral Cloud driver to manage licensing and
automatic updates. If you are new to using DriverCentral you can refer to their
[Cloud Driver](https://help.drivercentral.io/407519-Cloud-Driver) documentation
for setting it up.

<!-- #endif -->

## Driver Installation

<!-- #ifdef DRIVERCENTRAL -->

1. Download the latest `control4-nuheat.zip` from
   [DriverCentral](https://drivercentral.io/platforms/control4-drivers/utility/nuheat).

1. Extract and
   [install](https://www.control4.com/help/c4/software/cpro/dealer-composer-help/content/composerpro_userguide/adding_drivers_manually.htm)
   `nuheat.c4z`. The **Nuheat Thermostat** driver comes with it.

1. Use the "Search" tab to find the "Nuheat" driver and add it to your project.

1. Select the newly added driver in the "System Design" tab. You will notice
   that the `Cloud Status` reflects the license state. If you have purchased a
   license it will show `License Activated`, otherwise `Trial Running` and
   remaining trial duration.

1. You can refresh license status by selecting the "DriverCentral Cloud" driver
   in the "System Design" tab and perform the "Check Drivers" action.
   <br><img alt="Check Drivers" src="./images/check-drivers.png" width="300"/>

1. Run the [Link Account](#link-account) action. The
   [`Authentication URL`](#authentication-url) property shows a link. Open it
   within ten minutes, sign in to Nuheat, and allow access. If the account is
   the homeowner's, see
   [Linking the Homeowner's Nuheat Account](#linking-the-homeowners-nuheat-account).

1. After a few moments the [`Driver Status`](#driver-status-read-only) will
   display `Connected` with the number of thermostats found. If it doesn't,
   [`Account Status`](#account-status-read-only) shows why.

1. The driver adds a **Nuheat Thermostat** driver for each thermostat, connects
   it, and names it after the thermostat. Each goes in the room whose name is in
   the thermostat's name, as "Master Bathroom" for "Master Bathroom Floor", or
   in this driver's room when there is none.

1. Move any thermostat that is in the wrong room, then run each one's **Show
   Only in This Room** action. Until you do, it shows in every room.

<!-- #else -->

1. Download the latest `control4-nuheat.zip` from
   [Github](https://github.com/finitelabs/control4-nuheat/releases/latest).

1. Extract and
   [install](https://www.control4.com/help/c4/software/cpro/dealer-composer-help/content/composerpro_userguide/adding_drivers_manually.htm)
   `nuheat.c4z`. The **Nuheat Thermostat** driver comes with it.

1. Use the "Search" tab to find the "Nuheat" driver and add it to your project.

1. Run the [Link Account](#link-account) action. The
   [`Authentication URL`](#authentication-url) property shows a link. Open it
   within ten minutes, sign in to Nuheat, and allow access. If the account is
   the homeowner's, see
   [Linking the Homeowner's Nuheat Account](#linking-the-homeowners-nuheat-account).

1. After a few moments the [`Driver Status`](#driver-status-read-only) will
   display `Connected` with the number of thermostats found. If it doesn't,
   [`Account Status`](#account-status-read-only) shows why.

1. The driver adds a **Nuheat Thermostat** driver for each thermostat, connects
   it, and names it after the thermostat. Each goes in the room whose name is in
   the thermostat's name, as "Master Bathroom" for "Master Bathroom Floor", or
   in this driver's room when there is none.

1. Move any thermostat that is in the wrong room, then run each one's **Show
   Only in This Room** action. Until you do, it shows in every room.

<!-- #endif -->

The **Nuheat Thermostat** driver has its own documentation, which you can open
from Composer Pro.

## Linking the Homeowner's Nuheat Account

You don't need the homeowner's password. Run [Link Account](#link-account), copy
the [`Authentication URL`](#authentication-url), and send it to them. They open
it on any phone or computer within ten minutes, sign in to Nuheat, and allow
access. The driver stays linked from then on, across reboots and updates. If the
link expires first, run Link Account again for a new one.

Once the thermostats are added, the homeowner can also link the account from the
Control4 app. While the account isn't linked, each Nuheat thermostat shows "Sign
in to Nuheat from Extras". They open the thermostat, go to **Extras**, and press
**Get Link**. The link it shows can't be tapped or copied, so they type it into
a web browser within ten minutes, sign in to Nuheat, and allow access.

If Nuheat ends the sign-in, the driver sends the homeowner a push notification
with these steps, then one a day for a week until the account is linked again.
[Sign-in Reminders](#sign-in-reminders--off--on-) turns them off.

## Driver Setup

### Driver Properties

#### Cloud Settings

<!-- #ifdef DRIVERCENTRAL -->

##### Cloud Status (read-only)

Displays the DriverCentral cloud license status. Without an active license,
[Driver Status](#driver-status-read-only) reads `No active license` and the
thermostats show offline until a license is active again. The driver stops once
five minutes pass without a license, and connects again as soon as one is
active.

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates via DriverCentral. Changing it on
the Nuheat driver or any Nuheat Thermostat driver changes it on all of them.

<!-- #else -->

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates from GitHub releases.

##### Update Channel \[ **_Production_** | Prerelease \]

Sets the update channel for which releases are considered during automatic
updates from GitHub releases.

<!-- #endif -->

#### Account Settings

##### Account Status (read-only)

Displays whether the driver is linked to the Nuheat account. It reads `Linked`,
asks you to open the [`Authentication URL`](#authentication-url), or says why
the last sign-in failed, as `The sign-in link expired`.

##### Authentication URL

Displays the link to open to sign in to Nuheat, after you run
[Link Account](#link-account). Copy it into a browser or send it to the
homeowner. It is empty the rest of the time.

##### Sign-in Reminders \[ Off | **_On_** \]

When On, the driver sends a push notification when Nuheat ends the sign-in, then
one a day for a week until the account is linked again. The notification names
this driver and says how to sign in from the Control4 app. Unlinking the account
yourself sends none.

Turn it off if the project already sends a notification from the
[Account Not Linked](#events) event. Turning it off also stops reminders already
under way. The homeowner can change the same setting from the **Extras** of any
Nuheat thermostat.

Notifications need the project's Push Notification agent and a 4Sight or Connect
subscription. The homeowner's Control4 account sets who receives them.

#### Driver Settings

##### Driver Status (read-only)

Displays the current status of the driver.

<div style="font-size: small">

| Status                                                      | Meaning                                                                                                                                                                                      |
| ----------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Not connected`                                             | The account isn't linked. Run [Link Account](#link-account). [`Account Status`](#account-status-read-only) shows why if a sign-in failed.                                                    |
| `Connecting`                                                | Signing in to Nuheat after a restart. The driver keeps trying. If it stays, check the controller's internet access.                                                                          |
| `Connected (2 thermostats)`                                 | Linked, with the number of thermostats on the account.                                                                                                                                       |
| `Error retrieving thermostats: ...`                         | Linked, but the thermostats couldn't be read, with the reason. The driver tries again at the next [`Poll Interval`](#poll-interval--30-seconds--60-seconds--120-seconds--300-seconds-).      |
| `Rate limited by Nuheat; retrying in 60s`                   | Nuheat is refusing requests for now. The driver continues by itself. If it happens often, set a longer [`Poll Interval`](#poll-interval--30-seconds--60-seconds--120-seconds--300-seconds-). |
| `Adding thermostat 1 of 2...`                               | The driver is adding the **Nuheat Thermostat** drivers.                                                                                                                                      |
| `Load the Nuheat Thermostat driver on the controller first` | The controller couldn't add the driver. Install `nuheat_thermostat.c4z` from the same download, then run [Add Thermostats](#add-thermostats).                                                |
| `1 thermostat(s) got no driver`                             | Run [Add Thermostats](#add-thermostats) again.                                                                                                                                               |

</div>

<!-- #ifdef DRIVERCENTRAL -->

Without an active license, Driver Status reads `No active license`; see
[Cloud Status](#cloud-status-read-only).

<!-- #endif -->

##### Driver Version (read-only)

Displays the current version of the driver.

<!-- #ifdef DRIVERCENTRAL -->

##### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug \]

Sets the logging level. Default is `3 - Info`. While a Support Code has
Composer's Lua tab open, it also offers `5 - Trace` and `6 - Ultra`.

<!-- #else -->

##### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug | 5 - Trace | 6 - Ultra \]

Sets the logging level. Default is `3 - Info`.

<!-- #endif -->

##### Log Mode \[ **_Off_** | Print | Log | Print and Log \]

Sets the logging mode. Default is `Off`. It goes back to `Off` after 3 hours.

<!-- #ifdef DRIVERCENTRAL -->

##### Support Code

Leave it blank unless Finite Labs support gives you a code: for an hour, it
opens Composer's Lua tab to this driver and adds `5 - Trace` and `6 - Ultra` to
Log Level.

##### Cloud Monitoring \[ Disabled | **_Enabled_** \]

When Enabled, the driver sends Finite Labs a short report once an hour, and a
report of each error it hits, at most 10 a minute, so problems in the driver can
be found and fixed. Set it to Disabled to send nothing.

A report holds the controller's MAC address and OS version, the driver's name,
version, device ID and DriverCentral license status, how much memory the driver
uses, and the sizes of its largest internal tables. An error report also holds
the error message and where in the driver it happened. Before a message is sent,
anything in it that looks like a password, token, key, network address or email
address is removed.

<!-- #endif -->

#### Nuheat Settings

##### Poll Interval \[ 30 seconds | **_60 seconds_** | 120 seconds | 300 seconds \]

Sets how often the driver reads the thermostats. A change made at a thermostat
or in the Nuheat app shows in Control4 at the next read. Default is
`60 seconds`.

### Driver Actions

<!-- #ifndef DRIVERCENTRAL -->

#### Update Drivers

Trigger the driver to update from the latest release on GitHub, regardless of
the current version.

<!-- #endif -->

#### Link Account

Puts a sign-in link in [`Authentication URL`](#authentication-url), valid for
ten minutes. Once someone opens it, signs in and allows access, the driver stays
linked until you unlink it or Nuheat ends the sign-in.

#### Unlink Account

Signs out of Nuheat and stops any sign-in reminders. The thermostats show
offline, and their connections and programming stay, so linking the same account
again brings them back.

#### Add Thermostats

Adds and connects a **Nuheat Thermostat** driver for every thermostat that
doesn't have one. It uses any unconnected Nuheat Thermostat driver in the
project first, and renames it for the thermostat.

Use it to bring back a driver you deleted. A new thermostat on the account gets
its driver without it.

It also adds ` - REMOVED FROM NUHEAT` to the name of a driver whose thermostat
is no longer on the account. Copy any programming you need from it, then delete
it. If the thermostat comes back, running this again restores the name.

#### Refresh Thermostats

Reads the account now, and adds a driver for any new thermostat on it.

#### Reset Driver

> ⚠️ This will reset all connection bindings and delete any programming
> associated with them.

Disconnects every thermostat and signs out of Nuheat. Run
[Link Account](#link-account) afterward to set them up from the start. The
Nuheat Thermostat drivers in the project are reused, but one can end up on a
different thermostat and take its name. Check each one's room and programming
afterward.

<!-- #ifdef DRIVERCENTRAL -->

It also turns Cloud Monitoring back on, as a fresh install has it.

<!-- #endif -->

**Parameters:**

- **Are You Sure?** \[ **_No_** | Yes \] - Confirmation to reset the driver.

<!-- #ifdef DRIVERCENTRAL -->

#### Diagnostics Snapshot

Prints a report in the Lua output, and sends it to Finite Labs only while Cloud
Monitoring is Enabled.

<!-- #endif -->

## Connections

### `{Thermostat Name}` (provider, dynamic)

One for each thermostat on the account. The driver connects each to its **Nuheat
Thermostat** driver for you.

> **Note:** `{Thermostat Name}` is the thermostat's name in the Nuheat app.

## Programming Reference

Program each thermostat from its **Nuheat Thermostat** driver, as you would any
Control4 thermostat. The events, conditional and command below are for the
account.

### Events

| Event              | Description                                                                                                                        |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------- |
| Account Linked     | Fires when the driver is linked to a Nuheat account, or links again after losing its sign-in. A reboot doesn't fire it.            |
| Account Not Linked | Fires when Nuheat ends the sign-in, or the account is unlinked. Sign-in Reminders already tells the homeowner when Nuheat ends it. |

### Conditionals

| Conditional                | Description                                                                                   |
| -------------------------- | --------------------------------------------------------------------------------------------- |
| Nuheat account link status | Tests whether the account is `Linked` or `Not Linked`, for example before a scheduled change. |

### Commands

| Command             | Parameters | Description                                |
| ------------------- | ---------- | ------------------------------------------ |
| Refresh Thermostats | None       | Reads every thermostat on the account now. |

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
