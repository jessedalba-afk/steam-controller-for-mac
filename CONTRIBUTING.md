# Contributing

Development has taken place on Apple silicon with macOS 27.2. Use a Mac with the Swift compiler and macOS SDK selected through Xcode or its command line tools. Run the following commands from the repository root.

## Build without replacing the installed app

```sh
./Tests/run.sh
./Tests/Focus/run.sh
./Tests/Fields/run.sh
./Tests/Dock/run.sh
./Tests/Placement/run.sh
./Tests/Gestures/run.sh
./Tests/Profiles/run.sh
./Tests/Capture/run.sh
ORBIT_DEST="$PWD/Builds/Steam Controller for Mac.app" ./build.sh
codesign --verify --strict "Builds/Steam Controller for Mac.app"
```

The tests use simulated controller input. The build generates the artwork, compiles with `swiftc` and signs the app locally. Without `ORBIT_DEST`, the build script writes to your Applications folder. Read [Security and privacy](SECURITY.md) before granting permissions or installing the optional iPad helper.

## Test changes

Add regression checks for input changes. Exercise press, hold, release and cancellation. Include a case that switches focus or changes mode while a button is held. Use synthetic events in test fixtures.

For hardware testing, run one controller app at a time. Use disposable windows and a blank text document. Verify that games receive controller input without duplicate desktop commands. For iPad features, check both directions of the Universal Control handoff and verify the result on the iPad itself. Distinguish a command accepted by the helper from a visible change on the destination.

### Navigation release check

Keep an ordinary window visible behind the Dock and use test folders. Check the visible selection after each tap. A successful key delivery alone cannot establish that a folder opened.

| Starting point | Controller input | Expected result |
| --- | --- | --- |
| Documents displayed as a fan | A, Up, Up, Down, B | First item, second item, first item, then close. The window behind it stays unchanged. Repeat with a right pad click to open. |
| Applications displayed as a grid | A, Up, Left, Up, Right, Down | Selection moves within the grid and ends where the first Up landed. Use a full bottom row for this sequence. |
| Calculator highlighted in Applications | A, then the D-pad | Calculator opens. Move between its keys in all four directions without activating a key. |
| Bottom row in a window above a visible bottom Dock | Down, Right, Left, Up | Enter the Dock near the current column, move one icon each way, then return to the window. |
| Dock shortcut menu | LT over the icon, Up or Down, Right on Options, Left, B | Move between menu items, enter and leave the submenu, then dismiss the menu. |
| iPad Files in grid view | Select Files (⌘O), D-pad to an empty folder, A, B | The location bar changes to the folder name, then returns to the enclosing location. No rename field or preview appears. |


## Prepare a contribution

```sh
./Tests/release-check.sh --list
```

This read-only check lists tracked files and untracked files eligible for Git, validates shell scripts and flags common release mistakes. It does not stage, commit or publish anything. Review the list and your final diff manually. The scan cannot tell whether an image contains private information or whether every secret has been removed.

Keep local builds in `Builds/`. Put only reviewed, cropped documentation images in `docs/`. Remove account names, notifications, device identifiers and private content before sharing screenshots.

In a pull request, describe the user-visible change, tests run, and any hardware or app combinations you could not verify.

## Build release files

Run `./Release/source.sh` inside the Git checkout to package the checked sources. The ZIP includes reviewed documentation images and excludes local builds. To make a drag-to-install DMG from the signed app, run the following on a Mac with Python 3 and Xcode installed.

```sh
python3 -m venv Builds/packaging
Builds/packaging/bin/python -m pip install dmgbuild==2.0.0 ds_store==1.3.4 mac_alias==2.2.4
Builds/packaging/bin/python Release/dmg.py "Builds/Steam Controller for Mac.app" "Builds/Steam-Controller-for-Mac-0.0.2.dmg"
```

Use a new filename when testing a second disk image. The packager mounts its output read-only, compares the installed files and signature with the input app, checks the Applications link and Finder layout, and ejects the image. Never ship the locally generated iPad helper package.

Build the per-user installer with `./Release/installer.sh "Builds/Steam Controller for Mac.app" Builds/Steam-Controller-for-Mac-0.0.2.pkg`. The script expands the package and checks its signed payload. A local ad hoc build does not establish a verified Apple publisher.

The app build downloads a pinned Sparkle archive. Set `SPARKLE_DIR` to a directory containing that original archive to build offline. Release maintainers with the corresponding Keychain signing identity can run `./Release/feed.sh Builds/Steam-Controller-for-Mac-0.0.2.dmg v0.0.2` to create and verify a local feed. Keep the private key outside all packages. Before launch, confirm the repository name matches the built-in issue and feed URLs. Smoke-test updates from an older build and check that the local helper matches the updated app.

## Check Dock navigation on macOS

Use a harmless app with a visible sidebar and keep the pointer still during each launch. Test both a cold launch and switching back to an open window. The geometry tests cannot verify system menu tracking.

1. Hover a neighboring Dock icon, step onto the test app with the D-pad, and press A. Check that the highlight enters the window. Press Down twice and verify that it moves one item at a time inside the app.
2. Click the same icon with the right pad. Press Down immediately, then again after the window opens. Repeat with a normal A click from the pointer. The pointer should leave the Dock in both cases.
3. Right-click the icon with LT. Use Up and Down across a separator, Right on Options, then Left. Check that B dismisses the menu without navigating back in the underlying app.
4. Reopen the menu and use A on the app’s existing window entry. Press Down and check that selection moves into the window. Avoid commands that quit the app or change Dock preferences.
5. Repeat the navigation in a web app. Verify that a page-sized clickable group does not hide its buttons. Move the pointer manually during a launch to verify that delayed selection stops.
