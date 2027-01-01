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

<!-- #ifdef OSS -->

- Fixed the Prerelease Update Channel installing an older release when a newer
  beta was out.
- Fixed Update Drivers going back to an older release after Update Channel was
  set to Production.
- Fixed a failed driver update leaving the driver file empty or cut short. The
  old driver file now stays in place.

<!-- #endif -->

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

<!-- #ifdef DRIVERCENTRAL -->

### Added

- Added a Support Code property to the Nuheat and Nuheat Thermostat drivers,
  which lets Finite Labs support open the driver's Lua tab and its Trace and
  Ultra log levels for an hour.
- Added Cloud Monitoring, Enabled by default, which sends Finite Labs each
  driver's memory use every hour and each error it hits, and a Diagnostics
  Snapshot action.

<!-- #endif -->

### Fixed

- Fixed the Nuheat account unlinking, and its thermostats going offline, when
  Nuheat's sign-in service was too busy to renew the sign-in.

<!-- #ifdef DRIVERCENTRAL -->

### Changed

- Changed Automatic Updates to one setting for every Nuheat driver in the
  project, so the drivers update together.

<!-- #endif -->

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
  <!-- #ifndef DRIVERCENTRAL -->
- Added automatic driver updates via GitHub.
  <!-- #endif -->
