# Desk Cam v1: record the desk from the menu bar

The fastest useful version. This file takes priority over `0004-desk-camera-roadmap.md`, which is the longer-term roadmap. It also replaces section 0 ("Priority 1") and milestone 1 there, because the live view and camera choice belong inside the menu. Build nothing from `0004-desk-camera-roadmap.md` unless it is also listed here.

## The result

1. Open the BetterCapture menu.
2. Pick **Main** or **Ultrawide** on the phone.
3. See that camera live inside the menu, and arrange things in the frame.
4. Choose **Video** or **Timelapse**, press Record, then Stop.
5. The clip is saved in BetterCapture's output folder. Videos have sound from the chosen microphone, and timelapses are silent.

The screen and the desk can also be recorded at the same time, as two separate files that line up.

Before recording, the menu also shows whether the chosen microphone is picking anything up.

## Approach

No Android app in v1. The scrcpy server already runs on this phone and can stream its cameras over USB. The Mac app talks to it directly and uses one stream for both the preview and the recording.

```
Phone camera -> scrcpy server (H.264 or H.265) -> USB / adb -> Mac app
                                                       |-> live view in the menu
                                                       |-> .mov or .mp4 file in BetterCapture's output folder
```

Accepted limits for v1:
- Recording happens on the Mac, so unplugging the cable ends the clip. Footage up to that point must be kept.
- No manual focus or exposure.
- Clips are silent until step 5.
- No Apple Photos import. Don't request Photos access or add code for it.

Put the phone link behind a small interface that delivers encoded frames with timestamps, so a custom phone app can replace it later. Don't build anything else for that future.

## Setup

- Phone: Samsung SM-A166B, Android 14, authorised in adb. Camera `0` is main, `2` is ultrawide. Ignore `1` and `3`.
- scrcpy 5.2 from Homebrew. Server file: `$(brew --prefix)/share/scrcpy/scrcpy-server`.
- Mac: Apple silicon M1. BetterCapture needs macOS 15.2 or later, and Xcode with Swift 6.2 or later.
- Base: this fork of BetterCapture. Follow its `AGENTS.md`.

### Where things go

Use BetterCapture's existing folders. Don't create a separate Desk Cam folder, target or package on the Mac side.

| What | Where |
|---|---|
| Data types and settings | `BetterCapture/Model/` (settings go in `SettingsStore`, as an extension file like `SettingsStore+PresenterOverlay.swift`) |
| Phone link, stream parsing, recording | `BetterCapture/Service/` |
| Desk camera state and actions | `BetterCapture/ViewModel/DeskCameraViewModel.swift` |
| Menu section, live view, microphone meter | `BetterCapture/View/` |
| Tests | `BetterCaptureTests/` |
| This spec and the roadmap | `docs/specs/` |
| Recorded clips | The app's existing output folder, `SettingsStore.outputDirectory` |

Start new type names with `DeskCamera`, because `CameraSession` and `CameraDeviceService` already exist for the Mac's own cameras. If a path here doesn't match the repository, follow the repository.

## Phone link

Checked against the real phone in step 1.

```bash
adb push "$(brew --prefix)/share/scrcpy/scrcpy-server" /data/local/tmp/bettercapture-scrcpy-server.jar
adb forward tcp:27200 localabstract:scrcpy
adb shell CLASSPATH=/data/local/tmp/bettercapture-scrcpy-server.jar \
  exec -a s app_process / com.genymobile.scrcpy.Server 5.2 \
  tunnel_forward=true audio=0 control=0 \
  video_source=camera camera_id=0 camera_size=1920x1080 \
  video_codec_options=i-frame-interval:float=.5,bitrate=5000000
```

- **Keep the command short.** Samsung's encoder setup (`CCodec::customConfigVideoEncoder`) crashes when the server's command line, from the program's name on, is too long: 253 characters works and 255 crashes. `exec -a s` shortens that name, and the bitrate is shorter as a codec option than as `video_bit_rate`. Options that match scrcpy's defaults are therefore left out: `video=true`, `video_codec=h264`, `send_dummy_byte=true`, `send_frame_meta=true`. So is `camera_fps=30`, which this phone delivers anyway.
- `send_device_meta=false` is left out for the same reason, so a 64-byte device name follows the dummy byte. So is `send_stream_meta=false`, which adds 16 more bytes: the codec's name and the picture's size. Skip all 80.
- **An interval of `.5` gives a key frame every second.** scrcpy tells the encoder to expect 60 fps while the camera delivers 30, so an interval of 1 gives one every 2 seconds.
- `scid` is left out too, so the socket is just called `scrcpy`. With it, the command is too long once zoom and light are both on.
- **2x zoom** cuts an area out of a larger picture, because scrcpy's `camera_zoom` only zooms in to the centre. The main camera uses `camera_size=3840x2160 crop=1920:1080:<x>:<y>`. The ultrawide can't film in 4K, so it uses `camera_size=2560x1440 crop=1280:720:<x>:<y>` and records in 720p. Cropped frames are timed by a different phone clock, so never compare timestamps between streams.
- The version argument must exactly match the server file. Read the installed version instead of hard-coding it, and show a clear error if the protocol doesn't behave as expected.
- The first byte received is a dummy byte. adb accepts connections before the server is ready, so retry until that byte arrives.
- Each packet then has a 12-byte big-endian header: 8 bytes of flags and timestamp, and 4 bytes of payload size.
  - Bit 63 is not expected with these settings.
  - Bit 62 marks a config packet containing SPS and PPS.
  - Bit 61 marks a key frame.
  - The remaining bits are the timestamp in microseconds.
