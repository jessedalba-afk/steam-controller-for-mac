# Steam Controller for Mac

**Switch your Steam Controller between desktop controls and gaming on macOS.** No Big Picture required.

[**Download for Mac · 0.0.2**](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2.zip) · [Illustrated setup guide](docs/Setup.md) · [Source code](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2-source.zip) · [Report a problem](https://github.com/jessedalba-afk/steam-controller-for-mac/issues/new)

## New in 0.0.2

Press **L4 + L5 + R4 + R5 + Start + Select** together to switch to Controller mode. Tap **Steam** to send Escape and return to the desktop.

**Playing Hood Warfare 2 through Obelisk?** Start with only the Steam Controller connected. Another gamepad can take the first player slot even when Obelisk lists Steam first. [See the tested settings and input results](docs/Hood-Warfare-2.md).

![Hood Warfare 2 on Mac, from Quick Play to Downtown](docs/Hood-Warfare-2.png)

## Desktop controls

![White Steam Controller diagram. The D-pad moves focus, the left stick and pad scroll, the right stick and pad point, A selects and B backs out.](docs/art/desktop-map.png)

[**All features and button mappings**](docs/Features.md) · [Compare 12 keyboard themes](docs/art/keyboard-themes.png) · [White controller logo](docs/art/controller.png)

## Get started

You’ll need an **Apple silicon Mac running macOS 14 or later** and the **2026 Steam Controller** with two sticks, two trackpads and four rear grips. Bluetooth was tested on macOS 27.2. The original single-stick controller has a different layout. USB and the wireless puck are unverified.

| Choose one download | How to use it |
| --- | --- |
| [**Mac app ZIP**](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2.zip) | Quit the previous copy, unzip the app and move it to **Applications**. |
| [PKG · current user](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2.pkg) | Run the installer. In Finder press **⌘⇧G**, enter `~/Applications` and open **Steam Controller for Mac**. |
| [Source ZIP](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2-source.zip) | Review the Swift app, tests, build scripts and optional iPad helper. [Build it locally](#build-from-source). |

> [!IMPORTANT]
> This release uses a local ad hoc signature and has no Apple notarization. macOS may block a downloaded copy. Review the [release files and checksums](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/tag/v0.0.2) and [permissions](SECURITY.md) before installing. Both Mac downloads contain the same app. The optional iPad helper requires separate setup.

1. **Pair over Bluetooth.** Quit Steam for the first check. With the controller off, hold **B + RB + Steam** through the second chime. RB is the right shoulder button. Look for two blue pulses, then connect to **Steam Ctrl (BT)** in **System Settings → Bluetooth**.
2. **Allow control.** Open **Permissions** in the app. Enable **Input Monitoring** and **Accessibility** for the installed copy in **System Settings → Privacy & Security**. Choose **Reopen app**. Screen recording permission is only needed for captures.
3. **Try the controls.** Open **Input test → Start test**. Move both sticks, touch both pads and try each button. Desktop actions pause during the test. Press **B** or **R5** to finish.
4. **Open a blank note.** Move with your right thumb and click in the note with **A**. Type a few letters, press **X** to delete one, then press **B** to put the keyboard away.

You can skip the walkthrough and reopen it anytime from the controller icon in the menu bar under **Settings… → Setup guide**. If your pointer won’t move, start with the [troubleshooting table](docs/Setup.md#troubleshooting).

<details>
<summary><strong>See pairing, input test and desktop controls</strong></summary>

![The first of five setup steps shows the pairing buttons, a shortcut to Bluetooth settings and Skip setup.](docs/setup.png)

*Wait for the connection indicator before moving on to Mac permissions.*

![Input test shows trigger travel, twenty button indicators and separate left and right haptic tests.](docs/test.png)

*Check each button here without sending commands to another app.*

![Desktop shows the two trackpads, a guide to the main buttons, Bluetooth status and an Auto keyboard switch.](docs/desktop.png)

*Open Desktop for a quick reminder of your controls. Screenshots throughout this page use a sample controller connection and battery level.*

</details>

## Navigate from the couch

**Start near the pointer.** Tap the D-pad to highlight a nearby control. Follow the white outline, press **A** to choose or **B** to back out. Move the right stick or pad to point freely again. Some apps hide controls from macOS Accessibility. In those areas the D-pad can fall back to arrow keys.

| What you want to do | Default controls |
| --- | --- |
| Point or scroll | Right stick or pad to point. Left stick or pad to scroll. Click either stick for a primary click. |
| Click, drag or right-click | Hold RT or press the right pad to drag. LT or the left pad opens a shortcut menu. |
| Select or go back | A or R4 selects. B or R5 goes back or dismisses. |
| Move through history | L4 goes forward and L5 goes back in Finder or a browser. LB and RB go back and forward in browsers. |
| Control a video | Focus the player. Start plays or pauses. Select toggles video fullscreen in supported players. Hold Select for window fullscreen. |
| Seek or adjust volume | Hold Steam and immediately slide **left or right on the left pad** to rewind or skip ahead. Slide **up or down on the right pad** for Mac volume. |
| Switch windows or launch tools | Steam opens Mission Control. Hold the **•••** button between the pads for Quick Launch. |
| Check your mappings | Hold all four rear grips together to see the current button guide. Release to hide it. |
| Switch between Desktop and Controller | Press L4 + L5 + R4 + R5 + Start + Select together once. Release all six and repeat to switch back. |

**Try a trip through Finder.** At the bottom of a window, press Down again to reach the bottom Dock. Choose Documents with **A**. Press Up for the first item in a fan or Down for the first item in a grid. Open a folder, then use Left and Right to move between files and the sidebar. Move Up to reach the toolbar, window buttons and menu bar. [More about the Dock and shortcut menus](docs/Setup.md#desktop-controls)

### Open a tool without leaving the couch

![Quick Launch has 20 actions in five rows. Terminal is highlighted between OpenCode and Finder.](docs/art/quick-launch.png)

*Hold **•••** between the trackpads. Move with either stick and press A to open the highlighted tool or B to cancel.* Try **Search** to bring up Spotlight and the controller keyboard together. **Game** hands the controller to a game. **WASD** maps the sticks to keyboard movement and mouse aim.

## Type, dictate and browse

![The address keyboard has four site shortcuts and two thumb cursors. Blue marks the left thumb and amber marks the right.](docs/browser.png)

*In a supported Mac browser, hold Select and tap Y to start a search. Use the D-pad to navigate the keyboard and press Start to go.*

With **Auto keyboard** on, use the controller to click the browser’s address bar or highlight it and press **A**. The address clears immediately and the keyboard opens. **Only the browser address bar clears.** Your chat drafts, web forms and documents keep their text. Changing windows or clicking with your regular mouse leaves the controller keyboard closed.

- **Jump to a site.** Press Up from the number row, then Left or Right and A for YouTube, Facebook, Instagram or GitHub. Dismiss the keyboard with B to navigate tabs and toolbar buttons.
- **Type with both thumbs.** Aim with each pad and press it to type. Prefer a single highlight? Use the D-pad and press A. The left stick scrolls. Lift your thumbs, then rest one on a pad for 0.4 seconds to bring both cursors back.
- **Edit a prompt.** Y opens the keyboard. While it’s up, Y inserts a space, X deletes, Start sends Return and Select sends Tab. Click either stick for Caps Lock. L4 copies and L5 pastes. After typing and dismissing with B, Start still sends Return once in the same field.
- **Speak a longer message.** Enable Mac Dictation, choose a microphone and tap **•••** in an editable field. Tap again to finish.
- **Clear a draft deliberately.** Shake the controller firmly for two seconds in a supported Mac text field. Review the prompt and press A to clear or B to cancel.

<details>
<summary><strong>Explore the 12 keyboard themes, three layouts and accessibility options</strong></summary>

![Keyboard settings preview the Standard, Split and Code layouts, with twelve themes including Transparent and OLED Glass.](docs/keyboard.png)

*Try Code for punctuation or OLED Glass to see more of the app underneath. The keyboard uses the caret, field or last click to choose its position.*

![All 12 keyboards in the same layout, from light Frost and Paper through high-contrast and glass styles.](docs/art/keyboard-themes.png)

[Compare the keyboards at full size](docs/art/keyboard-themes.png) · [Typing and editing shortcuts](docs/Features.md#typing)

![Accessibility includes D-pad typing, dwell selection, full reach on either pad, stick dead zone and key repeat.](docs/access.png)

*Turn on dwell typing to rest a thumb over a key. Adjust the dead zone if the pointer drifts when you let go of a stick.* [Full typing guide](docs/Setup.md#typing)

</details>

## Switch to a game

In **0.0.2**, you can switch manually at any time. Press **L4 + L5 + R4 + R5 + Start + Select** together once for **Controller** mode. That’s all four rear grips and both menu buttons. No hold is needed. By default, Obelisk games start in Controller mode with native gamepad input, including menus. Tap Steam to release the cursor and return to Desktop. In Gaming, turn off **Start Obelisk games in Controller mode** to use the six-button switch exclusively. Turn off **Use Obelisk’s gamepad support** for keyboard and mouse controls in Obelisk.

With **Gaming → Map all controls in games** on, the switch routes the entire controller through the app in CrossOver, Minecraft and other recognized Mac games. This also works during pointer capture in browser games and Unreal. Steam games use native Steam Input when enabled. Turn this setting off for a native handoff in every game.

In mapped Obelisk, CrossOver and Minecraft menus, **A** confirms, **B** goes back, and the D-pad or left stick moves between items. Aim the cursor with the right stick or pad and click with RT. When the game captures the cursor, the app switches to gameplay bindings. Mapped movement uses keys, triggers act as mouse buttons and aim speed varies with stick or pad position. Games can use different key bindings.

Release all six buttons and press them together again to return to **Desktop**. You can also tap **Steam** in a game to send Escape and return to Desktop.

Under **Gaming**, choose **Native** for direct gamepad input or **Mapped** for games that use a keyboard and mouse. In Native mode, the game or Steam Input normally decides how the pads work. During captured gameplay in Obelisk, the app can supplement native controls with left-pad movement and right-pad aiming. In Mapped mode, the left stick or pad sends WASD and the right stick or pad aims with the mouse.

In **Gaming → Game trackpads**, the default **Left + right sticks** layout holds a direction as long as your thumb stays off center. Choose **Both → right stick** to aim with either pad and move with the left stick. These settings apply to the app’s mappings. Obelisk’s pad assist uses movement keys and mouse aim, so movement speed is digital. Both pads support slide ticks and clicks in Controller and Mapped modes.

For **automatic switching**, opt in under **Settings → Games**. Supported games switch when they capture the cursor. After pressing Steam, click back into the game to resume. Rampage/Unreal can follow Play and Stop with KWLive.

For a side-by-side gamepad check, choose **Input test → Compare controllers**. The optional test client uses SDL 3.4 and targets the Steam Controller and Xbox Elite Series 2. To include it when building, install SDL3 at the default Apple silicon Homebrew location or set `ORBIT_SDL_PREFIX` to an SDL3 prefix containing `lib/libSDL3.0.dylib` and `LICENSE.txt`. The app bundles the library and its license. Without that library the existing hardware preview remains available.

The [gaming guide](docs/Setup.md#steam-and-games) covers Steam Input layouts, WASD bindings and the optional RAMPAGE integration for KeysGame developers. You can also explore [Bluetooth slots, travel lock and controller tricks](docs/Setup.md#controller-secrets).

## Bring an iPad along

The controller stays paired to the Mac. First make sure your regular Mac trackpad can cross onto your iPad using Universal Control. Then follow the [iPad setup guide](docs/Setup.md#ipad-with-universal-control). It covers building the helper for your Mac account, installing Karabiner VirtualHIDDevice and approving the driver. Read the [helper permissions](SECURITY.md#optional-ipad-support) before starting. Everyday use is wireless.

- **Navigate.** Point with the right stick or pad and swipe with the left. Adjust iPad speed with Select + Up or Down. Tap the D-pad to move focus. Y moves to the next section. Some YouTube feeds expose a whole group instead of single videos.
- **Open folders in Files.** Enable Full Keyboard Access. Choose **iPad → A / R4 selects with → Files (⌘O)**. Use LB and RB to switch sections, the D-pad to highlight and A to open. Switch back to Space for general navigation.
- **Seek in a video.** Focus the player, hold Steam and immediately swipe horizontally on the left pad. On iPad this requires a player that accepts arrow keys.
- **Change iPad volume.** Hold Steam and slide vertically on the right pad to open Control Center. Release Steam, point at the speaker slider with the right stick and hold RT while moving it up or down.
- **Watch or dictate.** Aim at a video and tap Select for a fullscreen gesture. With **Video with Dock**, **Space** and **B lowers the YouTube player** enabled, move the right stick or pad inside the video after crossing screens or selecting with A. Tap B or flick down from the top of the left pad to lower the video. On a channel, hold B until YouTube’s Home icon is highlighted and press A. In a text field, tap **•••** to dictate using the iPad microphone.
- **Manage windows.** In the docked video setup, tap Steam for iPad Home. Hold Steam to show open apps. Aim at a card and flick up on the left pad. To dismiss several, hold Start and pause over each card.

The Mac can’t identify the active iPad app or confirm what happened on screen. Focus order, cursor acceleration, video controls and gestures vary by app. [See alternate controls for Files, video and the App Switcher](docs/Setup.md#practice-on-the-dock-and-in-files).

<details>
<summary><strong>See iPad settings</strong></summary>

![iPad settings show Full Keyboard Access, video controls, swipe filtering and pointer speed.](docs/ipad.png)

*Choose the edge nearest your iPad and check for “iPad helper ready” before crossing.*

</details>

## Make it yours

![Controls shows searchable assignments for Mac, iPad, Keyboard and WASD, including A for confirm and B for back.](docs/controls.png)

*Choose a mode, search for a button and change its action. Use Undo to reverse an edit. Save a profile before trying a different layout.*

| Feature | Where to find it |
| --- | --- |
| Button layouts and backups | **Settings → Profiles** saves and shares individual profiles or backs up the entire library. [Import and restore](docs/Setup.md#profiles-and-backups) |
| Pointer and haptics | Tune speed, scrolling, slide feedback and highlight color. Enable two-pad pinch and spread for zoom or swipe both thumbs up for Mission Control. |
| Sound | Hold Steam and slide vertically on the right pad for Mac volume. Steam + ••• toggles mute. |
| Screen capture | Tap Start + Select for a screenshot. Hold for 0.8 seconds to record a silent movie. Press both again to stop. For iPad, connect by USB and allow Camera for the tethered display. Find captures in `~/Movies/Steam Controller` on your Mac. |
| Battery and Find controller | Click the controller in the menu bar for connection, charge and recording status. Warnings appear at 15% and 5% when charge is available. **Find controller** in the controller menu plays a short haptic tune on a connected, awake controller. |
| Updates | **Settings → General → Updates** lets you check now or enable automatic checks. You decide when to install. Recheck permissions and the iPad helper after updating. |

## Build from source

Install Xcode or its Command Line Tools. Quit any running copy, open Terminal in the extracted project folder and run the following commands.

```sh
./build.sh
open "$HOME/Applications/Steam Controller for Mac.app"
```

The build downloads Sparkle 2.11.0 and checks its SHA-256 digest. See the [offline build instructions](docs/Setup.md#2-install-one-copy) or [contributor guide](CONTRIBUTING.md) for isolated builds, tests and release checks. After rebuilding, macOS permissions and the optional iPad helper may need to be refreshed for the new signature.

<details>
<summary><strong>Remove the app</strong></summary>

Turn off **Start at login**, quit the app, remove its two input permission entries and move the installed copy to Trash. If you installed iPad support, review [the removal script](Bridge/remove.sh) and run `sudo ./Bridge/remove.sh` from the repository root. Follow [Karabiner’s removal instructions](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/tree/v9.0.0#uninstallation) only if no other app needs the driver.

</details>

## Feedback and support

Found a control that’s hard to reach? Tell me which app you were using, what you pressed and what happened. Open **Settings → Feedback** to draft a report, then review and submit it [on GitHub](https://github.com/jessedalba-afk/steam-controller-for-mac/issues/new). Drafts stay on your Mac. GitHub issues are public, so remove private details before posting.

**Made by Jesse Dalba.** If this made your couch setup a little better, you can [support the programmer on Cash App ($JesseDalba)](https://cash.app/$JesseDalba) or [support Florida Man on GoFundMe](https://www.gofundme.com/f/help-me-build-the-keys-bringing-back-the-grand-theft-auto). Donations are optional.

### Credits

The controller implementation draws on the [SDL Triton driver](https://github.com/libsdl-org/SDL/blob/main/src/joystick/hidapi/SDL_hidapi_steam_triton.c) and [Valve report structures](https://github.com/libsdl-org/SDL/blob/main/src/joystick/hidapi/steam/controller_structs.h). Universal Control routing and focus handling draw on [MagicSwipe](https://github.com/sai2729/MagicSwipe). The routing signal is undocumented and may change between macOS releases. [Sparkle](https://sparkle-project.org/) handles updates. [Karabiner VirtualHIDDevice](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice) powers optional iPad input.
