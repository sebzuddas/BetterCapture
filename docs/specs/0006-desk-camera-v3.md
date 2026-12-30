# Desk Cam v3: ideas to pick from

**Draft, on hold. v2 is working well, so nothing here is being built yet. Each item stands alone and can be picked up in any order.**

v2 (`0005-desk-camera-v2.md`) measures objects from above. Everything here must work with the phone where it is now: fixed, looking straight down from about 65 cm. Later ideas, including the iPhone, are in `0004-desk-camera-roadmap.md`.

## Suggested order

1. **Stop motion** (G9-G11).
2. **Copy for AI** (E8, E9).
3. **Known objects** (E6, E7). Small, and most useful once many photos have been taken.
4. **3D from outlines** (S1-S6). Starts with a trial. First try making something real, such as a holder for the wire cutters, from the flat outline v2 already saves. That shows whether 3D is needed.

## Requirements

### Stop motion
- G9. In Mat mode, a key takes each frame. Show the previous frame faintly over the live picture.
- G10. Delete the last frame, and choose 6, 12 or 24 frames per second.
- G11. Save one video of 1080x1920, with the codec and quality from the Video settings.

### Copy for AI
- E8. Put the flattened picture and a short text on the clipboard: each object's name, length, width, height, holes and scale, and what is uncertain.
- E9. Draw the outline and the main sizes on the picture, as an option.

### Known objects
A saved list of names and heights. It doesn't recognise anything, needs no training, and does nothing while recording.

- E6. Remember height and roundness for each name, and fill them in. A change can be applied to all photos of that name.
- E7. List each name with its number of photos, and say which ones need more.

### 3D from outlines
The object is photographed resting on different sides, and the outlines are combined into one solid.

- S1. Start with three views: top, side and end. Say which side to put down next.
- S2. The object is rolled onto another side, not spun flat on the mat, because spinning shows the same outline again.
- S3. No hands in the picture. Put the object down and let go, and the app takes the photo once it is still.
- S4. Line up the views, and use the side view for the height, so no calipers are needed.
- S5. Save a solid in millimetres for OpenSCAD and Onshape.
- S6. Later: more views at in-between angles, for rounder shapes. The app must know each angle, for example from a small holder with a marker on it.

Not tested yet. The trial is 2-3 objects of known size, outside the app. Go on if they are within 2 mm.

## Limits

- Outlines never show hollows, or curves that no view sees from the side.
- For 3D, an object has to stay put on each side it is photographed on.
- Never train models on this Mac.

## Done when

- A 100-frame stop motion saves as one video, with no jumps in the framing.
- Text and picture from Copy for AI paste into a chat, with sizes that match the app.
- A name used before fills in its height.
- If 3D goes ahead: three objects are each within 2 mm of the calipers in every direction, and open at the right size in OpenSCAD and Onshape.

## Not in v3

- Guided 3D capture with Object Capture. It needs the phone tilted and closer, so it moved to the roadmap.
- The iPhone (N13), the webcam (N10), live recognition (N11), and the ideas under "Bigger datasets" in the roadmap.
