<!-- Copyright 2026 Finite Labs, LLC. Licensed under the GNU AGPL-3.0. -->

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

## Driver Installation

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

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates from GitHub releases.

##### Update Channel \[ **_Production_** | Prerelease \]

Sets the update channel considered during automatic updates from GitHub
releases.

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

##### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug | 5 - Trace | 6 - Ultra \]

Sets the logging level. Default is `3 - Info`.

##### Log Mode \[ **_Off_** | Print | Log | Print and Log \]

Sets the logging mode. Default is `Off`.

#### Nuheat Settings

##### Poll Interval \[ 30 seconds | **_60 seconds_** | 120 seconds | 300 seconds \]

Sets how often the driver reads the account's thermostats. A change made in
Control4 is read back a few seconds after it is sent, whatever this is set to.
Default is `60 seconds`.

### Driver Actions

#### Update Drivers

Trigger the driver to update from the latest release on GitHub, regardless of
the current version.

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

**Parameters:**

- **Are You Sure?** \[ **_No_** | Yes \] - Confirmation to reset the driver.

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

# <span style="color:#FF0547">Support</span>

If you have any questions or issues integrating this driver with Control4, you
can file an issue on GitHub:

https://github.com/finitelabs/control4-nuheat/issues/new

<a href="https://www.buymeacoffee.com/derek.miller" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

# <span style="color:#FF0547">Changelog</span>

<!--
Template for a new release entry (copy below the heading, fill in, uncomment):

## v[Version] - YYYY-MM-DD

### Added
- Added

### Fixed
- Fixed

### Changed
- Changed

### Removed
- Removed
-->

## Unreleased

### Added

- Added setting up thermostats by itself: a thermostat found on the account for
  the first time gets its Nuheat Thermostat driver, bound and in its room, with
  no action to run. A driver you delete isn't added back unless you run Add
  Thermostats, and an existing project gets nothing added by the update.
- Added a Show Only in This Room action to the Nuheat Thermostat, which keeps it
  to the room it is in.

### Changed

- Changed a Nuheat Thermostat the account driver adds to show in every room
  until its Show Only in This Room action is run, as one added by hand does, and
  to start with the account driver's Automatic Updates setting.
- Changed a Nuheat Thermostat to go in the room whose name is in the
  thermostat's name as whole words, so "Kitchenette Floor" no longer goes in
  Kitchen.
- Changed the Nuheat driver to include the Nuheat Thermostat driver, so one file
  is installed and updating it updates the thermostats too.

### Fixed

- Fixed Add Thermostats doing nothing until the driver was reloaded after
  Control4 never answered adding a driver.
- Fixed a Nuheat thermostat set to Celsius in a Fahrenheit project switching
  back to Fahrenheit after a driver update or a controller restart. The
  thermostat now keeps the scale chosen in Navigator.
- Fixed a Nuheat Thermostat connected to another thermostat showing the last
  one's readings until the new one reported its own.
- Fixed the Prerelease Update Channel installing an older release when a newer
  beta was out.
- Fixed Update Drivers going back to an older release after Update Channel was
  set to Production.
- Fixed a failed driver update leaving the driver file empty or cut short. The
  old driver file now stays in place.

## v20261127 - 2026-11-27

### Fixed

- Fixed the Nuheat account unlinking, and its thermostats going offline, when
  Nuheat's sign-in service was too busy to renew the sign-in.

## v20261029 - 2026-10-29

### Added

- Added automatic naming of thermostat drivers after their thermostat in the
  Nuheat app, including one added and bound by hand, and renaming them when the
  thermostat is renamed there. Turn the new Auto Rename Driver property Off to
  keep a name of your own.

### Fixed

- Fixed the Authentication URL so it can be selected and copied in Composer Pro.

## v20261027 - 2026-10-27

### Added

- Added the Nuheat and Nuheat Thermostat drivers.
- Added control for Nuheat Signature and Conductor floor-heating thermostats
  through the official Nuheat OpenAPI. An account driver links to your Nuheat
  account, and its Add Thermostats action adds a thermostat companion driver for
  each thermostat it finds, shown only in that thermostat's room.
- Added sign-in on Nuheat's own page, so no password is entered in Control4.
  Link from Composer or the Control4 app's Extras, or send the homeowner a short
  sign-in link. The link survives reboots and driver updates.
- Added native Control4 thermostat control of floor temperature, heat setpoint
  and Heat or Off mode, in °C or °F.
- Added Until Next and Permanent hold options.
- Added floor temperature as a temperature-value connection for other drivers.
- Added Account Linked and Account Not Linked programming events.
- Added automatic driver updates via GitHub.
