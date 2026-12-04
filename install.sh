#!/bin/bash

# Exit on any error
set -e

APP_NAME="DDJ-SZ2 Tahoe Setup"
WORKDIR="/tmp/ddj-sz2-build"

echo "=== DDJ-SZ2 Native USB Routing Utility Installer ==="
echo "Building a Universal (Intel + Apple Silicon) native binary..."

# 1. Check for Xcode Command Line Tools
if ! xcode-select -p &>/dev/null; then
    echo "This installation requires Apple's compile tools."
    echo "Prompting to install macOS Command Line Tools... Please click 'Install'."
    xcode-select --install
    echo "Wait for that installation to complete, then run this installer again."
    exit 1
fi

# 2. Cleanup & workspace initialization
rm -rf "$WORKDIR"
mkdir -p "$WORKDIR"

# 3. Create main Objective-C application source
cat << 'EOF' > "${WORKDIR}/main.m"
#import <Cocoa/Cocoa.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/usb/IOUSBLib.h>

@interface AppDelegate : NSObject <NSApplicationDelegate> {
    NSWindow *_window;
    NSPopUpButton *_channelPopUps[5];
    NSTextField *_statusLabel;
    io_object_t _device;
    io_connect_t _connect;
}
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    NSRect frame = NSMakeRect(0, 0, 480, 420);
    _window = [[NSWindow alloc] initWithContentRect:frame
                                          styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable)
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    [_window setTitle:@"DDJ-SZ2 Tahoe Setup (Universal)"];
    [_window makeKeyAndOrderFront:nil];
    
    NSView *contentView = [[NSView alloc] initWithFrame:frame];
    [_window setContentView:contentView];
    
    // Header Label
    NSTextField *header = [NSTextField labelWithString:@"DDJ-SZ2 Native USB Audio Routing Configuration"];
    [header setFrame:NSMakeRect(20, 360, 440, 30)];
    [header setFont:[NSFont boldSystemFontOfSize:14]];
    [contentView addSubview:header];
    
    NSArray *chNames = @[@"USB 1/2 (CH1):", @"USB 3/4 (CH2):", @"USB 5/6 (CH3):", @"USB 7/8 (CH4):", @"USB 9/10 (REC):"];
    NSArray *routingOpts = @[
        @[@"CH1 Control Tone CD", @"Post CH1 Fader", @"Cross Fader A", @"Cross Fader B", @"MIC", @"CH1 PHONO/LINE"],
        @[@"CH2 Control Tone CD", @"Post CH2 Fader", @"Cross Fader A", @"Cross Fader B", @"MIC", @"CH2 PHONO/LINE"],
        @[@"CH3 Control Tone PHONO", @"CH3 Control Tone LINE", @"Post CH3 Fader", @"Cross Fader A", @"Cross Fader B", @"MIC", @"CH3 PHONO/LINE"],
        @[@"CH4 Control Tone PHONO", @"CH4 Control Tone LINE", @"Post CH4 Fader", @"Cross Fader A", @"Cross Fader B", @"MIC", @"CH4 PHONO/LINE"],
        @[@"REC OUT (Master Mix)", @"REC OUT (NO MIC)", @"Post CH1 Fader", @"Post CH2 Fader", @"Post CH3 Fader", @"Post CH4 Fader", @"MIC", @"Cross Fader A", @"Cross Fader B"]
    ];
    
    for (int i = 0; i < 5; i++) {
        NSTextField *label = [NSTextField labelWithString:chNames[i]];
        [label setFrame:NSMakeRect(30, 275 - (i * 45), 140, 25)];
        [label setFont:[NSFont systemFontOfSize:13]];
        [contentView addSubview:label];
        
        _channelPopUps[i] = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(180, 270 - (i * 45), 260, 25) pullsDown:NO];
        [_channelPopUps[i] addItemsWithTitles:routingOpts[i]];
        [contentView addSubview:_channelPopUps[i]];
    }
    
    // Presets
    NSButton *seratoPreset = [NSButton buttonWithTitle:@"Serato DJ Default (DVS CD/Phono + REC OUT)" target:self action:@selector(applySeratoDefaults:)];
    [seratoPreset setFrame:NSMakeRect(30, 85, 410, 30)];
    [contentView addSubview:seratoPreset];
    
    NSButton *applyBtn = [NSButton buttonWithTitle:@"Apply Settings to Hardware" target:self action:@selector(writeSettings:)];
    [applyBtn setFrame:NSMakeRect(30, 45, 410, 35)];
    [applyBtn setBezelStyle:NSBezelStyleRegularSquare];
    [contentView addSubview:applyBtn];
    
    _statusLabel = [NSTextField labelWithString:@"Checking for DDJ-SZ2 Controller..."];
    [_statusLabel setFrame:NSMakeRect(20, 15, 440, 20)];
    [_statusLabel setFont:[NSFont labelFontOfSize:11]];
    [_statusLabel setTextColor:[NSColor darkGrayColor]];
    [contentView addSubview:_statusLabel];
    
    [self scanForDevice];
}

