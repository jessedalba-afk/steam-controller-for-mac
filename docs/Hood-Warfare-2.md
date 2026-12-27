# Hood Warfare 2 in Obelisk

**Steam Controller for Mac v0.0.2, installed build 42**

Tested over Bluetooth with the 2026 Steam Controller.

Desktop keeps the familiar controls. The right pad points, the left pad scrolls, **A** selects and **B** goes back. Build 42 lets Obelisk read the physical controller through launch, menus and gameplay. You can switch modes without opening Big Picture.

## Set up the tested configuration

1. Quit Hood Warfare 2, Obelisk and the Steam desktop client. Temporarily disconnect other gamepads in **System Settings → Bluetooth**. Leave the Steam Controller connected.
2. In the app, check **Permissions** for Input Monitoring and Accessibility.
3. Open **Gaming → Game settings**. Enable **Use Obelisk’s gamepad support**. Disable **Obelisk trackpads in native mode**. That option adds keyboard movement and mouse aiming. Use the physical sticks for analog movement and aim.
4. Enter **Controller** mode with the shortcut below, then launch Hood Warfare 2 from Obelisk’s library. Navigate with the D-pad, confirm with **A** and back out with **B**.

To switch manually, press **L4 + L5 + R4 + R5 + Start + Select** together once and release all six. Repeat to switch back. **Steam** sends Escape and returns to Desktop. The center **•••** button toggles holding **T** for games using that push-to-talk binding.

## From Quick Play to a match

![Hood Warfare 2 game log showing Quick Play and the Downtown map](Hood-Warfare-2.png)

The second session used the same controller on Bluetooth with the Xbox disconnected. The game recorded a Quick Play selection, a successful server connection and the Downtown map appearing at the player start. The graphic shows elapsed times from the game log.

## What the first test showed

With both controllers connected, a Windows XInput receiver assigned the Xbox Elite Series 2 to slot 0 and Steam to slot 1. Both registered all four D-pad directions, both sticks and proportional triggers. In a separate check, exclusive access by the app blocked Obelisk’s Steam Controller updates for eight seconds. Sharing restored them.

With only Steam in slot 0, Quick Play showed **Include Player Hosted** highlighted. The receiver recorded two Down presses 381 ms apart, then **A** 256 ms later. **Choose Loadouts** appeared within 4.3 seconds of the first Down. After another **A**, gameplay was visible within nine seconds of that first Down.

The receiver ran separately from the game. The test leaves individual highlight changes, two-controller gameplay, Select, analog trackpads, haptics and voice chat unverified.
