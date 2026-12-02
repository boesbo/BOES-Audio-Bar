#ifndef BOES_LG_DDC_H
#define BOES_LG_DDC_H

#include <stdbool.h>
#include <stdint.h>

// Zero means the supported monitor is missing or there is more than one candidate.
uint32_t BOESLGDisplayID(void);
// Opens the volume control once. If requested, level is 0...100 or -1 for no readback.
bool BOESLGProbeVolume(uint32_t display, int *level);
// Nonzero speaker levels also release the monitor's separate hardware mute.
bool BOESLGWriteVolume(uint32_t display, uint8_t level);

#endif
