# Play Valley VR on a Galaxy S21 FE

Valley VR works on one screen and in a passive phone viewer. The viewer uses
the phone's orientation sensor and two cameras in the same game world. You
can look around from your seat. Leaning forward does not move the cameras.
The viewer requires a controller and single-player mode.

## Check the fit first

The [Kogan KAVRHEADSETA guide, page 3](https://assets.kogan.com/files/usermanuals/KAVRHEADSETA-QSG.pdf#page=3)
lists a maximum screen size of 6.0 inches. The
[Galaxy S21 FE screen](https://www.samsung.com/au/business/smartphones/galaxy-s/galaxy-s21-fe-5g-sm-g990elgaats/)
is 6.4 inches. This combination is outside Kogan's stated range.

- Check that the tray closes securely without force or pressure on the phone buttons.
  If the clamp presses a volume button, try the other landscape orientation.
  Use the single-screen mode if the phone does not fit securely.
- Disconnect the charging cable before you put the phone in the viewer.
- Sit down. Stop if you feel uncomfortable or see double. Take a break within
  30 minutes. The game pauses after 30 minutes of continuous headset play.

## Install and pair

1. Copy the signed `valley-vr-release.apk` to your phone. Open it from
   **My Files** and select **Install**. It installs as **Valley VR**.
   For a development build, see [Android setup](ANDROID.md).
2. If Android already shows the controller as connected, go to step 4.
3. Turn the DualShock 4 off and unplug its USB cable. Hold **Share**, then
   hold **PS** as well until the light bar flashes. On the phone, open
   **Settings → Connections → Bluetooth** and select **Wireless Controller**.
   See [Sony's pairing instructions](https://www.playstation.com/en-au/support/hardware/ps4-pair-dualshock-4-wireless-with-pc-or-mac/).
4. Open **Valley VR**. Wait for the valley to load. Check the left stick and
   **Cross** with the phone in your hand. Cross accepts the initial appearance
   if the character picker is still on screen.
5. Press **Options** or tap **Settings → VR Mode**. Two matching grids should
   appear. Place the phone in the viewer with the screen centre at the divider.
6. Adjust the viewer focus and lens spacing. Look straight ahead. Use the
   controls below until you see one sharp ring. Press and release **Cross**
   to save the settings and start. If the game asks for a controller or waits
   for tracking, tap the screen to exit setup.

## Adjust the lenses

Use these controls on the setup or pause screen.

| Control | Action |
| --- | --- |
| D-pad left / right | Decrease or increase lens spacing by 1 mm. |
| D-pad up / down | Enlarge or reduce the picture by 2%. |
| L1 / R1 | Decrease or increase the correction for curved lines. |
| Square | Restore 63 mm spacing, 100% size and curve 22. |
| Cross | Save the fit, centre the view and play. |
| Circle or a screen tap | Return to one screen without saving adjustments. |

The defaults are starting values. The lens correction is adjustable because
the actual viewer optics and the distance from your eyes can differ.

## Play with the DualShock 4

The right stick changes direction independently of where you look in the viewer.

| Control | Action |
| --- | --- |
| Left stick | Move relative to the direction you set with the controller. |
| Right stick | Turn 30° in VR. Return the stick to centre between turns. On one screen, move the camera freely. |
| L1 / R1 | Turn 30° left or right. |
| Cross (×) | Jump. |
| Square | Switch between first person and third person. |
| R3 | Face forward and click the right stick to centre the headset view. |
| Triangle | Show or hide the action buttons and pointer. |
| Right stick with pointer | Aim at a button. Use a small movement for fine control. |
| Cross with pointer | Select. Hold or drag for actions that require it. |
| Circle | Go back or close the pointer. |
| Options | Enter VR or pause to adjust the fit. |
| Hold Options for 1.5 seconds in VR | Return to one screen. Android Back also exits VR. |

To build, press **Triangle**, move the pointer to the hammer and press
**Cross**. Select a piece the same way. Move with the left stick. Press
**Triangle** again when you want the right stick to turn the camera.

If the controller disconnects, tracking stops or Android puts the app in the
background, VR pauses. Reconnect the controller, face forward and press
**Cross**. Use one screen for multiplayer, voice, profile changes and resets.

## Run the checks

Use Godot 4.7.2 with matching export templates. Run these commands from a
fresh checkout. The preview uses a fixed head pose on desktop.

```sh
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . --script src/dev/vr_check.gd -- --vr-preview --seed=20260903
godot --headless --fixed-fps 60 --path . --script src/dev/ci_check.gd
```

For a phone check, test both landscape orientations, recentre after a turn
and disconnect the controller while moving. The image should stay upright.
R3 should restore the forward view. Disconnecting should stop movement and
show the pause screen. Check frame pacing, temperature and picture alignment
on the phone before a longer session.
