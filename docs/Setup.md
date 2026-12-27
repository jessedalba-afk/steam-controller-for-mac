# Steam Controller for Mac

**Setup & controls · 0.0.2 · Made by Jesse Dalba**

Start with [pairing](#1-pair-the-controller), [installation](#2-install-one-copy) and a [one-minute input check](#3-check-your-inputs). Once the pointer moves, try [desktop controls](#desktop-controls), [typing](#typing), [iPad](#ipad-with-universal-control) or [Steam games](#steam-and-games).

Already set up? Jump to [sound and capture](#sound-and-capture), [profiles](#profiles-and-backups), [controller secrets](#controller-secrets) or [troubleshooting](#troubleshooting).

> **Lost a shortcut?** In Desktop mode, hold all four rear buttons together. Leave Steam untouched. Adding Steam activates Valve’s travel lock.

![The first setup screen shows the buttons to hold, the Bluetooth shortcut and the option to skip setup.](setup.png)

## 1. Pair the controller

You’ll need an Apple silicon Mac running macOS 14 or later and the **2026 Steam Controller** with two sticks, two trackpads, four rear buttons and a rechargeable battery. The original 2015 model has one stick and a different layout. This guide covers Bluetooth. USB and the wireless puck haven’t been verified with this app.

1. If the light is on, hold **Steam** for about five seconds until the controller chimes and powers off.
2. Open **System Settings → Bluetooth** on your Mac. Turn Bluetooth on.
3. With the controller off, hold **B + R1 + Steam** together. R1 is the right shoulder button above the trigger. Keep holding past the first chime. Release at the second chime when the light starts pulsing blue in pairs.
4. Look for **Steam Ctrl (BT) FXA…** under Nearby Devices and click **Connect**. Solid blue means you’re connected.
5. Next time, press **Steam** to reconnect to your last device.

**Already use Bluetooth with another device?** Keep its pairing. Substitute **L1** for **R1** to pair the other slot. To reconnect to a saved slot, start from off, hold **B + the chosen shoulder + Steam** and release at the **first** chime. Holding to the second chime starts pairing again. See [Valve’s connection guide](https://help.steampowered.com/en/faqs/view/33E8-5EDF-24E6-4CFB).

## 2. Install one copy

[Get the Mac app](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/v0.0.2/Steam-Controller-for-Mac-0.0.2.zip) or [see all downloads for 0.0.2](https://github.com/jessedalba-afk/steam-controller-for-mac/releases/tag/v0.0.2). Choose the app ZIP for a manual upgrade.

Quit any earlier build from the controller icon in the Mac menu bar. Pick one installation method. The app is signed locally and hasn’t been notarized by Apple. macOS may block a downloaded copy. If you’re unsure about the download, review the source and build locally.

| What you have | What to do |
| --- | --- |
| Installer package | Open the PKG and finish the installer. In Finder press **⌘⇧G**, enter `~/Applications` and open **Steam Controller for Mac**. |
| App ZIP | Unzip the app and move it to **Applications**, replacing the previous copy. |
| Source code | Install Xcode or the Command Line Tools. Open the extracted project folder in Terminal and run the commands below. The build downloads Sparkle 2.11.0 and verifies its SHA-256 checksum. |

```sh
./build.sh
open "$HOME/Applications/Steam Controller for Mac.app"
```

Follow the first-run guide or skip it and open **Permissions**. The menu bar controller shows connection and battery status. Choose **Settings…** to return to the app.

For an offline build, save the [Sparkle 2.11.0 release archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) as `Sparkle-2.11.0.tar.xz`. Set `SPARKLE_DIR` to its folder before building, for example `SPARKLE_DIR="$HOME/Downloads" ./build.sh`.

### Allow input and control

Keep your Mac mouse or trackpad nearby during setup. In **System Settings → Privacy & Security**, enable these permissions for the installed copy of **Steam Controller for Mac**.

| Permission | When you need it |
| --- | --- |
| [Input Monitoring](https://support.apple.com/en-asia/guide/mac-help/mchl4cedafb6/27/mac/27) | To receive the controller’s inputs |
| [Accessibility](https://support.apple.com/en-ie/guide/mac-help/mh43185/27/mac/27) | To move, click, type and navigate Mac controls |
| [Screen & System Audio Recording](https://support.apple.com/en-euro/guide/mac-help/mchld6aa7d23/27/mac/27) | For Mac capture only. Earlier macOS versions may label it Screen Recording. |

Choose **Reopen app** after changing permissions. If a switch is missing, use **+** in that permission list to add the installed app. Keep the app in the same location. See [Security and privacy](../SECURITY.md) for details.

## 3. Check your inputs

1. Quit Steam for this first check so a second desktop layout can’t send duplicate clicks. Big Picture is optional.
2. Open **Input test → Start test**. Desktop commands pause. Move both sticks in circles, click each stick, touch and press each pad and pull each trigger. Try all four D-pad directions, the face buttons, both shoulder buttons, the three small menu buttons, Steam and the rear grips. Leave **B** and **R5** until last. Either ends the test.
3. In **Desktop**, move the right pad, lift your thumb and check that the pointer stops. Roll the right stick gently, then release it. Scroll a long page with the left pad and stick.
4. Open a blank note. Click in the note with the controller, type two letters and press **X** once. Press **Start** for a new line and **B** to dismiss. A click with your regular mouse should leave the keyboard closed.
5. Open Finder. Put the pointer near a file, then tap the D-pad. Look for the white outline. Try **Left** to reach the sidebar and **Right** to return. Tap **Steam** to show Mission Control.

![Input test shows each button, both trigger levels and the left and right haptic tests.](test.png)

## Desktop controls

**Select** is the small upper-left menu button. **Start** is the upper-right one. **•••** sits between the pads. LB/RB are the shoulder buttons, LT/RT the triggers, L3/R3 the stick clicks and L4/L5/R4/R5 the rear grips.

| Input | Default action |
| --- | --- |
| Right pad / right stick | Move the pointer. Hold the right stick down for precision. |
| Left pad / left stick | Scroll horizontally or vertically. Lift or recenter before changing direction. |
| RT / right pad press | Click. Keep pressed while moving to drag. |
| LT / left pad press | Right-click |
| L3 / R3 | Primary click |
| D-pad | Start near the pointer and move one item at a time. Hold Left to cross a Finder icon grid to its sidebar. |
| A / R4 | Activate the highlighted item. After moving the pointer, click at the pointer. |
| B / R5 | Back or Escape |
| X / Y | Backspace / show the keyboard |
| LB / RB | Browser back / forward. In the app’s settings, previous / next page. |
| L4 / L5 | Forward / back in a browser or Finder |
| Start | Play or pause in the focused player. While typing, send Return. |
| Select | Toggle video fullscreen in supported browsers. Hold for window fullscreen. |
| Steam | Mission Control |
| ••• | Toggle dictation. Hold to open Quick Launch. |
| L4 + L5 + R4 + R5 | Hold together on the desktop to show the cheat sheet. |

**Move from a folder to Close.** Press Up through the file rows to the toolbar. Move Left through the window buttons to Close. From the top of the Codex sidebar, Up reaches the window controls. Press Up again for the menu bar, then Left or Right to choose a menu. Down takes you back into the window when the menu is closed. A activates the highlighted control.

**Dock and app menus.** Move across the Dock with the D-pad. Press A to open an app and follow the highlight into its window. If you clicked a Dock icon with a stick or trackpad, tap the D-pad to move into the window. At the last row, press Down again to reach the bottom Dock. Up returns to the window.

**Dock folders.** Open Documents or Applications with A. Press Up for the first item in a fan or Down for the first item in a grid. Use the D-pad to move, A to open and B to dismiss. Look for the outlined icon. In a fan a small arrow also points to it when there is room. Once the new window appears, use the D-pad to move inside it.

**Shortcut menus.** Press LT over a Dock icon for its shortcut menu. Use Up and Down for menu items, Right to open a submenu and Left to return. Choose with A or dismiss with B.

**Navigate by sight.** Tap the D-pad once and let the highlight settle. Use **Settings → Highlight color** to change its outline. Apps that hide their accessible controls may receive arrow keys instead. If a custom sidebar or canvas has no highlight, move the right stick onto the item and click **A**.

**Watch a video.** Click the player first. Start targets the active window, so a video playing behind your chat won’t receive a global pause command. If the page scrolls, focus the player again. Select can only change the video itself when the player understands the shortcut.

**Launch a tool.** Hold **•••**, move the selection, then press **A** to run it or **B** to cancel. Try Finder, Terminal, Copy, Paste or Search. You can also return to Desktop or choose a game mode here.

**Try two-pad gestures.** Enable them under **Settings → Pointer & haptics**. Touch both pads together and spread or pinch to send zoom shortcuts. Swipe both thumbs up for Mission Control. Lift both thumbs before the next gesture.

## Sound and capture

| Goal | Shortcut |
| --- | --- |
| Mute or unmute the Mac | Hold Steam and tap ••• |
| Seek in a video | Focus the player. Hold Steam and immediately slide left or right on the left pad. YouTube in a Mac browser uses J and L. Other players and iPad use the arrow keys. If the outline moves instead, the app is using arrows for navigation. |
| Adjust Mac volume | With the pointer on Mac, hold Steam and slide up or down on the right pad. |
| Adjust iPad volume | With the pointer on iPad, hold Steam and slide up or down on the right pad to toggle Control Center. Release Steam, aim at the speaker slider with the right stick, then hold RT and move the stick up or down. |
| Take a screenshot | Press Start and Select together, then release promptly. |
| Record the screen | Hold Start + Select together for 0.8 seconds, then release. Press the pair again to stop. Recordings are silent. |
| Switch between Desktop and Controller | Press L4 + L5 + R4 + R5 + Start + Select together once. Release all six and repeat to switch back. No hold is needed. |

Move the pointer to the screen you want before pressing the buttons. Keep it there until the capture starts. The entire display is included, even notifications. Find PNG screenshots and silent MOV files in **Settings → Capture → Open folder** or `~/Movies/Steam Controller` on your Mac. Press the pair again to stop recording even after moving back to the other device.

- **Mac.** Allow Screen Recording if prompted, reopen the app and retry.
- **iPad.** Connect one unlocked iPad by USB, tap **Trust** and close any QuickTime or iPad preview using it. Move the pointer onto iPad. The first time, macOS asks for **Camera** because it treats a tethered screen as a video input. Allow it and press the buttons again. The app only accepts an iPad display and uses no microphone. If it cannot reach the iPad, it cancels. The controller can stay on Bluetooth. Protected video may appear blank.

**Battery and feedback.** Look for battery warnings at 15% and 5% when the controller reports its charge. In **Settings → Pointer & haptics**, try the left, right and paired feedback tests, then adjust slide feedback while moving a thumb slowly. Click the menu bar controller and choose **Find controller** for a short haptic Rickroll. Reopen the menu and choose **Stop tune** to end it. It needs a connected, awake controller. Listen near the couch.

## Typing

**Go to a website.** With Auto keyboard on, click the browser address bar using A, the right pad or RT. You can also highlight it with the D-pad and press A. In supported browsers the address bar clears and the keyboard opens. The current page stays open until you submit a new address. Type a search or address and press Start. Click a form on the page to edit it normally.

- **Select + Y** jumps straight to the address bar in a supported Mac browser. Hold Select first, then tap Y.
- Use the D-pad to navigate the keyboard. Press **Start** to go and dismiss the address keyboard.
- **D-pad Up from the number row** reaches YouTube, Facebook, Instagram and GitHub. Use **Left / Right** and **A** to open a site in the same browser. Down returns to the keys.
- **Tabs** are available in desktop mode. Dismiss the keyboard with **B**, highlight the tab strip, move Left or Right and press A. In Chrome, Down from a tab reaches the address and Up returns to the tabs.

![Address keyboard with quick links, number keys, two independent thumb selections and a reminder about suggestions.](browser.png)

Automatic typing starts when the controller clicks or selects an editable Mac field. Changing windows, switching chats and using your regular mouse leave the keyboard closed. If an app hides its editor, press **Y**. The keyboard uses the insertion point, field bounds or last click to stay out of the way.

| While the keyboard is open | Action |
| --- | --- |
| Two trackpads | Aim independently. Press the pad over the key you want. |
| D-pad | Switch to one highlight. Press A to type. |
| Return to both pointers | Lift your thumbs and touch a pad again for 0.4 seconds. |
| X / Y | Delete / space. Hold X to repeat. |
| Start / Select | Return / Tab |
| LB / RB | Shift the next letter / toggle symbols |
| L3 or R3 | Toggle Caps Lock |
| LT / RT | Move the caret left / right |
| Left stick | Scroll the page without sending arrow keys |
| L4 / L5 | Copy / paste |
| B | Dismiss. If you typed and the same field stays focused, Start still sends Return once. |

Choose **Keyboard** for Standard, Split or Code layouts and twelve looks including Transparent and OLED Glass. In **Accessibility**, try full reach on each pad, D-pad-only selection, dwell typing and key repeat. With dwell enabled, move off a key or lift after it fires. Confirm Return and Done manually.

**Speak instead.** Turn on [Mac Dictation](https://support.apple.com/guide/mac-help/use-dictation-mh40584/mac) in **System Settings → Keyboard** and choose a microphone. Click a text field, tap **•••**, speak into your Mac’s selected microphone and tap again to finish.

**Clear a draft.** Turn on Motion gestures in General to use this option. In a supported Mac text field, a vigorous two-second shake asks whether to select and delete the text. Check the field before confirming with **A**. Cancel with **B** or wait six seconds.

## iPad with Universal Control

The controller stays paired to your Mac. The iPad can work wirelessly. A USB cable or QuickTime preview is unnecessary for everyday use.

![iPad settings show the screen edge, button actions, movement speed and swipe controls.](ipad.png)

### Connect the screens first

1. Follow [Apple’s Universal Control setup](https://support.apple.com/en-us/102459). Use the same Apple Account with two-factor authentication on both devices. Keep them nearby, awake and unlocked with Wi-Fi, Bluetooth and Handoff enabled.
2. On Mac, open **System Settings → Displays → Advanced** and allow your pointer and keyboard to move between devices. On iPad, open **Settings → General → AirPlay & Continuity** (or **AirPlay & Handoff**) and enable **Cursor and Keyboard**.
3. Push your regular Mac pointer through the edge facing the iPad. Arrange the displays in Mac **Displays** settings if necessary. Confirm you can click a field on the iPad and type with your Mac keyboard before proceeding.
4. Follow [the helper installation steps](#install-the-optional-ipad-helper) if **iPad helper ready** is missing. Select the corresponding edge in **iPad** and leave **Match Mac movement and filter diagonal swipes** enabled.
5. Cross with the right pad and then with the right stick. For a right-side iPad, **Test crossing** moves across and back without clicking.

### Install the optional iPad helper

The helper uses [Karabiner VirtualHIDDevice 9.0.0](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/tree/v9.0.0) to send keyboard and pointer input. Review [helper permissions](../SECURITY.md#optional-ipad-support) before installing. If you already have the matching iPad support installer, open it and skip the build commands.

To build it, install Xcode or its Command Line Tools, open Terminal in the source folder and set `app` to the exact copy you launch. For a DMG installation use `app="/Applications/Steam Controller for Mac.app"` in the first line.

```sh
app="$HOME/Applications/Steam Controller for Mac.app"
sdk="$PWD/Builds/Karabiner-DriverKit-VirtualHIDDevice"
out="$PWD/Builds"
git clone --depth 1 --recurse-submodules --branch v9.0.0 https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice.git "$sdk"
./Bridge/package.sh "$app" "$sdk" "$out"
open "$out/Steam Controller iPad Support.pkg"
```

Authenticate with an administrator account. Activate the driver with the following command, approve the extension in System Settings and restart if prompted.

```sh
/Applications/.Karabiner-VirtualHIDDevice-Manager.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager activate
```

The helper checks the app’s signature. After a rebuild, with the same paths set and driver 9.0.0 already installed, run `./Bridge/package.sh "$app" "$sdk" "$out" helper-only` and install the resulting helper package in Builds.

### Practice on the Dock and in Files

On iPad, turn on **Settings → Accessibility → Keyboards & Typing → Full Keyboard Access**. Look for the focus outline when you press a direction. With the pointer on iPad, hold **Select** and tap **Y** to switch A between **Space** for ordinary controls and **Files (⌘O)** for folders.

- **Select an app.** Hold **Right** to focus a section. Tap the D-pad one step at a time. **A / R4** sends Space by default. Inside a folder, look for the first highlighted app and press A again. **B / R5** goes back one step where the app supports history. After you move the pointer, A clicks at the pointer.
- **Open a folder.** In the Mac app, choose **iPad → A / R4 selects with → Files (⌘O)**. In Files, highlight a folder with the D-pad and press A. Check the location at the top of the window. If it stays put, try **Files (⌘↓)**. Return can rename the folder. Universal Control does not identify the active iPad app, so switch back to Space for general navigation.
- **Switch panes.** Open Files. From the file grid, press **LB** for the previous section, usually the sidebar. Use Up or Down, then A to select a location. Press **RB** to return to the grid. Holding Left or Right also moves between sections. iPadOS determines focus order.
- **Highlight moves but A fails.** Check [Full Keyboard Access](https://support.apple.com/guide/ipad/control-ipad-with-an-external-keyboard-ipad5f765d6f/ipados) and try **iPad → A / R4 selects with → Return** if your app ignores Space. The choices ending in Tab advance focus after every selection, including inside apps.
- **No target appears.** Press **Y** or **RB** for the next section. Some YouTube layouts highlight an entire feed. In that case, use the right stick or right pad for a particular thumbnail. The D-pad always moves keyboard focus. With **Video with Dock** and **Space**, hold Up or Down to scroll.
- **Adjust speed.** Use **Select + Up / Down**. At 1× the app uses the Mac movement calculations, though iPadOS acceleration can still feel different.
- **Swipe between pages.** Use the left stick or left pad. Lift or recenter before changing direction. On the first Home page, press **Select + Left** to help keep Widgets closed. Press **Select + Right** to restore unrestricted scrolling inside an app.

### Dictate, watch and close

**Choose a YouTube video.** Set **A / R4 selects with** to **Space**. Press **RB** until the recommendations have the focus outline. Use the D-pad to highlight a video and press **A** to open it. Only press A when the individual video has the outline. Use **LB** to return to the previous section.

Enable [iPad Dictation](https://support.apple.com/guide/ipad/ipad55d35a41/ipados) in **Settings → General → Keyboard**. Click the iPad text field, leave the pointer there and tap **•••** for Globe-D. Speak toward the iPad. Use its keyboard button to end dictation if needed.

**Keep the Dock visible while watching YouTube.** In the Mac app’s iPad settings choose **Video with Dock**, **Space**, and **B lowers the YouTube player**. These settings apply across iPad apps. Universal Control does not identify the current app.

1. **Lower a video.** After crossing from Mac or using A on a D-pad selection, move the right stick or pad into the upper half of the video, clear of edges and the title bar. A small tremor will not enable the drag. Tap **B**, even after selecting a recommendation with the D-pad. Or flick straight down from the top edge of the left pad past its midpoint. Start nearer the middle for ordinary scrolling. In fullscreen the first gesture may return to the regular player. Lower it again for the mini-player.
2. **Leave a channel.** Hold **B** to move the Full Keyboard Access outline through sections. Release when YouTube’s house icon is highlighted and press **A**. Use **LB / RB** for single steps. If needed, point at the house icon with the right stick and click the stick. Confirm the house icon before pressing A because the mini-player’s close button can also get focus.
3. **Go back in other apps.** **R5** sends Back. For folders use **Select + Y** to switch to Files. Switch off **B lowers the YouTube player** to keep B as Back in all apps.

For video, click the player and tap **Start** to send Space. Some players ignore Space, and Full Keyboard Access can activate the highlighted control. Keep the pointer over the video. Under **iPad → Select**, choose the action your player understands.

| Action | Best use |
| --- | --- |
| Video swipe | Default. Alternate up and down over the player. If you used touch to enter fullscreen, aim again and tap once more to reverse the gesture. |
| Video with Dock | Aim inside the video, away from the window title bar. Tap Select to expand or collapse the player while keeping the Dock setting unchanged. Hold Select to swipe down. |
| Player key | Send F to a compatible player such as [YouTube in a desktop browser](https://support.google.com/youtube/answer/7631406). Leave text fields first. |
| Double-click | Players that toggle fullscreen on a double-click |
| App window | Toggle the entire window with Globe-F. In Video swipe, Player key or Double-click mode, hold Select for 0.6 seconds for this action. |

**Tap Steam** in the YouTube setup above to go to the iPad Home Screen. In other configurations check **Tap Steam** in settings. **Close window** can close the active window or browser tab. Save changes first.

**Hold Steam for half a second** to show open apps. Release, aim at the lower half of the intended card and tap Steam within 25 seconds to [flick the card away](https://support.apple.com/guide/ipad/quit-and-reopen-an-app-ipad79518d15/ipados). You can also swipe up on the left pad or tap **Start**. Lift your thumb and aim again before the next card.

To clear several cards, hold **Start** and pause on each card in turn. Release Start to stop. The app requires a fresh aim for each dismissal because iPadOS can leave the switcher without telling the Mac. There is no automatic close-all command. Press **B** in the App Switcher to return Home.

If the card springs back, aim again and try **X** for a scroll gesture. Under **iPad → Button actions → App Switcher**, try **Deep flick** for extra travel or **Scroll** to keep the pointer in place. When Steam scrolls, X uses a quick flick. Outside the switcher X deletes text again. Check the card each time. The Mac cannot see which iPad app, card, Home page or playback state is active.

## Steam and games

**Manual switching is available in 0.0.2.** Press **L4 + L5 + R4 + R5 + Start + Select** together once to enter **Controller** mode. That’s all four rear grips and both menu buttons. No hold is needed. By default, Obelisk games start in Controller mode with native gamepad input, including menus. Tap Steam to release the cursor and return to Desktop. In Gaming, turn off **Start Obelisk games in Controller mode** to use the six-button switch exclusively. Turn off **Use Obelisk’s gamepad support** for keyboard and mouse controls in Obelisk.

With **Gaming → Map all controls in games** on, the switch routes the entire controller through the app in CrossOver, Minecraft and other recognized Mac games. This also works during pointer capture in browser games and Unreal. Steam games use native Steam Input when enabled. Turn this setting off for a native handoff in every game.

In mapped Obelisk, CrossOver and Minecraft menus, **A** confirms, **B** goes back, and the D-pad or left stick moves between items. Aim the cursor with the right stick or pad and click with RT. When the game captures the cursor, the app switches to gameplay bindings. Mapped movement uses keys, triggers act as mouse buttons and aim speed varies with stick or pad position. Games can use different key bindings.

| Choose a mode in Gaming | How it works |
| --- | --- |
| Native | The game or Steam Input reads the physical sticks, triggers and buttons. The game’s layout determines how the trackpads work. |
| Mapped | The app sends keyboard and mouse input. Move with the left stick or pad and aim with the right stick or pad. |

**Return to Desktop.** Release all six buttons and press them together again. To send Escape as you leave, tap **Steam** instead. After Escape, click back into a recognized game to resume when it captures the cursor. You can also switch back manually with the same six buttons.

**Gaming → Game trackpads.** The default **Left + right sticks** layout uses the left pad for movement and the right for aiming. Hold a thumb above center to keep moving forward. Move back to center to stop or lift to return control to the physical stick. Choose **Both → right stick** to aim with either pad. If both are touched, the right pad wins. The physical left stick handles movement in this layout. These options affect the app’s mappings. Steam Input games use their own layout.

**Game haptics.** Both pads give short ticks during a slide and a pulse on a click in Controller and Mapped modes. Holding still keeps the direction active without repeating the pulse. **Feel ticks while sliding** and the haptic strength are shared with Desktop. Set strength to zero to mute the app’s feedback. Games and Steam can send their own feedback.

**Obelisk trackpads in native mode.** In Native mode, the app can supplement Obelisk’s native controls while the game has captured the cursor. With the default layout, the left pad holds WASD and the right pad moves the mouse. Movement keys are on or off. Use the physical left stick for variable movement speed. The physical sticks, triggers and buttons still go directly to Obelisk. For gamepad-only input, turn off **Gaming → Obelisk trackpads in native mode**.

**Player 1 in Obelisk.** Quit the game and Obelisk first. In Gaming, choose **Open with Steam Controller**. This starts native mode and asks SDL to expose only the USB or Bluetooth Steam Controller to that instance of Obelisk. The Xbox stays connected to macOS. If a launcher discards the request, the game may still see both devices. To undo the filter, quit Obelisk and launch it normally.

**Compare controllers.** In Input test, choose **Compare controllers**. The panel opens a local SDL game client. It shows the physical Steam Controller and Xbox Elite Series 2 separately, including supported controls, current activity and which controls moved during the test. The order belongs to the test client. Another game may open devices in a different order. Stop the comparison before playing. The reader closes on focus loss. The last comparison stays on screen until you leave the page or start another test.

**Hardware preview.** Compare the Steam sticks and touchpads with a connected Xbox controller. The bars show the triggers. This panel shows input values before the game applies its sensitivity and dead zones. Motion gestures default to off. Slide ticks default to on, with strength at 95%. Existing preferences are preserved. Set haptic strength to zero to mute automatic feedback.

**Automatic switching is optional.** In **Settings → Games**, enable the games you want the app to recognize. Choose from Steam, Obelisk, CrossOver, Minecraft, browser games, other Mac games and Rampage/Unreal. Start Steam games from the regular desktop client. In supported games, click inside the window and let the game capture the cursor. For **Rampage/Unreal**, press Play in the editor.

**Leave and resume with automatic switching.** Press Steam once to send Escape and return to Desktop. Play In Editor uses Shift + F1 to keep the session running. Click into the game again to resume. If a game ignores Escape or uses its own software cursor, use that game’s menu to release the pointer. Switching applications releases held inputs.

**Override Steam.** On the desktop, the app reserves the physical Steam Controller first. Steam’s shortcuts for other controllers stay available while the controller is reserved. If the stream stalls, the app releases the controller, tries to block duplicate Steam mouse and keyboard events, then retries the reservation after a delay. This fallback can affect Steam shortcuts from other controllers. Turn off Override Steam to share control.

**Optional keyboard layouts.** For Mapped mode, assign keys in **Controls → WASD**. To use compatible layouts that Steam has downloaded, enable **Read downloaded Steam layouts**. Your own bindings take priority. The app imports simple button bindings from a game’s default preset, skips macros and action sets, and leaves Steam files unchanged.

**Gamepad routing for automatic switching.** With “Try Xbox if no layout matches” on, the app uses the following routes when there are no custom game controls or matching keyboard layouts.

- **Steam games** can use Native Steam Input in the regular Steam client. Steam handles both pads through its game layout. If pressing Steam opens the client, turn off Guide Button Focuses Steam under Steam → Settings → Controller.
- **Obelisk** handles the physical sticks, triggers and buttons through its gamepad support. For discovery before the game window opens, the app briefly shares your controller when a new launch filename appears in Obelisk’s Steam log folder. It never reads the log contents. With the default pad layout during capture, the left pad sends WASD, the right pad moves the mouse and their clicks send Shift and C. If the game ignores mixed input, turn off “Use Obelisk’s gamepad support” to use one mapping for all controls. If the game listens only to the Xbox, try launching with just the Steam Controller connected.
- **Other supported games** can use a virtual gamepad with macOS 15 or later and virtual HID access. If that fails, the app uses Valve’s keyboard template or its own keyboard and mouse mapping. Minecraft Java and the editor use keyboard controls.

Turn off “Try Xbox if no layout matches” to always use keyboard and mouse mappings in automatic game mode.

**Voice chat.** Tap **•••** to hold T for push-to-talk and tap again to release. Use the game’s push-to-talk setting and check its binding. Voice toggling is disabled in Minecraft, where T opens text chat. Switching away, disconnecting or pressing Steam releases T. The app never records your microphone.

### Build a Steam Input layout

1. Open **Steam → Settings → Controller** and check that Steam sees the controller. Check for firmware updates here. If macOS asks Steam for access, its permissions are separate from this app’s.
2. Select a game in **Library** and open the controller icon. In the game’s **Properties → Controller**, enable Steam Input if the game needs it.
3. Open the current layout. Preview a recommended layout, template, community layout or personal layout, then apply it. Start with a gamepad template for games with controller menus.
4. Open **Edit Layout**. Choose an input and assign a command. Use the gear beside a command for behavior settings. Try a rear grip for Jump so your thumb can stay on the aiming stick.
5. Test one change in a safe area. If the game flickers between keyboard and controller prompts, choose **Joystick Move** on each supported pad and assign its output to the corresponding stick. Hold your thumb off center to check for sustained movement. Save a personal copy with the layout export option.

[Valve’s Steam Input Configurator guide](https://store.steampowered.com/news/group/45479024/view/508485755865138098) covers layouts and advanced controls. Steam saves these per-game choices separately from the Mac app’s profiles.

### Keyboard-and-mouse games

Choose **Gaming → Mapped** for the keyboard and mouse controls below. Use **Controls → WASD** to match your game’s key bindings.

| Input | Output |
| --- | --- |
| Left stick or left pad | WASD movement |
| Right stick or right pad | Mouse aim |
| A / R4, B / R5 | Space, Escape |
| X, Y | R, E |
| LT, RT | Secondary, primary mouse buttons |
| LB, RB | Q, F |
| L3 / L4, R3 / L5 | Shift, C |
| D-pad Up, Left, Right, Down | 1, 2, 3, 4 |
| Select, Start | Tab, Escape |

**RAMPAGE developers.** With KeysGame and its local KWLive service running, press Start in the editor to play. A jumps, B crouches, L3 sprints and Select changes the camera. Hold Start for 1.1 seconds during Play-in-Editor to request Stop. This assumes the default editor shortcuts.

## Profiles and backups

![The Controls page includes Mac, iPad, Keyboard and WASD mappings and a search box.](controls.png)

1. In **Settings → Profiles**, name your current setup and choose **Save current** before experimenting.
2. In **Controls**, choose **Mac**, **iPad**, **Keyboard** or **WASD**. Search for a button or an action and choose its replacement. Changes save automatically. **Unassigned** disables a button. **Use default** resets one. **Reset buttons** resets that control group. **Undo** reverses the latest edit.
3. Save the adjusted setup under another name. Choose **Use** to load a saved profile or **Replace with current settings** to update it.
4. To share one saved profile, choose **Export…** and send the `.controllerprofile` file. On the other Mac choose **Import or restore…**, then **Use**.
5. For a private backup, choose **Back up all…** and keep the `.controllerbackup` file somewhere safe. Restoring replaces the current settings and saved library after confirmation. Use **Undo** if needed. Permissions, Bluetooth pairings and the iPad driver must be set up on each Mac.

## Controller secrets

- **Backpack mode.** With the controller on, hold **all four rear grips + Steam** until it shuts down. Two white blinks when pressing Steam mean the travel lock is doing its job. Repeat the combination or connect the controller directly to a computer with USB-C to wake it. [Valve’s startup shortcuts](https://help.steampowered.com/en/faqs/view/345E-F55E-E96C-E0CF) also cover switching connections.
- **Sprint at the edge.** In Steam Input, try an outer-ring command on the movement stick. Bind Shift there in a keyboard layout so a light push walks and a full push runs.
- **A tiny Wilhelm scream.** [PC Gamer documented](https://www.pcgamer.com/hardware/steam-machines/valve-snuck-a-wilhelm-scream-easter-egg-into-the-new-steam-controller/) a surprise haptic sound during free fall in Steam Big Picture. It hasn’t been verified on this Mac build. Watch the demonstration in the article and keep your controller in hand.

## Troubleshooting

| Symptom | First thing to check |
| --- | --- |
| No device in Input test | Check for solid blue, reconnect the correct Bluetooth slot and check Input Monitoring. |
| Input test works but clicks fail | End the test, return to Desktop and check Accessibility. |
| Both switches are on after an update but access is denied | Use **Reveal in Finder** to identify the installed copy. Remove only the outdated app entry from each affected permission list, add the installed copy and reopen it. |
| Two clicks, duplicate typing or skipped Dock items | Quit Steam and other remappers temporarily. Try a single D-pad tap. If that fixes it, review Steam’s desktop layout for overlapping commands. |
| Pointer keeps moving at rest | Release both sticks. Check centering in Input test, then increase the stick dead zone slightly. Test pad movement separately. |
| Steam opens Mac Mission Control while you’re on iPad | Confirm **iPad helper ready**, check the selected edge, cross back to Mac and re-enter. Click the iPad with the controller before trying again. |
| iPad helper stopped after rebuilding | Repackage the helper for the exact installed app signature and reopen the app. |
| No capture file | Check Screen Recording permission, reopen the app, stop any active recording and look in `~/Movies/Steam Controller`. |

**Feedback.** Choose **Settings → Feedback**, pick a topic and write a short report. Your draft stays on your Mac. Choose **Copy report** to share it yourself. **Review on GitHub** opens a public issue draft. Read it, remove private information and submit in your browser. A local draft alone never reaches Jesse.

**Updates.** Open **Settings → General → Updates**. Choose **Check now** for a single check or opt into **Automatically check for updates** to receive notifications. You choose when to install. [Sparkle](https://sparkle-project.org/documentation/customization/) checks the signed release feed on GitHub and verifies downloaded updates before extraction. Back up your profiles first, quit the old copy and keep one installation. Recheck input permissions and iPad helper status afterward.