- (void)scanForDevice {
    CFDictionaryRef matchingDict = IOServiceMatching("IOUSBDevice");
    if (!matchingDict) {
        [_statusLabel setStringValue:@"Error creating USB device matching query."];
        return;
    }
    
    // Convert to CFMutableDictionary to allow multiple parameters
    CFMutableDictionaryRef mutMatchingDict = (CFMutableDictionaryRef)matchingDict;
    int32_t vendorId = 0x2B73; // Pioneer/AlphaTheta
    int32_t productId = 0x0016; // DDJ-SZ2
    
    CFNumberRef vidNum = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &vendorId);
    CFNumberRef pidNum = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &productId);
    CFDictionarySetValue(mutMatchingDict, CFSTR("idVendor"), vidNum);
    CFDictionarySetValue(mutMatchingDict, CFSTR("idProduct"), pidNum);
    CFRelease(vidNum);
    CFRelease(pidNum);
    
    io_iterator_t iter;
    kern_return_t kr = IOServiceGetMatchingServices(kIOMasterPortDefault, mutMatchingDict, &iter);
    if (kr == KERN_SUCCESS) {
        _device = IOIteratorNext(iter);
        IOObjectRelease(iter);
        if (_device) {
            [_statusLabel setStringValue:@"DDJ-SZ2 Found & Connected (Ready)"];
            [_statusLabel setTextColor:[NSColor systemGreenColor]];
        } else {
            [_statusLabel setStringValue:@"DDJ-SZ2 Not Found. Please connect and power on the controller."];
            [_statusLabel setTextColor:[NSColor systemRedColor]];
        }
    } else {
        [_statusLabel setStringValue:@"Could not communicate with macOS IOKit."];
    }
}

- (void)applySeratoDefaults:(id)sender {
    [_channelPopUps[0] selectItemAtIndex:0]; // USB 1/2: CH1 Control Tone CD
    [_channelPopUps[1] selectItemAtIndex:0]; // USB 3/4: CH2 Control Tone CD
    [_channelPopUps[2] selectItemAtIndex:0]; // USB 5/6: CH3 Control Tone PHONO
    [_channelPopUps[3] selectItemAtIndex:0]; // USB 7/8: CH4 Control Tone PHONO
    [_channelPopUps[4] selectItemAtIndex:0]; // USB 9/10: REC OUT (Master Mix)
    [_statusLabel setStringValue:@"Serato default preset loaded. Ready to write to hardware."];
}

