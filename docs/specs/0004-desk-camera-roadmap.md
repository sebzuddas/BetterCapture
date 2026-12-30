# Desk Cam: requirements (v4)

Turn a desk-mounted Samsung Galaxy A16 5G into a dedicated camera, controlled from the Mac menu bar.

- **Phone app:** owns the cameras, records, and runs any machine learning.
- **Mac app:** a fork of BetterCapture with a Desk Cam section. It controls the phone, collects recordings and adds them to Apple Photos.

## 0. Priority 1: record, then Photos

Build this first and nothing else. Everything after this section describes later, incremental work, and applies to Priority 1 only where a rule is named here.

**Result:** click Record in the Mac menu bar, work at the desk, click Stop, and the clip appears in the "Desk Cam" album in Apple Photos.

**Approach:** use scrcpy, which is already installed and can see the phone's cameras, as the first recorder. This needs no Android app. The custom phone app replaces it later.

### Step 1: prove the path in the terminal
- P1. Record a 10-second clip from camera 0 at 1920x1080, 30 fps, H.265, with the phone's microphone, to BetterCapture's existing output folder. If H.265 fails, use H.264.
- P2. Stop scrcpy with an interrupt signal (SIGINT), never a forced kill, so the MP4 is finished properly. Check that the file plays and has sound.
- P3. Import that test clip into Photos and confirm that it appears once.

### Step 2: put it in the menu bar
- P4. In the BetterCapture fork, add a small Desk Cam section to `MenuBarView`: phone connected or not, Record/Stop with elapsed time, and the result of the last clip.
- P5. Start and stop scrcpy from the app. Use its own window as the live view while recording.
- P6. Find `scrcpy` and `adb` by full path (`/opt/homebrew/bin` first), because apps started from Finder don't inherit the terminal's PATH.
- P7. When scrcpy has exited and the file is readable, import it with PhotoKit into the "Desk Cam" album, creating the album if needed.
- P8. Delete nothing. Keep the original file even after a successful import. If an import fails, show the reason and a Retry button.
- P9. If the cable is unplugged or scrcpy stops unexpectedly, say so, keep the file, and import it only if it's playable.
- P10. Quitting the app while recording stops the recording cleanly first.
- P11. Keep recording behind one small Swift interface (start, stop, finished file), so the phone app can replace scrcpy later. Add no other abstractions.
- P12. Follow fork rules B1 to B7 and signing rule M21.

### Fixed for now
Camera 0, 1080p at 30 fps, automatic focus and exposure, comfortable menu layout. No settings screen, embedded preview, presets, ML or Android code.

### Known limits
- Recording stops if the cable is unplugged, and that clip may be lost.
- No manual focus or exposure.

### Priority 1 is done when
- Three clips in a row, one at least 10 minutes long, go from Record to Photos with no manual steps. Each appears once and plays with sound.
- Unplugging the phone during a recording gives a clear message and the app still works after reconnecting.
- Existing screen recording still works and existing tests pass.

## 1. Setup

| Item | Value |
|---|---|
| Phone | Samsung SM-A166B, Android 14 (API 34), not rooted |
| Link | USB-C to an Apple silicon Mac (M1), USB debugging authorised |
| Mount | Fixed, looking straight down, lens 650 mm above the desk |
| Mac tools | Homebrew, adb, scrcpy 5.2 |
| Mac base | BetterCapture (github.com/jsattler/BetterCapture), MIT, reviewed at commit `ef11d1e` |
| Needs checking | macOS 15.2 or later, and Xcode with Swift 6.2 or later |

Cameras reported by `scrcpy --list-camera-sizes`:

| ID | Facing | Largest size | Useful video sizes | Frame rates |
|---|---|---|---|---|
| 0 | Back, main | 4080x3060 | 3840x2160, 2560x1440, 1920x1080, 1920x1440 | 15, 20, 24, 30 |
| 2 | Back, ultrawide | 2576x1932 | 2560x1440, 1920x1080, 1920x1440 | 15, 20, 24, 30 |
| 1, 3 | Front | - | Not used, hide in the UI | - |

