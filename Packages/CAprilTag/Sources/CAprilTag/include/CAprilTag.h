#ifndef CAPRILTAG_H
#define CAPRILTAG_H

#include <stdint.h>

/// A marker of the DICT_4X4_50 dictionary
typedef struct {
    int id;
    /// How clearly it was read. Real markers score far higher than false finds
    float margin;
    /// The black square's corners as x and y pairs, in pixels
    double corners[8];
} CAprilTagMarker;

typedef struct CAprilTagFinder CAprilTagFinder;

CAprilTagFinder *CAprilTagFinderCreate(void);
void CAprilTagFinderDestroy(CAprilTagFinder *finder);

/// Finds markers in a grayscale picture, which is only read. Not safe to call from two threads at once.
/// - Returns: How many markers were written to `markers`, at most `capacity`
int CAprilTagFinderFind(CAprilTagFinder *finder, const uint8_t *pixels, int width, int height, int bytesPerRow,
                        CAprilTagMarker *markers, int capacity);

#endif
