#include "include/CAprilTag.h"

#include <stdlib.h>
#include <string.h>

#include "apriltag.h"
#include "aruco/tagAruco4x4_50.h"

struct CAprilTagFinder {
    apriltag_family_t *family;
    apriltag_detector_t *detector;
};

CAprilTagFinder *CAprilTagFinderCreate(void) {
    CAprilTagFinder *finder = calloc(1, sizeof(CAprilTagFinder));
    finder->family = tagAruco4x4_50_create();
    finder->detector = apriltag_detector_create();
    // Read errors aren't corrected, since these markers differ too little from each other
    apriltag_detector_add_family_bits(finder->detector, finder->family, 0);
    // Finds the same markers as 2 at a fifth of the time, at 1080p with the phone 65 cm up
    finder->detector->quad_decimate = 4;
    return finder;
}

void CAprilTagFinderDestroy(CAprilTagFinder *finder) {
    apriltag_detector_destroy(finder->detector);
    tagAruco4x4_50_destroy(finder->family);
    free(finder);
}

int CAprilTagFinderFind(CAprilTagFinder *finder, const uint8_t *pixels, int width, int height, int bytesPerRow,
                        CAprilTagMarker *markers, int capacity) {
    image_u8_t image = { .width = width, .height = height, .stride = bytesPerRow, .buf = (uint8_t *)pixels };
    zarray_t *detections = apriltag_detector_detect(finder->detector, &image);

    int count = 0;
    for (int i = 0; i < zarray_size(detections) && count < capacity; i++) {
        apriltag_detection_t *detection;
        zarray_get(detections, i, &detection);
        markers[count].id = detection->id;
        markers[count].margin = detection->decision_margin;
        memcpy(markers[count].corners, detection->p, sizeof(detection->p));
        count++;
    }
    apriltag_detections_destroy(detections);
    return count;
}