- Zoom range is 1-8x on both back cameras.
- The third back camera (macro) is not exposed. Don't try to reach it.
- Declared sizes are not proof that a mode records properly. Test each one.
- "Ultrawide" for camera 2 is inferred from its resolution. Confirm it from its focal length.

## 2. Full goals, after Priority 1

1. See and control the phone camera from the Mac menu bar.
2. Record on the phone, started from the Mac or the phone.
3. Record the screen and the desk together with one button.
4. Have finished desk clips appear in a "Desk Cam" album in Apple Photos with no manual steps.
5. Run one machine learning feature on the phone: detecting when hands are in view.
6. See the Mac microphone's level and frequency content clearly in the menu, with dB markers.

### Requested after using v1
v1 is `0003-desk-camera.md`. A 2x zoom button was added to it afterwards.

Desk camera:
- N1. (Done) Zoom to a chosen area: with 2x on, drag the live view in the menu to move the zoom.
- N2. (Done) Flashlight: a button that turns the phone's torch on and off.
- N3. (Done) The popup shown after selecting content shows the screen and phone previews side by side, instead of one above the other.

Screen recordings:
- N4. Highlight mouse clicks.
- N5. Change the mouse pointer's size and design.
- N4 and N5 affect only the recorded video. The pointer on the user's own screen stays as it is.

The mat, from the discussion on 2026-12-27:
- N6. (Done, v2) A 9:16 frame that centres on the cutting mat, using its ArUco markers, and follows it when it moves. The buffer around the mat is a guide on screen.
- N7. (Done, v2) Photos of objects on the mat with outlines, names and real measurements, for CAD and as context for AI.
- N8. (Done, v2) Export those photos as a YOLO dataset.
- N9. (v3) Stop motion: photos taken one by one become a video.
- N10. Use the desk camera as a webcam. Making a camera of our own needs a paid Apple Developer account, so try sending the picture to OBS's virtual camera first. Not tested yet.
- N11. Recognise objects live, with a model trained on the exported dataset.
- N12. (v3) 3D: photos from several angles, for height and shape.

- N13. Use an iPhone as the desk camera, instead of the Samsung or beside it. See below.

v2 is `0005-desk-camera-v2.md`, and the proposal for v3 is `0006-desk-camera-v3.md`.

### iPhone as the desk camera (N13)

Nearly everything from v1 and v2 can work. The Mac does the framing, measuring, outlining, naming, exporting and recording, and doesn't care where the picture comes from. Only the connection is made for Android.

**Route: Continuity Camera**, Apple's way of using an iPhone as a Mac camera. It needs no iPhone app and no developer account. Apple requires an iPhone XR or later with iOS 16, signed in to the same Apple Account as the Mac, and allows one iPhone at a time (https://support.apple.com/en-us/102546). Nothing has been filmed with either iPhone yet.

