<!-- Copyright 2026 Finite Labs, LLC. Licensed under the GNU AGPL-3.0. -->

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

## Driver Installation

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

##### Automatic Updates \[ Off | **_On_** \]

Enables or disables automatic driver updates from GitHub releases.

##### Update Channel \[ **_Production_** | Prerelease \]

Sets the update channel for which releases are considered during automatic
updates from GitHub releases.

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

##### Driver Version (read-only)

Displays the current version of the driver.

##### Log Level \[ 0 - Fatal | 1 - Error | 2 - Warning | **_3 - Info_** | 4 - Debug | 5 - Trace | 6 - Ultra \]

Sets the logging level. Default is `3 - Info`.

##### Log Mode \[ **_Off_** | Print | Log | Print and Log \]

Sets the logging mode. Default is `Off`. It goes back to `Off` after 3 hours.

#### Nuheat Settings

##### Poll Interval \[ 30 seconds | **_60 seconds_** | 120 seconds | 300 seconds \]

Sets how often the driver reads the thermostats. A change made at a thermostat
or in the Nuheat app shows in Control4 at the next read. Default is
`60 seconds`.

### Driver Actions

#### Update Drivers

Trigger the driver to update from the latest release on GitHub, regardless of
the current version.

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

**Parameters:**

- **Are You Sure?** \[ **_No_** | Yes \] - Confirmation to reset the driver.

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

### Fixed

- Fixed Account Status still asking to open a sign-in link after Control4's
  sign-in service refused it. It now says the link was refused.
- Fixed Unlink Account linking the account again when the driver was renewing
  its sign-in at that moment
- Fixed a new sign-in being lost when Nuheat refused the old one just after it

## v20270101 - 2027-01-01

### Added

- Added a Sign-in Reminders setting in Composer and Extras, On by default, which
  sends the homeowner a push notification on how to sign in again when Nuheat
  ends the sign-in, then one a day for up to a week. Turn it Off in a project
  that already sends one from the Account Not Linked event.

### Fixed

- Fixed Account Status showing an error code instead of saying that Nuheat
  refused the sign-in.

## v20261229 - 2026-12-29

### Added

- Added automatic setup of thermostats, so each new one on the account gets its
  Nuheat Thermostat driver, connected and in the room its name names, with no
  action to run. One you delete isn't added back, and updating an existing
  project adds none.
- Added the Show Only in This Room action to the Nuheat Thermostat, which hides
  it in every other room.

### Fixed

- Fixed Add Thermostats doing nothing until the driver was reloaded after
  Control4 never answered adding a driver.
- Fixed a Nuheat thermostat set to Celsius in a Fahrenheit project switching
  back to Fahrenheit after a driver update or a controller restart. The
  thermostat now keeps the scale chosen in Navigator.
- Fixed a Nuheat Thermostat connected to another thermostat showing the last
  one's readings until the new one reported its own.
- Fixed the Nuheat Thermostat's Temperature connection, which was listed under
  Audio/Video in Composer and never sent a reading. The old entry goes away when
  the controller next restarts.
- Fixed the Prerelease Update Channel installing an older release when a newer
  beta was out.
- Fixed Update Drivers going back to an older release after Update Channel was
  set to Production.
- Fixed a failed driver update leaving the driver file empty or cut short. The
  old driver file now stays in place.

### Changed

- Changed a Nuheat Thermostat the account driver adds to show in every room
  until its Show Only in This Room action is run, as one added by hand does, and
  to start with the account driver's Automatic Updates setting.
- Changed a Nuheat Thermostat to go in the room whose name is in the
  thermostat's name as whole words, so "Kitchenette Floor" no longer goes in
  Kitchen.
- Changed the Nuheat driver to include the Nuheat Thermostat driver, so one file
  is installed and updating it updates the thermostats too.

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
