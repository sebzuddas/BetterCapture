# Desk Cam v2: measured photos of things on the mat

Put an object on the cutting mat, take a photo, name it, and get two things from it: a true-to-scale outline for CAD, and a labelled picture for a YOLO dataset.

v1 (`0003-desk-camera.md`) and v2 are built. The proposal for v3 is `0006-desk-camera-v3.md`. Later ideas are in `0004-desk-camera-roadmap.md`. Build nothing from there unless it is also listed here.

## The result

1. Turn on **Mat** in the Desk Camera section. The 9:16 frame centres on the mat, and follows if the mat gets moved.
2. Put an object on the mat and press **Photo**.
3. Check the suggested outline, and correct it if needed.
4. Pick or type a name, such as `scissors`. Move the object and repeat. The name stays selected.
5. Press **Export YOLO** for a folder that is ready to train with, or open a photo's outline in CAD at the right size.

## Setup

| Item | Value |
|---|---|
| Mat | "Cutting Mat 3022": about 30 x 22 cm outside, with a printed 28 x 19 cm grid |
| Markers | ArUco `DICT_4X4_50`, IDs 0 to 3, 30 mm black squares, one in each corner. Cut out by hand, so the 20 mm gap on the printed sheet doesn't apply |
| Phone | Main camera, 650 mm above the desk (from the roadmap, not measured again) |

Checked on 2026-12-27 with frames from the real phone:

- OpenCV found all four markers in an unzoomed 1080p frame.
- Where the mat's grid could be read clearly, it agreed with 30 mm markers to about 1%.
- At 2x zoom, one pixel is about 0.23 mm. The full 4K picture has the same detail.
- The phone streams full 3840x2160 at 30 fps, in H.265 at 20 Mbps and H.264 at 40 Mbps. Only tested for a few seconds.
- The M1 decodes that, crops it to 1920x1080 and encodes it again at 2.6 times real time.
- Finding the markers takes about 16 ms at half size, with OpenCV.

## Approach

v1's zoom is cropped on the phone, so moving it restarts the camera. In Mat mode the phone sends the whole 4K picture and the Mac does the cropping, so the frame can move freely.

```
Phone, 4K -> Mac -> find markers -> 9:16 frame -> live view
                                              |-> photo -> outline -> name -> dataset -> YOLO, DXF
                                              |-> video, encoded again
```

## Requirements

### Mat frame
- D1. Add a **Mat** button beside 2x. The two can't be on together. Main camera only, since the ultrawide can't film in 4K.
- D2. The frame is always exactly 9:16, and is never stretched to fit.
- D3. The buffer is the smallest gap between the mat's edge and the frame, 1.5 cm by default. The other sides get whatever 9:16 needs. Show the mat's box and the buffer in cm on the live view only, never in photos or videos.
- D4. The frame follows the mat. Ignore movements under 5 mm, so it doesn't jitter, and glide to the new place in about half a second.
- D5. Two visible markers are enough to follow. With fewer, such as when a hand covers them, hold the last position and say so.
- D6. If the frame would leave the camera's picture, stop at the edge and say which way to move the mat.
- D7. Measure every photo against the mat's printed grid, which works with objects on it. Fall back on the markers if too much of the grid is covered. Save where the markers turned out to be each time, so one that shifts is picked up by the next photo. There is no separate step for learning their positions: comparing the markers with each other barely shows a 2 mm shift (0.4 mm of error), so the app couldn't tell when to ask.

### Photos
- D8. **Photo** saves the 9:16 frame from the full 4K picture. It needs at least three visible markers, and waits up to 5 seconds until the mat looks the same in two pictures a second apart. Movement beside the mat doesn't matter.
- D9. Also save a flattened copy, as if seen from straight above, at a fixed scale of 5 pixels per mm.
- D10. Photos can be taken while Mat mode records, since both use the same 4K stream.

### Outlines and names
- D11. Suggest outlines with Vision's foreground mask, from the whole mat and again from the grid alone, since each finds things that the other misses. If an object is missed or only partly found, dragging a box around it runs Vision again on just that part. Dragging its points corrects it, and it can be drawn from scratch. This happens on the flattened picture, in a **Mat Photos** window that can also take photos. A photo with a single object starts with the last name and height.
- D12. Several objects per photo are allowed, inside the mat and not touching each other or a marker. Each has its own outline, name and height.
- D12a. Outlines include holes, such as the finger holes in scissors. DXF and `.scad` keep them. YOLO labels can't describe holes, so export only the outer edge and say so in the export.
- D13. Names come from a list that can be added to. A name keeps its number for good, because YOLO labels refer to it.
- D14. Height in mm is optional. Flattening is only true at mat level: from 650 mm up, the top of a 20 mm tall object looks about 3% too big. With a height, correct for that. For round things such as pens, use half the height, where they are widest. Without one, mark the measurements as "at mat level".
- D15. A photo of the empty mat can be saved without an outline, as a background example. It only counts as one if the user says so, since a photo with a hand or a missed object has no outlines either.

### Files
- D16. Keep everything in `BetterCapture_Dataset` in the output folder. The record is the master copy, and everything else except the photo can be made again from it:

```
photos/<id>.jpg      the 9:16 photo
flat/<id>.png        flattened, 5 pixels per mm
records/<id>.json    outline, name, measurements, camera
outlines/<id> <number> <name>.dxf    one object's outline in mm, for Onshape and others
outlines/<id> <number> <name>.scad   the same as an OpenSCAD polygon, as thick as the object's height
names.txt            one name per line. The line's position is its number
exports/             YOLO exports
```

