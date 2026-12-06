#import <AppKit/AppKit.h>

#include "platform.h"
#include <math.h>
#include <windowhost/macos.h>

@interface WHWindowDelegate : NSObject <NSWindowDelegate>
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, assign) wh_window *model;
@end

@implementation WHWindowDelegate
- (BOOL)windowShouldClose:(NSWindow *)sender {
    wh_window_request_close(self.model, NULL);
    return NO;
}
- (void)windowDidResize:(NSNotification *)notification { wh_native_metrics_changed(self.model); }
- (void)windowDidChangeBackingProperties:(NSNotification *)notification { wh_native_metrics_changed(self.model); }
- (void)windowDidBecomeKey:(NSNotification *)notification { wh_native_focus_changed(self.model, true); }
- (void)windowDidResignKey:(NSNotification *)notification { wh_native_focus_changed(self.model, false); }
- (void)windowDidMiniaturize:(NSNotification *)notification { wh_native_minimized_changed(self.model, true); }
- (void)windowDidDeminiaturize:(NSNotification *)notification { wh_native_minimized_changed(self.model, false); }
@end

static NSWindow *window_for(void *native)
{
    return ((__bridge WHWindowDelegate *)native).window;
}

bool wh_platform_is_ui_thread(void) { return NSThread.isMainThread; }
bool wh_platform_ready(void) { return NSApp != nil; }

void *wh_platform_create(wh_window *model, const wh_window_options *options)
{
    NSString *title = [NSString stringWithUTF8String:options->title];
    if (!title) return NULL;
    const NSRect bounds = NSMakeRect(0, 0, options->width, options->height);
    const NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable;
    NSWindow *window;
    if (options->owner) {
        NSPanel *palette = [[NSPanel alloc] initWithContentRect:bounds styleMask:style
            backing:NSBackingStoreBuffered defer:NO];
        palette.floatingPanel = NO;
        palette.hidesOnDeactivate = NO;
        palette.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
        palette.excludedFromWindowsMenu = YES;
        window = palette;
    } else {
        window = [[NSWindow alloc] initWithContentRect:bounds styleMask:style | NSWindowStyleMaskMiniaturizable
            backing:NSBackingStoreBuffered defer:NO];
    }
    if (!window) return NULL;
    window.releasedWhenClosed = NO;
    window.restorable = NO;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    window.title = title;

    WHWindowDelegate *delegate = [WHWindowDelegate new];
    delegate.window = window;
    delegate.model = model;
    window.delegate = delegate;
    return (__bridge_retained void *)delegate;
}

void wh_platform_destroy(void *native)
{
    WHWindowDelegate *delegate = (__bridge_transfer WHWindowDelegate *)native;
    delegate.window = nil;
}

void wh_platform_close(void *native)
{
    WHWindowDelegate *delegate = (__bridge WHWindowDelegate *)native;
    NSWindow *window = delegate.window;
    delegate.model = NULL;
    window.delegate = nil;
    [window.parentWindow removeChildWindow:window];
    [window close];
}

void wh_platform_set_shown(void *native, void *owner, bool shown)
{
    NSWindow *window = window_for(native);
    if (shown) {
        NSWindow *parent = owner ? window_for(owner) : nil;
        if (parent && window.parentWindow != parent) [parent addChildWindow:window ordered:NSWindowAbove];
        [window orderFront:nil];
    } else {
        [window.parentWindow removeChildWindow:window];
        [window orderOut:nil];
    }
}

void wh_platform_request_focus(void *native) { [window_for(native) makeKeyAndOrderFront:nil]; }
void wh_platform_set_content_size(void *native, double width, double height)
{
    [window_for(native) setContentSize:NSMakeSize(width, height)];
}

static uint32_t pixel_extent(CGFloat value)
{
    const CGFloat rounded = ceil(value);
    if (rounded <= 0) return 0;
    return rounded >= UINT32_MAX ? UINT32_MAX : (uint32_t)rounded;
}

wh_metrics wh_platform_metrics(void *native)
{
    NSWindow *window = window_for(native);
    NSView *content = window.contentView;
    const NSRect bounds = content.bounds;
    const NSRect backing = [content convertRectToBacking:bounds];
    return (wh_metrics){NSWidth(bounds), NSHeight(bounds), pixel_extent(NSWidth(backing)),
        pixel_extent(NSHeight(backing)), window.backingScaleFactor};
}

NSWindow *wh_macos_window(const wh_window *window) { return window_for(wh_live_native(window)); }
NSView *wh_macos_content_view(const wh_window *window) { return wh_macos_window(window).contentView; }
