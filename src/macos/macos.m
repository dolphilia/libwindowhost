#import <AppKit/AppKit.h>

#include "platform.h"
#include <math.h>
#include <windowhost/macos.h>

@interface WHBorderlessPalette : NSWindow
@end

@implementation WHBorderlessPalette
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface WHWindowDelegate : NSObject <NSWindowDelegate>
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, assign) wh_window *model;
@property(nonatomic, weak) NSWindow *parent;
@property(nonatomic, copy) NSArray *observers;
@property(nonatomic) BOOL hostDelegate;
@property(nonatomic) BOOL closingFromAppKit;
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

typedef struct {
    NSWindow *__unsafe_unretained parent;
    NSWindow *__unsafe_unretained child;
} WHMacOptions;

void *wh_platform_create(wh_window *model, const wh_window_options *options, void *platform_options)
{
    NSString *title = [NSString stringWithUTF8String:options->title];
    if (!title) return NULL;
    const NSRect bounds = NSMakeRect(0, 0, options->width, options->height);
    const NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable;
    const WHMacOptions *mac = platform_options;
    NSWindow *parent = mac ? mac->parent : nil;
    NSWindow *child = mac ? mac->child : nil;
    NSWindow *window;
    if (child) {
        window = child;
    } else if (parent) {
        window = [[WHBorderlessPalette alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless
            backing:NSBackingStoreBuffered defer:NO];
        window.level = NSFloatingWindowLevel;
        window.hasShadow = NO;
        window.colorSpace = NSColorSpace.sRGBColorSpace;
        window.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
        window.excludedFromWindowsMenu = YES;
    } else if (options->owner) {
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
    if (!child) {
        window.releasedWhenClosed = NO;
        window.restorable = NO;
        window.tabbingMode = NSWindowTabbingModeDisallowed;
        window.title = title;
    }

    WHWindowDelegate *delegate = [WHWindowDelegate new];
    delegate.window = window;
    delegate.model = model;
    delegate.hostDelegate = child != nil;
    if (!child) window.delegate = delegate;
    if (parent) {
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        __weak WHWindowDelegate *weak_delegate = delegate;
        delegate.parent = parent;
        delegate.observers = @[
            [center addObserverForName:NSWindowDidMiniaturizeNotification object:parent queue:nil
                usingBlock:^(NSNotification *note) {
                    (void)note;
                    wh_native_parent_minimized_changed(weak_delegate.model, true);
                }],
            [center addObserverForName:NSWindowDidDeminiaturizeNotification object:parent queue:nil
                usingBlock:^(NSNotification *note) {
                    (void)note;
                    wh_native_parent_minimized_changed(weak_delegate.model, false);
                }],
            [center addObserverForName:NSWindowWillCloseNotification object:parent queue:nil
                usingBlock:^(NSNotification *note) {
                    (void)note;
                    wh_native_closed(weak_delegate.model);
                }]
        ];
        if (child) {
            delegate.observers = [delegate.observers arrayByAddingObjectsFromArray:@[
                [center addObserverForName:NSWindowDidResizeNotification object:child queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        wh_native_metrics_changed(weak_delegate.model);
                    }],
                [center addObserverForName:NSWindowDidChangeBackingPropertiesNotification object:child queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        wh_native_metrics_changed(weak_delegate.model);
                    }],
                [center addObserverForName:NSWindowDidBecomeKeyNotification object:child queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        wh_native_focus_changed(weak_delegate.model, true);
                    }],
                [center addObserverForName:NSWindowDidResignKeyNotification object:child queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        wh_native_focus_changed(weak_delegate.model, false);
                    }],
                [center addObserverForName:NSWindowWillCloseNotification object:child queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        WHWindowDelegate *active = weak_delegate;
                        active.closingFromAppKit = YES;
                        wh_native_closed(active.model);
                    }]
            ]];
        }
    }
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
    for (id observer in delegate.observers)
        [NSNotificationCenter.defaultCenter removeObserver:observer];
    delegate.observers = nil;
    delegate.model = NULL;
    if (!delegate.hostDelegate) window.delegate = nil;
    [window.parentWindow removeChildWindow:window];
    if (!delegate.closingFromAppKit) [window close];
}

void wh_platform_set_shown(void *native, void *owner, bool shown)
{
    NSWindow *window = window_for(native);
    if (shown) {
        NSWindow *parent = owner ? window_for(owner) : ((__bridge WHWindowDelegate *)native).parent;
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

wh_result wh_macos_palette_create(wh_context *context, NSWindow *parent,
                                  const wh_window_options *options, wh_window **out)
{
    if (!parent || !options || options->owner) {
        if (out) *out = NULL;
        return WH_INVALID_ARGUMENT;
    }
    WHMacOptions mac = {.parent = parent};
    const wh_result result = wh_window_create_platform(context, options, &mac, out);
    if (result == WH_OK)
        wh_native_parent_minimized_changed(*out, parent.miniaturized);
    return result;
}

wh_result wh_macos_attach_child(wh_context *context, NSWindow *parent, NSWindow *child,
                                const wh_window_options *options, wh_window **out)
{
    if (out) *out = NULL;
    if (!NSThread.isMainThread) return WH_WRONG_THREAD;
    if (!parent || !child || parent == child || child.visible || child.parentWindow ||
        child.releasedWhenClosed || !options || options->owner)
        return WH_INVALID_ARGUMENT;
    WHMacOptions mac = {.parent = parent, .child = child};
    const wh_result result = wh_window_create_platform(context, options, &mac, out);
    if (result == WH_OK)
        wh_native_parent_minimized_changed(*out, parent.miniaturized);
    return result;
}

wh_result wh_macos_set_content_origin(wh_window *window, double x, double y)
{
    if (!isfinite(x) || !isfinite(y)) return WH_INVALID_ARGUMENT;
    void *native = NULL;
    const wh_result result = wh_native_for_mutation(window, &native);
    if (result != WH_OK) return result;
    NSWindow *placed = window_for(native);
    NSRect content = [placed contentRectForFrameRect:placed.frame];
    content.origin = NSMakePoint(x, y);
    [placed setFrameOrigin:[placed frameRectForContentRect:content].origin];
    return WH_OK;
}