- D17. Each record holds: marker corners, the photo-to-mat transform, whether the grid or the markers were used and how far they were off in mm, lens, and time (step 3). Then for each object: name, tags, notes, outline in photo pixels and in mm, length and width in mm, and height if given (step 4).
- D18. The flattened photo and its record must be enough to give an AI the object's real size with no other explanation. State the units and scale in the record.

### YOLO export
- D19. Make a new folder on each export, in the Ultralytics segmentation layout: `images/train`, `images/val`, `labels/train`, `labels/val` and `data.yaml`. Offer plain boxes too, made from the outlines.
- D20. Use the 9:16 photos rather than the flattened ones, because they match what a camera sees later.
- D21. Fill everything outside the mat with grey in exported images. Tools lying beside the mat would otherwise count as unlabelled examples.
- D22. Put 20% of each name's photos in `val`, rounded up, beginning with the second. The first export notes each photo's side in its record, so it never changes.
- D23. Leave out photos with an unnamed object or with no objects, and say how many.

### Video
- D24. Recording in Mat mode saves the 9:16 frame at 1080x1920 and follows the mat. It has to be encoded again on the Mac, with the codec, container and quality from the video settings. The 4K picture is never saved: the frame holds only about 1,150 x 2,050 of its pixels, so a larger file would show hardly more. Recording without Mat mode stays as in v1.
- D25. Files stay small. In Mat mode, 20 minutes take at most 0.9 GB, plus about 20 MB of sound:

| Quality | H.264 | H.265 |
|---|---|---|
| Low | 2 Mbps, 0.3 GB | 1.5 Mbps, 0.23 GB |
| Medium | 3 Mbps, 0.45 GB | 2 Mbps, 0.3 GB |
| High | 6 Mbps, 0.9 GB | 4 Mbps, 0.6 GB |


## Decisions

- **Finding markers in the app: AprilTag** (C, BSD 2-clause), approved on 2026-12-27. It supports `DICT_4X4_50` as `tagAruco4x4_50`. On a 4K photo it found all four markers in 16 ms with `quad_decimate=4`, with centres within about half a pixel of OpenCV's. Keep only IDs 0 to 3 with a high `decision_margin`: false finds scored 0 to 2, real markers 124 and up. Keep the detector easy to swap, so OpenCV can replace it if a real limit turns up.
- **Outside the app: OpenCV in Python**, for the trial, checking datasets and later training.
- **CAD:** Onshape and OpenSCAD. Both import DXF. OpenSCAD also gets a `.scad` file, so the outline can be edited or extruded straight away.
- **Outlines: Apple's Vision**, chosen after the trial. It needs no photo of the empty mat, and was cleaner than comparing with one, which picked up shadows and broke up along the printed lines.

## Trial results, 2026-12-27

Seven 4K photos, flattened with marker positions learned from the first one.

| Object | Real size | Measured | Outline |
|---|---|---|---|
| Calipers at 50 mm, middle | 50 mm | 50.7 mm, no height correction | - |
| Calipers at 50 mm, corner | 50 mm | 50.0 to 50.8 mm, one edge unclear | - |
| Scissors, width | 77 mm | 77.0 mm (78.2 without height) | Clean |
| Wire cutters, closed, width | 74.5 mm | 74.1 mm (76.0 without height) | Clean, but misses the small round holes |
| 2 capped pens, length | 149 mm (typical, not measured) | 149.9 and 150.2 mm | Clean |
| 2 clear pens, length | 144 to 145 mm (typical, not measured) | 144.2 and about 146 mm | One missed and one cut short, until boxed |

- Learning the marker positions from the grid (D7) is essential: using only the markers' size, the scale was up to 2.5% off near a corner.
- The lens bends the picture by 0.45 mm at most across the mat, so it needs no correction for a 1 mm target.
- The second clear pen touched a marker's paper, which blurred its end.
- Vision takes about 0.4 seconds, and 3.5 seconds the first time.

## Steps

Make each step work on the real phone before starting the next. Commit after each.

1. **(Done) Trial, outside the app.** About 10 photos: the empty mat, the calipers set to 50.00 mm in the middle and near two corners, then scissors, pens and wire cutters. Report the measuring error, whether the lens needs correcting, and how many outlines needed fixing with each method. **Stop here and decide whether to go on.**
2. **(Done) Mat frame.** The 9:16 frame in the live view, following the mat.
3. **(Done) Photo.** Photo, flattened copy and record.
4. **(Done) Outline and name.** Suggest, correct, name, and save the DXF and `.scad`. **Usable for CAD from here.**
5. **(Done) YOLO export.** Checked with Ultralytics 8.4.263: one round of training with outlines and one with boxes.
6. **(Done, long recording still to be tried) Video that follows the mat.** A 3-minute recording took 67 MB, dropped no frames and left the phone's temperature unchanged. **This completes v2.**

## Done when

- Pushing the mat 5 cm by accident brings it back to the centre within a second, without restarting the camera.
- Every photo and video is exactly 9:16.
- The calipers at 50 mm measure within 1 mm anywhere on the mat. Revise this target if step 1 shows otherwise.
- A DXF opens in Onshape, and a `.scad` file in OpenSCAD, at the right size.
- Ten photos of one object can be taken and named in under 3 minutes.
- An export loads in Ultralytics without errors, and its outlines sit on the objects when drawn back on the photos.
- A 20-minute Mat mode recording has the right duration and sound in time, and the phone doesn't overheat.
- Unit tests cover the frame, following, measuring, names and export. Existing tests still pass.

## Known limits

- Good for overall sizes and shapes, not for tight fits. Use the calipers for those.
- A model trained only on this mat will mostly work on this mat. Wider use needs other backgrounds and lighting.
- Not in v2: 3D, several angles, stop motion, recognising objects live, training a model, and the webcam.
