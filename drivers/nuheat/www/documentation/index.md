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

Integrate [Nuheat Signature and Conductor](https://www.nuheat.com) floor-heating
thermostats into Control4. This account driver links to your Nuheat account,
discovers every thermostat on it, and exposes each one as a connection you bind
to a companion **Nuheat Thermostat** driver, which appears in Control4 as a
native thermostat with setpoint, mode, and hold control.

The driver uses the official Nuheat OpenAPI. You sign in on Nuheat's own page,
so your Nuheat password is never entered in Control4.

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

- Control4 OS 3.3.0 or later
- A Nuheat account with at least one Signature or Conductor thermostat set up in
  the Nuheat app
- Internet access from the Control4 controller

# <span style="color:#FF0547">Included Drivers</span>

## Nuheat

The account driver, and the driver to add first. Run its **Link Account**
action, open the link it shows, and sign in to Nuheat; it then discovers every
thermostat on the account and creates a connection for each one. The **Nuheat
Thermostat** drivers bind to those connections, so the account driver is the
only place the account is linked and the only cloud connection that is opened.

**Key features:**

- Sign-in on Nuheat's own page (OAuth), with the link kept short for typing
- Automatic discovery of every thermostat on the account
- One companion thermostat driver per thermostat, added, bound, and placed in
  its room when the thermostat is first found
- Account Linked and Account Not Linked events for programming
- State refreshed on a configurable poll interval, and read back after every
  change

## Nuheat Thermostat

The companion driver. Add one per physical thermostat and bind it to a
thermostat connection on the account driver. Each one appears in Control4 as a
native thermostat with setpoint, mode, and hold control.

**Key features:**

- Setpoint, Heat/Off mode, and hold control (until the next schedule event, or
  permanent)
- Temperature values communicated in Celsius, with the Control4 proxy handling
  display conversion to the project's configured scale

# <span style="color:#FF0547">Compatibility</span>

| Model            | Type                           |
| ---------------- | ------------------------------ |
| Nuheat Signature | Wi-Fi floor-heating thermostat |
| Nuheat Conductor | Wi-Fi floor-heating thermostat |

The thermostat's own schedule keeps running; the Nuheat OpenAPI does not offer
schedule editing, so schedules are managed in the Nuheat app.

If you have a model that works and is not listed, please
[open an issue](https://github.com/finitelabs/control4-nuheat/issues/new) so it
can be added.

# <span style="color:#FF0547">Installer Setup</span>

> ⚠️ Only a **_single_** Nuheat account driver instance is required per Nuheat
> account. Add one **Nuheat Thermostat** driver per physical thermostat.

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
   remaining trial duration. Without an active license or trial the driver stops
   reaching Nuheat five minutes after it loads, its thermostats go offline and
   [`Driver Status`](#driver-status-read-only) shows `No active license`; it
   starts again as soon as a license is active.

1. You can refresh license status by selecting the "DriverCentral Cloud" driver
   in the "System Design" tab and perform the "Check Drivers" action.
   <br><img alt="Check Drivers" src="./images/check-drivers.png" width="300"/>

1. Run the [Link Account](#link-account) action. The
   [`Authentication URL`](#authentication-url) property shows a link: open it in
   a browser within ten minutes, sign in to Nuheat, and allow access.

1. After a few moments the [`Account Status`](#account-status-read-only) shows
   `Linked` and the [`Driver Status`](#driver-status-read-only) shows
   `Connected` with the number of thermostats found. If it does not, set the
   [`Log Mode`](#log-mode--off--print--log--print-and-log-) property to `Print`,
   run Link Account again, and check the Lua output window for details.

1. The driver then adds a "Nuheat Thermostat" driver for each thermostat on the
   account, binds it, names it after the thermostat, and puts it in the room its
   name names. Each one shows in every room's Navigators until you run its
   **Show Only in This Room** action. [Add Thermostats](#add-thermostats) does
   the same on demand.

<!-- #else -->

1. Download the latest `control4-nuheat.zip` from
   [Github](https://github.com/finitelabs/control4-nuheat/releases/latest).

1. Extract and
   [install](https://www.control4.com/help/c4/software/cpro/dealer-composer-help/content/composerpro_userguide/adding_drivers_manually.htm)
   `nuheat.c4z`. The **Nuheat Thermostat** driver comes with it.

1. Use the "Search" tab to find the "Nuheat" driver and add it to your project.

1. Run the [Link Account](#link-account) action. The
   [`Authentication URL`](#authentication-url) property shows a link: open it in
   a browser within ten minutes, sign in to Nuheat, and allow access.

1. After a few moments the [`Account Status`](#account-status-read-only) shows
   `Linked` and the [`Driver Status`](#driver-status-read-only) shows
   `Connected` with the number of thermostats found. If it does not, set the
   [`Log Mode`](#log-mode--off--print--log--print-and-log-) property to `Print`,
   run Link Account again, and check the Lua output window for details.

1. The driver then adds a "Nuheat Thermostat" driver for each thermostat on the
   account, binds it, names it after the thermostat, and puts it in the room its
   name names. Each one shows in every room's Navigators until you run its
   **Show Only in This Room** action. [Add Thermostats](#add-thermostats) does
   the same on demand.

<!-- #endif -->

You can also add the "Nuheat Thermostat" drivers yourself: install
`nuheat_thermostat.c4z` from the same download, then bind each one to a
thermostat connection on the "Nuheat" driver in the "Connections" tab. The
driver connects any unbound ones it finds before adding new drivers.

Each companion driver includes its own documentation accessible from within
Composer Pro. Refer to the **Nuheat Thermostat** driver documentation for its
property, connection, and programming reference.

## Linking the Homeowner's Nuheat Account

The Nuheat account is usually the homeowner's, so you don't need their password.
Run [Link Account](#link-account), copy the
[`Authentication URL`](#authentication-url), and send it to the homeowner. They
open it on any phone or computer within ten minutes, sign in to Nuheat, and
allow access. That is all: the driver stays linked from then on, across reboots
and updates.

If the link expires first, run Link Account again for a new one. Once the
thermostats are added, the homeowner can also link the account themselves from
the Control4 app: open a Nuheat thermostat, go to **Extras**, press **Get
Link**, and open the link shown. Each thermostat shows "Sign in to Nuheat from
Extras" whenever the account is not linked.

## Driver Setup

### Driver Properties

#### Cloud Settings

<!-- #ifdef DRIVERCENTRAL -->

##### Cloud Status (read-only)

Displays the DriverCentral cloud license status.

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates via DriverCentral. Changing it on
the Nuheat driver or any Nuheat Thermostat driver changes it on all of them.

<!-- #else -->

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates from GitHub releases.

##### Update Channel \[ **_Production_** | Prerelease \]

Sets the update channel considered during automatic updates from GitHub
releases.

<!-- #endif -->

#### Account Settings

##### Account Status (read-only)

Displays the link state: `Linked`, a prompt to open the Authentication URL, or
why the last sign-in failed (e.g. `The sign-in link expired`).

##### Authentication URL

Displays the link to open to sign in to Nuheat while Link Account is waiting.
Empty otherwise. Select and copy it to open it in a browser; an edit to it is
undone.

#### Driver Settings

##### Driver Status (read-only)

Displays the current status of the driver (e.g. `Connected (2 thermostats)`).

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

Sets the logging mode. Default is `Off`.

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

Sets how often the driver reads the account's thermostats. A change made in
Control4 is read back a few seconds after it is sent, whatever this is set to.
Default is `60 seconds`.

### Driver Actions

<!-- #ifndef DRIVERCENTRAL -->

#### Update Drivers

Trigger the driver to update from the latest release on GitHub, regardless of
the current version.

<!-- #endif -->

#### Link Account

Starts a sign-in: the [`Authentication URL`](#authentication-url) property shows
a link to open, valid for ten minutes. Once you sign in and allow access, the
driver stays linked, across reboots, until you unlink it. After the first link,
a customer can also link again from the Control4 app, with **Get Link** in any
Nuheat thermostat's extras.

#### Unlink Account

Signs out of Nuheat and forgets the account's tokens. Connection bindings are
kept, so linking the same account again restores control without re-binding.

#### Add Thermostats

Adds a **Nuheat Thermostat** driver for every thermostat on the account that
doesn't have one, and binds it. Any Nuheat Thermostat drivers already in the
project that aren't bound are used first. A new driver goes in the room whose
name matches the thermostat's Nuheat name (e.g. `Master Bathroom` for
`Master Bathroom Floor`), or this driver's room when none matches. It shows in
every room's Navigators until its **Show Only in This Room** action is run. Each
driver is named after its thermostat, and follows it when it is renamed in the
Nuheat app unless that driver's **Auto Rename Driver** property is Off.

The driver does this by itself for a thermostat the first time it finds it on
the account. A driver you delete is not added back unless you run Add
Thermostats. A project set up before this version keeps the drivers it has, and
gets none added by itself for thermostats it already had.

A driver whose thermostat is no longer on the account is renamed with
` - REMOVED FROM NUHEAT`; copy any programming from it and delete it. If the
thermostat comes back to the account, the next Add Thermostats restores the
name.

#### Refresh Thermostats

Re-reads the account and refreshes the discovered thermostats and their
connection bindings.

#### Reset Driver

> ⚠️ This will reset all connection bindings and delete any programming
> associated with them.

Signs out and removes all dynamically created thermostat connections. Run Link
Account afterwards to rediscover from scratch. Useful if thermostats were added,
removed, or renamed on the account.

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

One per thermostat on the account, created once signed in, with binding class
`NUHEAT_THERMOSTAT`. Bind each to a **Nuheat Thermostat** driver; **Add
Thermostats** does this for you.

> **Note:** `{Thermostat Name}` is the thermostat's name in the Nuheat app.

## Programming Reference

All thermostat control and feedback is on the **Nuheat Thermostat** companions,
through the standard Control4 thermostat proxy (setpoint, mode, hold,
temperature). The account driver has no variables of its own.

### Events

| Event              | Description                                                                                                                                                      |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Account Linked     | Fires when the driver is linked to a Nuheat account, or links again after losing its sign-in. Not fired when a reboot restores the sign-in.                      |
| Account Not Linked | Fires when the driver loses its Nuheat sign-in (for example, access was revoked in the Nuheat app) or is unlinked. Use it to send the integrator a notification. |

### Conditionals

| Conditional                | Description                                                                                   |
| -------------------------- | --------------------------------------------------------------------------------------------- |
| Nuheat account link status | Tests whether the account is `Linked` or `Not Linked`, for example before a scheduled change. |

### Commands

| Command             | Parameters | Description                                          |
| ------------------- | ---------- | ---------------------------------------------------- |
| Refresh Thermostats | None       | Re-reads every thermostat on the account right away. |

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