- Payloads are H.264 or H.265 in Annex B format. H.265 needs `video_codec=h265`, and its config packets hold a VPS too. Convert to length-prefixed form for Apple's video APIs.
- Key frames 1 second apart matter: a recording can only start on a key frame, and scrcpy's default gap is much longer.
- Only one program can use the camera, so other scrcpy windows must be closed.

## Requirements

### Menu
- R1. Add a Desk Camera section at the top of `MenuBarView`, matching the existing style. Existing screen recording stays unchanged.
- R2. Choose Main or Ultrawide. Remember the choice. Disable switching while recording.
- R3. Show the live view across the full menu width at the correct shape, with no cropping, so its edges are the true edges of the recording.
- R4. A rotate button turns the view in 90-degree steps. The setting is remembered and applied to recordings too.
- R5. Stream only while the menu is open or a recording is running.
- R6. Record and Stop button with elapsed time. Recording continues if the menu closes, and the menu bar icon shows it.
- R7. Show short, specific messages for: phone not connected, phone not authorised, adb or scrcpy missing, camera in use.
- R8. The Desk Camera section must work without screen recording permission.

### Recording
- R9. Write the incoming video straight to a file without re-encoding, using the phone's timestamps. Start at a key frame, with the first frame at time zero.
- R10. Save to BetterCapture's existing output folder (`SettingsStore.outputDirectory`), including a custom folder if one is set. Use its existing date format and duplicate-name handling, with `Desk` added so desk clips are easy to tell from screen recordings: `BetterCapture_Desk_yyyy-MM-dd-HH.mm.ss.mov`.
- R11. Write in fragments, so a crash or unplugged cable leaves a playable file. On disconnect, or if the app is quit while recording, finish the file and keep it.

- R42. Use the codec, container and quality chosen for screen recordings, by having the phone encode that way. It can't make ProRes, so that gives H.264 at the high bitrate. Always film at 30 fps: the phone can't do 60, and `camera_fps=24` makes the command too long. Changes made while recording apply to the next one.

| Quality | H.264 | H.265 |
|---|---|---|
| Low | 3 Mbps | 2 Mbps |
| Medium | 5 Mbps | 4 Mbps |
| High | 16 Mbps | 8 Mbps |

  The phone's encoder doesn't go much below 3 to 4 Mbps, whatever it is asked for.

### Microphone
The user has two microphones connected to the Mac. One needs an amp switched on, and the meter is how they check it. The phone's microphone is not used.

- R18. Use BetterCapture's existing microphone switch and picker. The same choice applies to screen and desk recordings. Don't add a second picker.
- R19. Build the meter described under "Microphone meter" in `0004-desk-camera-roadmap.md`, with these changes:
  - The level scale runs from -80 to 0 dBFS, not -60, so a live but quiet microphone can be told apart from no signal.
  - Show the selected microphone's name beside the meter.
  - The meter follows the picker straight away when the microphone is changed.
- R20. Show "No signal: check the amp" when the level stays below a threshold for 2 seconds. Clear it as soon as sound returns. A quiet room can look similar, so word it as a prompt, not a fault, and never block recording.
- R21. Save that threshold per microphone. Set the starting value by measuring the real amp switched off, on in a quiet room, and on with speech. If off and on-but-quiet can't be told apart, say so and show the measurements.
- R22. Keep the meter live during desk recording, fed by the same audio that is being recorded.
- R23. Record the selected microphone into the desk clip as AAC. If Capture Microphone is off, record without sound. If the microphone disconnects, keep recording video and show a message.
- R24. The phone and the Mac use different clocks, so line up the sound with the video by matching phone timestamps to arrival times. Correct the remaining fixed delay with a saved offset, measured with a clap test.

### Screen and desk together
This replaces milestone 6 ("Both") in the roadmap.

