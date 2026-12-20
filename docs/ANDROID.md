# Android

Valley VR targets the Galaxy S21 FE. See the [viewer guide](PHONE_VR.md)
for setup and controller instructions. Performance measurements below come
from the original single-screen game.

## Building an APK

Godot's Android export needs three things present, and the failure when one is
missing is usually unhelpful.

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@17
export PATH="$JAVA_HOME/bin:$PATH"
mkdir -p build   # Godot does not create the target folder
godot --headless --path . --export-debug "Android" build/valley-vr.apk
```

This command creates a debug APK for arm64-v8a. For a release APK, set
the Android release key, alias and password outside the repository. Use
`--export-release` with the same preset.

Inspect it with `~/Library/Android/sdk/build-tools/36.1.0/aapt2 dump badging build/valley-vr.apk`:
package `com.bulwinkel.valleyvr`, versionCode and versionName from the preset,
permissions RECORD_AUDIO (press-to-talk voice, asked only on the first press),
INTERNET, ACCESS_NETWORK_STATE and ACCESS_WIFI_STATE (two phones in one valley),
landscape, `allowBackup=true` on purpose so a child's valley survives a new phone.
`_check_the_android_preset_is_what_a_phone_needs` in `src/dev/ci_check.gd`
pins these values.

## Lifecycle

- Home, the app switcher or a call send `APPLICATION_PAUSED`: the game saves,
  lets go of the stick and closes the microphone. Android may kill the process
  afterwards; the next start loads that save.
- Resuming, even days later, holds the clock still for two frames, grows the
  plants for the time away and turns the day over.
- In VR, Back restores the single-screen view. Otherwise it closes the top
  panel. If no panel is open, Back saves the game and quits.
- Refusing the microphone shows a short notice and nothing else; the game works
  without voice. The game needs no network to start.

| Needs | Where | Note |
|---|---|---|
| JDK 17 | `/opt/homebrew/opt/openjdk@17` | Not 21 or 26. Godot 4.7 wants 17. |
| Android SDK | `~/Library/Android/sdk` | Build-tools 34 or 36, platform 34+. The APK targets SDK 36, minimum 24. |
| Export templates | `~/Library/Application Support/Godot/export_templates/4.7.2.stable` | Version must match the editor exactly. |
| Debug keystore | `~/Library/Application Support/Godot/keystores/debug.keystore` | Password `android`, alias `androiddebugkey`. |

**A JDK being installed is not a JDK being on `PATH`.** Homebrew installs into
`/opt/homebrew/opt/` and does not link JDKs by default, so `java -version` fails
while three of them sit on disk. Export the two lines above.

The paths themselves live in the editor settings, not in the project:
`export/android/java_sdk_path` and `export/android/android_sdk_path` in
`~/Library/Application Support/Godot/editor_settings-4.7.tres`. They are per
machine, so a fresh checkout on another computer has to set them again.

## Installing on a device

Developer options on, USB debugging on, then:

```sh
~/Library/Android/sdk/platform-tools/adb install -r build/valley-vr.apk
```

`cannot connect to daemon at tcp:5037` at the end of an export is `adb` not
running with no device attached. It is harmless — the APK is already written.

## What the numbers say

Measured on an M3 Max with the mobile renderer, vsync off, at the camp:

| | Before | After |
|---|---|---|
| Median frame | 2.51 ms | **1.50 ms** |
| Mean | 3.20 ms | 2.16 ms |
| 95th percentile | 6.47 ms | 6.68 ms |

The change was making the outermost LOD ring four times coarser — step 4 to
step 16. At two hundred metres a chunk is then eight triangles across, which is
invisible, and it removed 18,432 triangles a frame for nothing given up. The
horizon was checked in a screenshot afterwards: no faceting.

**These numbers are not tablet numbers.** A mid-range tablet GPU is somewhere
between eight and fifteen times slower than this laptop, which puts 1.5 ms at
12–23 ms, or about 44–83 fps. That should be comfortable, but it is an estimate
from a ratio and nothing more. The real measurement needs a real device.

## What a tablet actually runs out of

Draw calls, not triangles. The terrain is one call per chunk and the ring radius
squares, so radius 9 is 361 calls a frame before anything else is drawn. That is
the number to watch, and `_check_it_will_run_on_a_tablet` fails the build if it
passes 400.

Collision is worse than drawing: only the two nearest rings have any, because a
`HeightMapShape3D` per chunk across the whole world would cost more than the
rest of the frame together.

Vegetation is 5,875 plants in about 49 `MultiMeshInstance3D` tiles. One node per
plant would be 5,875 draw calls and nothing else would matter.

## The launcher icon

Four layers, generated from SVG by `Godot --script` (no converter is installed
on this machine and none is needed):

| Layer | Purpose |
|---|---|
| `main_192.png` | The legacy square icon, for Android below 8. |
| `foreground_432.png` | Headset with a mountain view on a transparent layer. |
| `background_432.png` | The sky gradient, full bleed and square — the launcher applies its own mask, so rounding here would show as a double edge. |
| `monochrome_432.png` | A flat silhouette for Android 13+ themed icons. |

Keep the whole headset inside the central circle with a diameter of 288 px.
The icon check compares the Android PNGs with their SVG sources.

`aapt2 dump badging` reports one warning about a missing `themed_icon.xml`.
That is a dangling reference inside Godot's prebuilt export template, present
before any icon was set here, and it is cosmetic: the adaptive icon and its
monochrome layer are both in the APK and wired up.

## Still to check on a real device

Named here so they are not mistaken for done:

- **Frame times on the actual tablet.** Everything above is a ratio.
- **Touch targets.** The buttons are 96 px and the keypad 92 px, which is right
  on a 1280-wide capture, but a tablet's density is different.
- **Thermals.** A laptop at 1.5 ms a frame is idling; a tablet at 20 ms is
  working, and will throttle after ten minutes in a child's hands.
- **Battery.** Related, and the thing a parent notices.
- **The virtual stick under a small thumb.** It was sized against a screenshot,
  not against a six-year-old.
- **Networking over real Wi-Fi**, rather than two processes on one machine.
