#include "LGDDC.h"

#include <CoreGraphics/CoreGraphics.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <pthread.h>
#include <string.h>
#include <unistd.h>

// Apple silicon transport and DDC framing adapted from waydabber/m1ddc (MIT).
// See Sources/LGDDC/LICENSE. Only the LG speaker volume command is exposed here.
static const uint32_t lgVendor = 0x1e6d;
static const uint32_t lg34WP75CPProduct = 0x7784;

typedef CFTypeRef (*CreateServiceFunction)(CFAllocatorRef, io_service_t);
typedef IOReturn (*CopyEDIDFunction)(CFTypeRef, CFDataRef *);
typedef IOReturn (*ReadI2CFunction)(CFTypeRef, uint32_t, uint32_t, void *, uint32_t);
typedef IOReturn (*WriteI2CFunction)(CFTypeRef, uint32_t, uint32_t, void *, uint32_t);

static CreateServiceFunction createService;
static CopyEDIDFunction copyEDID;
static ReadI2CFunction readI2C;
static WriteI2CFunction writeI2C;
static pthread_once_t resolveOnce = PTHREAD_ONCE_INIT;

static void resolveFunctions(void) {
    createService = (CreateServiceFunction)dlsym(RTLD_DEFAULT, "IOAVServiceCreateWithService");
    copyEDID = (CopyEDIDFunction)dlsym(RTLD_DEFAULT, "IOAVServiceCopyEDID");
    readI2C = (ReadI2CFunction)dlsym(RTLD_DEFAULT, "IOAVServiceReadI2C");
    writeI2C = (WriteI2CFunction)dlsym(RTLD_DEFAULT, "IOAVServiceWriteI2C");
}

static CGDirectDisplayID findDisplay(bool *onlyExternal) {
#if defined(__arm64__)
    CGDirectDisplayID displays[32];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(32, displays, &count) != kCGErrorSuccess || count == 32) {
        return 0;
    }
    CGDirectDisplayID found = 0;
    unsigned externalCount = 0;
    for (uint32_t i = 0; i < count; ++i) {
        CGDirectDisplayID display = displays[i];
        if (CGDisplayIsBuiltin(display)) {
            continue;
        }
        ++externalCount;
        if (CGDisplayVendorNumber(display) == lgVendor && CGDisplayModelNumber(display) == lg34WP75CPProduct) {
            if (found) {
                return 0;
            }
            found = display;
        }
    }
    if (onlyExternal) {
        *onlyExternal = externalCount == 1;
    }
    return found;
#else
    (void)onlyExternal;
    return 0;
#endif
}

uint32_t BOESLGDisplayID(void) {
    return findDisplay(NULL);
}

typedef struct {
    CFTypeRef service;
    uint32_t address;
} Transport;

static bool propertyEquals(io_registry_entry_t entry, CFStringRef key, CFStringRef expected) {
    CFTypeRef property = IORegistryEntryCreateCFProperty(entry, key, kCFAllocatorDefault, 0);
    if (!property) {
        return false;
    }
    bool matches = CFEqual(property, expected);
    CFRelease(property);
    return matches;
}

static uint32_t chipAddress(io_registry_entry_t proxy) {
    io_registry_entry_t parent;
    if (IORegistryEntryGetParentEntry(proxy, kIOServicePlane, &parent) != KERN_SUCCESS) {
        return 0x37;
    }
    bool isMCDP29XX = propertyEquals(parent, CFSTR("EPICProviderClass"), CFSTR("AppleDCPMCDP29XX"));
    IOObjectRelease(parent);
    return isMCDP29XX ? 0xb7 : 0x37;
}

typedef enum { unknownMonitor, supportedMonitor, otherMonitor } MonitorIdentity;

static MonitorIdentity monitorIdentity(CFTypeRef service) {
    CFDataRef edid = NULL;
    MonitorIdentity identity = unknownMonitor;
    if (copyEDID && copyEDID(service, &edid) == kIOReturnSuccess && edid && CFDataGetLength(edid) >= 128) {
        const UInt8 *bytes = CFDataGetBytePtr(edid);
        static const UInt8 header[] = {0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0};
        UInt8 checksum = 0;
        for (size_t i = 0; i < 128; ++i) checksum += bytes[i];
        if (memcmp(bytes, header, sizeof(header)) == 0 && checksum == 0) {
            unsigned vendor = (bytes[8] << 8) | bytes[9];
            unsigned product = (bytes[11] << 8) | bytes[10];
            identity = vendor == lgVendor && product == lg34WP75CPProduct ? supportedMonitor : otherMonitor;
        }
    }
    if (edid) CFRelease(edid);
    return identity;
}