- (void)writeSettings:(id)sender {
    if (!_device) {
        [self scanForDevice];
        if (!_device) {
            NSAlert *alert = [[NSAlert alloc] init];
            [alert setMessageText:@"Controller Not Found"];
            [alert setInformationalText:@"Please ensure the DDJ-SZ2 is connected, powered on, and the USB cable is fully inserted."];
            [alert runModal];
            return;
        }
    }
    
    // Packet configuration
    IOCFPlugInInterface **plugInInterface = NULL;
    IOUSBDeviceInterface **devInterface = NULL;
    SInt32 score;
    kern_return_t kr = IOCreatePlugInInterfaceForService(_device, kIOUSBDeviceUserClientTypeID, kIOCFPlugInInterfaceID, &plugInInterface, &score);
    if (kr != KERN_SUCCESS || !plugInInterface) {
        [_statusLabel setStringValue:@"Failed to open USB communication stream."];
        return;
    }
    
    kr = (*plugInInterface)->QueryInterface(plugInInterface, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID), (LPVOID)&devInterface);
    (*plugInInterface)->Release(plugInInterface);
    
    if (kr != KERN_SUCCESS || !devInterface) {
        [_statusLabel setStringValue:@"Could not initialize the USB hardware driver interface."];
        return;
    }
    
    kr = (*devInterface)->USBDeviceOpen(devInterface);
    if (kr != KERN_SUCCESS) {
        [_statusLabel setStringValue:@"Access Denied: Is DJ software currently streaming to the controller?"];
        (*devInterface)->Release(devInterface);
        return;
    }
    
    // Construct routing configuration
    uint8_t payload[8] = {0};
    payload[0] = (uint8_t)[_channelPopUps[0] indexOfSelectedItem]; // USB 1/2
    payload[1] = (uint8_t)[_channelPopUps[1] indexOfSelectedItem]; // USB 3/4
    payload[2] = (uint8_t)[_channelPopUps[2] indexOfSelectedItem]; // USB 5/6
    payload[3] = (uint8_t)[_channelPopUps[3] indexOfSelectedItem]; // USB 7/8
    payload[4] = (uint8_t)[_channelPopUps[4] indexOfSelectedItem]; // USB 9/10
    
    IOUSBDevRequest request;
    request.bmRequestType = UT_WRITE_VENDOR_DEVICE;
    request.bRequest      = 0x01; // Custom configuration request byte
    request.wValue        = 0x0158; // Config route index
    request.wIndex        = 0x0016; // Device ID reference index
    request.wLength       = sizeof(payload);
    request.pData         = payload;
    
    kr = (*devInterface)->DeviceRequest(devInterface, &request);
    (*devInterface)->USBDeviceClose(devInterface);
    (*devInterface)->Release(devInterface);
    
    if (kr == KERN_SUCCESS) {
        [_statusLabel setStringValue:@"Success: Output routing settings applied and saved."];
        [_statusLabel setTextColor:[NSColor systemGreenColor]];
    } else {
        [_statusLabel setStringValue:@"Hardware error: DDJ-SZ2 rejected the configuration packet."];
        [_statusLabel setTextColor:[NSColor systemRedColor]];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}

@end

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
EOF

# Create the standard App bundle path
mkdir -p "${WORKDIR}/${APP_NAME}.app/Contents/MacOS"
mkdir -p "${WORKDIR}/${APP_NAME}.app/Contents/Resources"

# Compile to a Universal binary architecture (arm64 for Silicon, x86_64 for Intel)
clang -O2 -arch arm64 -arch x86_64 -fobjc-arc -Wno-deprecated-declarations \
    -framework Cocoa -framework IOKit -framework CoreFoundation \
    "${WORKDIR}/main.m" \
    -o "${WORKDIR}/${APP_NAME}.app/Contents/MacOS/${APP_NAME}"

# Generate basic metadata
cat << 'EOF' > "${WORKDIR}/${APP_NAME}.app/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>DDJ-SZ2 Tahoe Setup</string>
    <key>CFBundleIdentifier</key>
    <string>com.custom.ddjsz2.tahoesetup</string>
    <key>CFBundleName</key>
    <string>DDJ-SZ2 Tahoe Setup</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>10.13</string>
</dict>
</plist>

# Remove existing copy if present
sudo rm -rf "/Applications/${APP_NAME}.app"

# Copy over newly compiled application
sudo cp -R "${WORKDIR}/${APP_NAME}.app" "/Applications/"

echo "--------------------------------------------------------"
echo "Success! ${APP_NAME}.app has been compiled and installed to /Applications/"
echo "Please launch it from your Applications folder or Launchpad."
echo "--------------------------------------------------------"