# Security and privacy

## Before you grant access

Steam Controller for Mac reads controller reports through **Input Monitoring**. **Accessibility** lets it inspect controls in other windows, move the pointer, click, and send keyboard input. These are broad macOS permissions. Review the source and grant them only to a build you trust.

Local builds use ad hoc code signing. The signature checks the integrity of a particular build but does not identify a verified publisher. A rebuild can require you to renew the permissions in System Settings.

## What runs locally

- Settings and a recent controller status summary are stored in macOS preferences. The summary can include the current mode, permission state, device activity and last action.
- Game detection checks the foreground app, parent processes, cursor visibility, clicks and, for browser or Java games, the focused window title. Window titles stay in memory. The app reads local Steam manifests and compatible controller layouts. It never writes to Steam. Priority mode requests exclusive access to the Steam Controller and Valve virtual desktop mouse and keyboard. No key events are read from the virtual keyboard. Native input and iPad handoff release the reservation. The optional Xbox output requires macOS virtual HID access. When the RAMPAGE integration is enabled for a recognized editor, it checks a local service on loopback ports 30011–30014.
- Auto keyboard checks the click location, the target control’s role and focus, and available field and caret bounds. These checks do not read or save the field’s text. Some Electron apps need their accessibility tree enabled before hit testing.
- Dictation uses the current device’s system dictation feature. The controller app does not record speech. Review the dictation settings on the Mac and iPad before using sensitive text.
- Start + Select can capture the entire Mac or USB iPad display under the pointer, including private notifications. macOS uses Camera permission for the USB video input. The app only accepts one connected, idle iPad display. It does not fall back to a webcam or Mac capture if that input is unavailable. Screenshots and silent recordings are saved in `~/Movies/Steam Controller`. They stay on the Mac. Quit finalizes an active recording.
- Profile archives contain the controller preferences and mappings listed in `Profiles.swift`. They exclude permission grants, diagnostics, feedback, captures and sign-in information. A full backup includes saved profile names too.
- The Cash App and GoFundMe links open only when selected. Feedback drafts are kept in local preferences. **Review on GitHub** can include the draft in the browser URL and history, and submitting the issue makes it public. Avoid private data. No logs are attached.
- Optional Sparkle checks contact the configured GitHub release feed. The app requires a signed feed and update signature. Check the publisher and back up your profiles before installing. New builds require a matching local iPad helper.
- The optional USB preview in `Preview/` is a separate developer tool. It displays the connected iPad screen and can expose whatever is visible there. It is not part of the standard controller build.

## Optional iPad support

The iPad support package installs a system helper that can produce keyboard and pointer input through Karabiner's virtual HID driver. The helper runs with elevated privileges. It checks the connected process against the local build's code hash and verifies the user who built the package is the active console user.

Rebuild the matching helper after changing the app binary. Do not distribute a helper built for your own user account. Review [the helper](Bridge/Home.cpp) and [the package script](Bridge/package.sh) before installing.

Universal Control supplies routing information. The controller app cannot verify the contents of the iPad screen. Confirm the intended device and target before triggering actions that close windows or edit text.

## Disable access

Quit the app and turn off its entries in **System Settings → Privacy & Security → Accessibility** and **Input Monitoring**. If you installed iPad support, review [the removal script](Bridge/remove.sh) before running it with administrator privileges. It removes this project's launch daemons and helper. The separately installed Karabiner driver remains installed.

## Report a vulnerability

Use the repository's **Security → Report a vulnerability** option if available. Otherwise contact the maintainer privately. Include the affected version, macOS version, impact and a minimal reproduction using disposable data. Keep credentials, personal screenshots, private paths, raw input traces and unredacted logs out of public issues.