static Transport openTransport(CGDirectDisplayID display) {
    Transport transport = {0};
    bool onlyExternal = false;
    if (!display || findDisplay(&onlyExternal) != display) return transport;
    pthread_once(&resolveOnce, resolveFunctions);
    if (!createService || !writeI2C) return transport;
    io_iterator_t iterator;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) != KERN_SUCCESS) {
        return transport;
    }

    unsigned externalServices = 0;
    unsigned matched = 0;
    io_registry_entry_t entry;
    while ((entry = IOIteratorNext(iterator))) {
        if (!propertyEquals(entry, CFSTR("Location"), CFSTR("External"))) {
            IOObjectRelease(entry);
            continue;
        }
        ++externalServices;
        CFTypeRef service = createService(kCFAllocatorDefault, entry);
        if (service) {
            MonitorIdentity identity = monitorIdentity(service);
            if (identity == supportedMonitor) ++matched;
            // Some docks omit EDID. Use that service only for a one-to-one connection.
            if (identity == supportedMonitor || (identity == unknownMonitor && onlyExternal && externalServices == 1)) {
                if (transport.service) CFRelease(transport.service);
                transport = (Transport){ service, chipAddress(entry) };
            } else {
                CFRelease(service);
            }
        }
        IOObjectRelease(entry);
    }
    IOObjectRelease(iterator);
    if (transport.service && matched != 1 && !(matched == 0 && onlyExternal && externalServices == 1)) {
        CFRelease(transport.service);
        return (Transport){0};
    }
    return transport;
}

static int readVolume(Transport transport) {
    const uint32_t host = 0x51;
    uint8_t request[] = {0x82, 0x01, 0x62, 0x6e ^ 0x51 ^ 0x82 ^ 0x01 ^ 0x62};
    uint8_t reply[12] = {0};
    IOReturn status = kIOReturnUnsupported;
    if (readI2C && writeI2C(transport.service, transport.address, host, request, sizeof(request)) == kIOReturnSuccess) {
        usleep(65000);
        status = readI2C(transport.service, transport.address, host, reply, sizeof(reply));
    }
    if (status != kIOReturnSuccess || reply[0] != 0x6e || reply[1] != 0x88 ||
        reply[2] != 0x02 || reply[3] != 0x00 || reply[4] != 0x62) {
        return -1;
    }
    uint8_t checksum = 0x50;
    for (int i = 0; i < 10; ++i) {
        checksum ^= reply[i];
    }
    int maximum = reply[6] * 256 + reply[7];
    int volume = reply[8] * 256 + reply[9];
    return checksum == reply[10] && maximum == 100 && volume <= maximum ? volume : -1;
}

bool BOESLGProbeVolume(uint32_t display, int *level) {
    Transport transport = openTransport(display);
    if (level) *level = transport.service ? readVolume(transport) : -1;
    if (!transport.service) return false;
    CFRelease(transport.service);
    return true;
}

static bool writeControl(Transport transport, uint8_t control, uint8_t value) {
    const uint32_t host = 0x51;
    uint8_t packet[] = {0x84, 0x03, control, 0x00, value, 0x00};
    packet[5] = 0x6e ^ host ^ packet[0] ^ packet[1] ^ packet[2] ^ packet[3] ^ packet[4];

    // Send the same absolute value twice to match the verified HDMI transport.
    bool sent = false;
    for (int attempt = 0; attempt < 2; ++attempt) {
        usleep(10000);
        if (writeI2C(transport.service, transport.address, host, packet, sizeof(packet)) == kIOReturnSuccess) {
            sent = true;
        }
    }
    return sent;
}

bool BOESLGWriteVolume(uint32_t display, uint8_t level) {
    if (level > 100) {
        return false;
    }
    Transport transport = openTransport(display);
    if (!transport.service) {
        return false;
    }
    bool sent = writeControl(transport, 0x62, level);
    // This LG keeps hardware mute separate from its speaker volume.
    if (sent && level > 0) {
        sent = writeControl(transport, 0x8d, 2);
    }
    CFRelease(transport.service);
    return sent;
}