**Which iPhone: the old iPhone 12 first.** It can stay on the stand, so calls and picking it up don't get in the way. It meets Apple's requirements and has a 12 MP main camera (https://support.apple.com/en-us/111876). The Mac doesn't list it yet, so its video sizes are unknown. The iPhone 16 Pro is the fallback: on 2026-12-27 the Mac listed it with the sizes below.

| | Samsung A16 now | iPhone 16 Pro, Continuity Camera |
|---|---|---|
| Video sent to the Mac | 3840x2160, 30 fps | 1920x1440, up to 60 fps |
| Photos | 8 MP, from the video | Up to 12 MP according to Apple. Not tested |
| Zoom from the app | 2x, movable | None on macOS. The Mac can only crop |
| Light | Yes | The Mac lists no torch. Apple says flash works for photos. Not tested |
| Connection | USB | USB or wireless, same Apple account |
| Phone while in use | Dedicated | The user's own phone, so calls and picking it up interrupt filming. The iPhone 12 avoids this |

What it means for each feature:

| Feature | On the iPhone |
|---|---|
| Live view, recording, sound, timelapse, screen and desk together | Should work. The delay between picture and sound has to be measured again |
| Mat frame and video that follows the mat | Works with a limit: the 47 x 26 cm frame fills most of 1920x1440, at about 4 pixels per mm at best. More room to follow means less detail |
| Photos, outlines, CAD, YOLO | Should work, and may be better: 12 MP could give about 8 pixels per mm, against 4.5 now |
| Height correction | Needs the iPhone's own value, since it now assumes the Samsung's lens |

How to build it:
- I1. Add a second `DeskCameraLink` that reads the iPhone with AVFoundation and compresses its frames on the Mac. Everything after the link then stays as it is.
- I2. Stop assuming 3840x2160 (`DeskCameraMarkers.pictureSize`) and the Samsung's lens (`DeskCameraPhotoRecord.cameraHeight`). Save the camera's name in each record.
- I3. Choose the phone in the menu. Hide what it can't do, such as 2x and the light.
- I4. Take photos with `AVCapturePhotoOutput` at full size, instead of from the video.
- I5. Warn if Center Stage, Portrait or Studio Light is on. They change the picture and would spoil measurements.

**Test first, before building any of it:** on the iPhone 12, list its video sizes, then take one 12 MP photo and one minute of video of the mat. Check the detail, the measuring error against the grid, whether focus and exposure hold still, and whether the iPhone sits steadily at the right height. Compare with the Samsung, and only switch if the iPhone is clearly better.

Possible later:
- **Both phones at once.** The Samsung from above and the iPhone 12 from the side would give an object's height without calipers, and two angles for 3D (N12).
- **LiDAR.** The iPhone 16 Pro has a depth sensor, but Continuity Camera doesn't list it, and the iPhone 12 has none. It would need an iPhone app. It is made for rooms, so it's probably too coarse for small parts.
- **An iPhone app of our own**, for 4K, zoom, the light and depth. With a free Apple account it has to be installed again every 7 days, so only if Continuity Camera falls short.

### Bigger datasets

First drafted for v3, then moved here to keep v3 small.

#### Quick Capture
- E1. A switch in the Mat Photos window. While on, take a photo when something on the mat has changed and then stayed still for a second.
- E2. Don't photograph the same arrangement twice, a hand (even one held still), or an empty mat.
- E3. Play a sound for each photo, and another when one was skipped, so nobody has to look at the screen.
- E4. Give every photo the name chosen at the start, and show how many there are of it.
- E5. Afterwards, show all new photos as small pictures, so bad ones can be deleted at a glance.

#### Cleaner CAD outlines
- E10. Replace runs of short lines with straight lines, arcs and circles where they fit within 0.3 mm. Keep the original outline in the record.
- E11. Offer round holes that Vision missed, such as those by the wire cutters' hinge, for the user to accept.
- E12. Write arcs and circles to the DXF as such, so they can be selected and dimensioned in Onshape.

#### Name suggestions
- E13. Never train on this Mac. Train elsewhere, such as on a rented GPU, with Ultralytics on the exported dataset. That uploads the photos, so the user decides each time. Bring the model back as a Core ML file.
- E14. The app suggests names for new photos. The user confirms them, and nothing is named silently.
- E15. Report how often it is right on photos it has never seen. If that is below 90%, more photos come first.

### Guided 3D capture

First drafted for v3, then moved here because the phone's position is fixed. It needs the phone tilted about 45 degrees and about 35 cm away, or another camera such as the iPhone 12. Apple's Object Capture builds a mesh from 60 photos: 20 while the mat turns, with the object flat, on its side and upside down.

On 2026-12-27, with 60 computer-made photos of a part of 30 x 40 x 80 mm with a speckled surface and perfect masks:

| | Result |
|---|---|
| Phone 35 cm away | All 60 photos used. 30.5 x 40.5 x 80.6 mm |
| The same, without telling it the lens | About 4% too big |
| Phone 65 cm away, as it is now | Failed: only 33 of 60 photos used |
| Desk and mat left in the photos, with masks given separately | Camera positions wrong |
| Load on the M1 | About 25 seconds and 620 MB of memory, lowest finished quality |

Real photos will be harder: plain or shiny surfaces, blur, shadows, and masks that Vision has to find.

- G1. Guide three rounds of 20 photos. Show and say what to do next, and show a ring that fills up as the mat turns.
- G2. Take each photo by itself when the mat has reached a new angle and is still. Skip it when a hand is in the way, and ask for that angle again.
- G3. Before starting, check the tilt, the distance and that at least two markers are visible.
- G4. Find the object with Vision, paint the rest black and crop. Say so when an object can't be found, instead of building a bad model.
- G5. Give Object Capture the phone's lens, measured from the mat.
- G6. Set the size from the markers in the first round.
- G7. Save a USDZ for viewing and an STL in millimetres for OpenSCAD and Onshape, plus a record with the size and how many photos were used.
- G8. Build only when asked, one at a time, never while recording, and with a cancel button. Delete the working files afterwards, and refuse to start with less than 5 GB of free disk space.

### Not planned yet

Gesture control, automatic start and stop, editing or combining videos, cloud upload, wireless use, app store release. Don't build these or add placeholder code for them.

## 3. Architecture

```
Phone: Kotlin app                          Mac: BetterCapture fork (Swift)
  Camera2                                    Desk Cam section in the menu bar
   |- recording stream -> encoder -> MP4     Desk Cam viewer window
   |- analysis stream -+-> Mac preview       starts adb, launches the phone app
                       +-> hand detection    pulls clips -> checks -> Photos
  HTTP API on 127.0.0.1:8787  <-- USB, adb forward -->  API client
```

- The phone is the source of truth for camera state. The Mac shows what the phone reports, not what was requested.
- Recording never depends on the Mac, the cable or machine learning. If the phone is overloaded, drop analysis first, then preview, and recording last.
- One low-resolution analysis stream feeds both the Mac preview and machine learning, to limit how many camera streams the phone must run.
- The phone announces a finished clip and the Mac downloads it, so transfers can resume after the cable is unplugged.

### Repository

One repository, the BetterCapture fork:

| Path | Contents |
|---|---|
| `BetterCapture/Model/`, `Service/`, `View/`, `ViewModel/` | Mac code, in BetterCapture's existing folders |
| `BetterCaptureTests/` | Tests, alongside the existing ones |
| `android/` | Phone app (new folder, as BetterCapture has no equivalent) |
| `docs/specs/` | This roadmap and the v1 spec |
| `docs/architecture/` | Phone API description and device report |

## 4. Mac app

### Fork rules
- B1. Follow the repository's `AGENTS.md`: Swift 6.2, SwiftUI, `@Observable`, small changes, no new third-party frameworks without asking.
- B2. Keep edits to existing files as small as possible, so upstream changes can still be merged. List every existing file changed and why.
- B3. Don't put phone logic in `RecorderViewModel`, which is built around ScreenCaptureKit. Create a separate `DeskCameraViewModel`.
- B4. Use a different app name, bundle identifier and URL scheme, so it can be installed beside the original.
- B5. Disable the Sparkle updater, whose feed points at the original app.
- B6. Keep the MIT licence and copyright notice.
- B7. Existing screen recording must behave as before, and existing tests must pass.

### Menu bar
- M1. Add a Desk Cam section to `MenuBarView`, in the existing visual style:
  - Connection status, battery, temperature status and free space
  - Small preview thumbnail
  - Camera, resolution, zoom and focus lock
  - Record and stop button with elapsed time
  - "Open Viewer"
- M2. Three recording choices: Screen, Desk, or Both.
- M3. The menu bar icon shows when the desk camera is recording, even if the screen isn't.
- M4. Desk recording must not require screen recording permission.
- M5. Support the comfortable layout only. In the compact layout, the section is unavailable for now.

### Viewer window
- M6. The menu is only 320 points wide, so a separate resizable window holds the large live preview, click to focus, grid overlay and all advanced controls.
- M7. Build controls from the phone's reported capabilities. Unsupported controls are hidden or disabled with a reason.
- M8. Named presets, saved on the Mac.
- M9. Recent clips with status: on phone, copying, importing, in Photos, failed.

### Microphone meter

A display only. It doesn't change the recorded sound. Shown under "Capture Microphone" when that is on, using the full menu width and about 70 points of height:

```
Level     [##################------|---]  -14 dB
          -60    -48    -36   -24  -12 -6  0
Spectrum   . : | | : | : . : . . .
          100      500  1k       5k   10k  Hz
```

- A1. **Level:** a horizontal bar filling left to right, in dBFS, from -60 to 0, with labelled markers. Show the peak level, a peak-hold line that stays for about 1.5 seconds, and the current peak as a number.
- A2. Colours: green below -12 dB, yellow from -12 to -6, red above -6. Don't rely on colour alone.
- A3. **Clip light:** turns on at 0 dBFS and stays on until clicked. It must be clickable while recording, when the rest of the audio section is disabled.
- A4. **Spectrum:** frequency runs left to right on a logarithmic scale from about 80 Hz to 16 kHz, limited to what the microphone's sample rate allows. Bar height is level, with faint lines at -60, -40 and -20 dB.
- A5. Build on the existing `AudioLevelMonitor` and `AudioLevelMeter`. Don't open a second microphone session. The current indicator can't simply be enlarged, because:
  - It mirrors the bars around the centre and shows only about 90 Hz to 4 kHz.
  - `AudioSpectrum` keeps values already scaled to 0-1, with no true dB level.
  - `AudioLevelMeter` analyses only the last 512 samples of each buffer, so it can miss peaks.
- A6. Calculate peaks from every sample of every channel, before mixing to mono, and keep the highest value between screen updates.
- A7. Calibrate the spectrum for the FFT window, so a full-scale sine wave centred on a frequency bin reads 0 dBFS within 1 dB.
- A8. Keep the small indicators elsewhere in the app unchanged. Replace only the one in the menu's microphone row.
- A9. Run only while the menu is open, as the existing indicators do. Dim it when recording is paused.
- A10. Provide the level as text for VoiceOver.
- A11. This covers the Mac microphone only. The phone's microphone is not metered for now.

### Phone connection
- M10. Find adb at a configurable path, checking `/opt/homebrew/bin/adb` first. Apps started from Finder don't inherit the terminal's PATH.
- M11. Detect the phone, launch its app and forward the port automatically. Recover after unplugging and reconnecting.
- M12. Show a specific fix for each failure: adb missing, phone not authorised, app not installed, version mismatch, permission missing.

### Recording both
- M13. "Both" starts the phone and the screen together and saves two separate files with a shared session ID.
- M14. Measure the offset between the two start times and save it with the session, so the files can be aligned in an editor.
- M15. If one recording fails, the other continues and the user is told.

### Apple Photos
- M16. Copy finished desk clips to BetterCapture's existing output folder, check the SHA-256, then import with PhotoKit into a "Desk Cam" album. Never write to the Photos library database.
- M17. Save the Photos identifier for each clip, so restarting never creates duplicates or loses a clip.
- M18. Keep the phone copy by default. An option can delete it, but only after the import is confirmed.
- M19. Auto-import can be turned off, with a per-clip Import button. If iCloud Photos is on, long clips use iCloud storage.
- M20. Screen recordings keep BetterCapture's existing behaviour and are not sent to Photos.
- M21. Sign development builds with one stable identity, so macOS doesn't ask for permissions again after each build.

## 5. Phone app

Kotlin, with Camera2 directly rather than CameraX because manual control matters. Minimum and target SDK 34. Few dependencies.

### Camera
- F1. Switch between cameras 0 and 2. Refuse to switch while recording.
- F2. Read each camera's capabilities at startup and publish them. Offer only what the hardware reports.
- F3. Controls, each only where supported:
  - Resolution, frame rate, zoom
  - Focus: continuous, tap to focus, lock, manual distance
  - Exposure: auto, compensation, lock, manual ISO and shutter
  - White balance: auto, presets, lock
  - Torch, stabilisation, anti-flicker 50/60 Hz (default 50 Hz, UK mains)
- F4. Remember settings separately for each camera.

### Recording
- F5. MP4, H.265 by default with H.264 as an option. Adjustable bitrate, microphone on or off.
- F6. If a mode can't run recording, preview and analysis together, report which one is unavailable.
- F7. Continue recording if the cable is unplugged or the Mac app quits.
- F8. Roll over to a new file before 4 GB. Finished parts stay playable if the app later crashes.
- F9. Stop cleanly, keeping the file, when storage is low or the phone reports severe overheating.
- F10. Name files on the phone `BetterCapture_yyyy-MM-dd-HH.mm.ss_camN_partNN.mp4`, matching BetterCapture's date format, with correct creation time and rotation.

### Machine learning
- F11. Detect whether hands are in view, using MediaPipe on the analysis stream. Off by default.
- F12. Run at a low rate, starting at 5 frames per second, and reduce or pause it as the phone heats up.
- F13. Save results as time ranges in a JSON file beside each clip, and copy it to the Mac with the clip. Don't alter the video.
- F14. All processing stays on the phone.

### Phone screen
- F15. Full-screen preview, record button, elapsed time, current mode and connection status.
- F16. Keep the app awake in use, with a dimmed, mostly black mode to reduce heat and burn-in.

## 6. Phone API

HTTP and JSON. Endpoints can change if there's a good reason. Keep the description in `docs/architecture/PHONE_API.md`.

| Method | Path | Purpose |
|---|---|---|
| GET | `/v1/capabilities` | API version, cameras, modes, supported ranges |
| GET | `/v1/state` | Settings, recording, battery, temperature status, storage |
| GET | `/v1/clock` | Phone time, for measuring the offset |
| GET | `/v1/events` | Live changes and finished clips (server-sent events) |
| PATCH | `/v1/settings` | Change one or more settings |
| POST | `/v1/focus` | Focus at normalised x, y |
| POST | `/v1/recording/start`, `/v1/recording/stop` | Recording control, with optional session ID |
| GET | `/v1/preview.mjpeg` | Preview stream |
| GET | `/v1/recordings` | Finished clips with size and SHA-256 |
| GET | `/v1/recordings/{id}` | Download, with Range support |
| GET | `/v1/recordings/{id}/analysis` | Hand detection results |
| DELETE | `/v1/recordings/{id}` | Delete one finished clip |

- Bind to loopback only.
- Require a random per-session token, passed to the app through adb at launch, since other apps on the phone can reach loopback ports.
- Invalid settings return a clear error and leave the camera running as it was.

## 7. Targets

Measure these on the phone. If one can't be met, report the real figure.

| Measure | Target |
|---|---|
| Preview on the Mac | At least 15 fps at about 720p, under 300 ms delay |
| Setting change visible in preview | Under 500 ms |
| 1080p30 recording with preview | 30 minutes, under 1% dropped frames |
| The same with hand detection on | No extra dropped frames |
| 4K30 recording | 10 minutes, or a documented limit |
| Screen and desk alignment after applying the offset | Within 100 ms |
| Clip in Photos after stopping | Under 30 s for a 1-minute 1080p clip |

## 8. Milestones

Stop after each one, show the evidence, and wait for approval. Each leaves a working app. Milestone 1 is Priority 1. The rest can be reordered where they don't depend on each other.

1. **Record to Photos.** Section 0, using scrcpy.
2. **Probe.** Report full Camera2 capabilities for cameras 0 and 2, and test recording, preview and analysis streams together at 1080p and 4K. Write `docs/architecture/PHONE_DEVICE_REPORT.md` and update this spec if the results contradict it.
3. **Phone recorder.** Android app with preview, camera switching and reliable recording from its own screen. Needs 2.
4. **Phone app control.** API, connection handling, full Desk Cam section and viewer window. The phone app replaces scrcpy once it's at least as reliable. Needs 3.
5. **Transfers.** Copy, check and resume clips from the phone, then use the existing Photos import. Needs 4.
6. **Both.** Screen and desk recording together, with the measured offset. Needs 4.
7. **Hands.** On-device detection and its JSON file. Needs 5.
8. **Microphone meter.** Needs only 1.
9. **Polish.** Presets, dim mode, long-run tests, README.

## 9. Full version is done when

- Opening the Mac app with the phone plugged in gives a working preview and controls.
- A desk clip appears once in the Photos album and plays correctly.
- Unplugging during recording loses no footage, and the clip imports after reconnecting.
- "Both" produces two playable files that line up after applying the saved offset.
- Screen recording still works with no phone connected.
- Generated test tones at 0, -6, -12 and -40 dBFS read within 1 dB on the level meter, and a 1 kHz tone peaks at 1 kHz on the spectrum. A single full-scale sample anywhere in a buffer turns on the clip light.
- Unit tests cover settings validation, connection states, import tracking and file checks. Camera behaviour is tested on the real phone.