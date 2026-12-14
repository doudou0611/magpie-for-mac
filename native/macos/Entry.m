#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

extern void StartMagpieViews(void);

// The Go executable still owns NSApplication, its delegate and both windows.
// Register before Wails starts the event loop, including a tray-only start.
__attribute__((constructor)) static void InstallFrontend(void) {
    @autoreleasepool {
        [NSNotificationCenter.defaultCenter
            addObserverForName:NSApplicationDidFinishLaunchingNotification
            object:nil queue:nil usingBlock:^(NSNotification *note) {
                StartMagpieViews();
            }];
    }
}

// Same guarded WebKit switch as internal/gui/glide_darwin.go's tintPanel.
// Under-page colour alone only changes the rubber-band area on older Macs.
bool ClearPage(WKWebView *view) {
    @try {
        [view setValue:@NO forKey:@"drawsBackground"];
        return true;
    } @catch (NSException *exception) {
        return false;
    }
}