- R25. Screen and desk recordings are independent. Either can start or stop while the other is running, without interrupting it.
- R26. Add a "Record Both" button that starts the two together, and a "Stop Both" button while both are running. If no screen content has been chosen, disable it and say why.
- R27. Show clearly which recordings are running, each with its own elapsed time, in the menu and the menu bar icon.
- R28. Save two separate files. Don't combine them into one video.
- R29. Record the selected microphone into both files when Capture Microphone is on. Changing or stopping one recording must not cut the sound in the other.
- R30. Put both recordings on the Mac's clock and save the difference between their first frames in a small JSON file beside the clips, so they can be lined up in an editor.
- R31. Hide Pause while both are running, because pausing only the screen would break the alignment. Pause works as before for screen-only recording.
- R32. If one recording fails, or the phone is unplugged, the other continues and the user is told.
- R33. Save both files in the same output folder.

### Video or timelapse
This applies to the desk camera only. Screen recordings are always normal video.

- R34. Add a Video / Timelapse switch to the Desk Camera section, above the Record button. Remember the choice and lock it while recording.
- R35. When Timelapse is chosen, show a speed picker with what each speed means:

| Speed | Keeps one frame every | 1 hour becomes |
|---|---|---|
| 30x (default) | 1 second | 2 minutes |
| 60x | 2 seconds | 1 minute |
| 120x | 4 seconds | 30 seconds |

- R36. Make the timelapse by keeping only key frames from the stream, which are complete pictures, and writing them without re-encoding at 30 fps. Choose them by the phone's timestamps, not by counting, so an irregular key frame doesn't change the speed.
- R37. While recording, show both the real elapsed time and the length of the finished timelapse so far. The live view stays at normal speed.
- R38. Timelapses have no sound. Say so in the menu, and hide the amp warning in this mode.
- R39. Name the files `BetterCapture_Desk_Timelapse_yyyy-MM-dd-HH.mm.ss.mov`.
- R40. "Record Both" works in this mode: the screen records as normal video while the desk records a timelapse. Save the speed in the JSON file with the start difference.
- R41. Keep the Mac from going to sleep while any desk recording is running. The display may still turn off. Closing the laptop lid can still stop a recording, so mention that in the timelapse help text.

### Fork basics
- R15. Use a different app name and bundle identifier, and disable the Sparkle updater.
- R16. Find adb at `/opt/homebrew/bin/adb`, since apps opened from Finder don't inherit the terminal's PATH.
- R17. Sign with one stable development identity, so permissions aren't requested again after every build.

## Steps

Make each step work on the real phone before starting the next. Commit after each.

1. **Prove the stream.** Build the unmodified fork. Then use a small test to read 10 seconds from each camera, save it as a playable file, and report resolution, frame rate and start-up time.
2. **Live view.** Camera choice and stream in the menu.
3. **Record.** Start, stop, and a playable file in the output folder. **Usable from here, without sound.**
4. **Microphone meter.** Including the amp check with the real microphones.
5. **Sound.** The selected microphone recorded into desk clips.
6. **Screen and desk together.** From step 3 onwards, keep the desk camera separate from the screen recorder's state, so this step doesn't need a redesign.
7. **Timelapse.** The switch, speeds and silent output. **This completes v1.** It needs only step 3, so it can be moved earlier.

## Done when

- The five actions under "The result" work from a normal launch, with no terminal open.
- Both cameras work, and switching takes under 3 seconds.
- The live view is under 500 ms behind real life.
- A 10-minute 1080p recording plays correctly with the right duration.
- Pulling the cable mid-recording leaves a playable clip.
- Switching between the two microphones changes the meter immediately, and switching the amp off and on is clearly visible.
- Desk clips have sound from the selected microphone, within 80 ms of the picture at the start and end of a 10-minute clip.
- A 10-minute recording of both gives two playable files. After applying the saved difference, a clap or on-screen flash lines up within 100 ms at the start and end.
- With both running, stopping either one, or unplugging the phone, leaves the other recording intact.
- Recording both adds no noticeable dropped frames to either file. Report the measured frame counts.
- A 10-minute timelapse at 30x plays smoothly for 20 seconds, within half a second. The other two speeds are checked with shorter recordings.
- A one-hour timelapse finishes and plays correctly with the display off.
- Unit tests cover timelapse frame selection, level calculation, packet parsing, H.264 conversion and timestamps. Existing tests still pass.

## Next, one at a time

Not part of v1. Rough order:

1. Import desk clips into an Apple Photos album
2. Zoom, torch and resolution controls
3. Custom phone app: focus and exposure control, and recording that survives an unplugged cable
4. Hand detection on the phone
5. Desk markers and scanner. Now planned as v2, in `0005-desk-camera-v2.md`