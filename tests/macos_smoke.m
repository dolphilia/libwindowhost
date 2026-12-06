#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <windowhost/macos.h>

#define CHECK(expression) do { \
    if (!(expression)) { \
        fprintf(stderr, "line %d: %s\n", __LINE__, #expression); \
        exit(EXIT_FAILURE); \
    } \
} while (0)

typedef struct {
    uint64_t request;
    unsigned close_requests, resizes, closed;
} Observations;

@interface SmokeChildDelegate : NSObject <NSWindowDelegate>
@end

@implementation SmokeChildDelegate
@end

static void on_event(wh_window *window, const wh_event *event, void *userdata)
{
    Observations *observations = userdata;
    if (event->kind == WH_CLOSE_REQUESTED) {
        ++observations->close_requests;
        observations->request = event->state.pending_close;
    } else if (event->kind == WH_METRICS_CHANGED) {
        ++observations->resizes;
    } else if (event->kind == WH_CLOSED) {
        ++observations->closed;
        CHECK(wh_macos_window(window) == nil);
        CHECK(wh_macos_content_view(window) == nil);
    }
}

static void check_existing_parent(wh_context *context)
{
    NSWindow *parent = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 160, 320, 240)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    parent.releasedWhenClosed = NO;
    parent.alphaValue = 0;
    [parent orderFront:nil];

    Observations events = {0};
    wh_window *palette = NULL;
    const wh_window_options options = {"Existing parent palette", 180, 55, NULL, on_event, &events};
    CHECK(wh_macos_palette_create(context, nil, &options, &palette) == WH_INVALID_ARGUMENT);
    CHECK(wh_macos_palette_create(context, parent, &options, &palette) == WH_OK);
    NSWindow *native_palette = wh_macos_window(palette);
    native_palette.alphaValue = 0;
    CHECK(native_palette.styleMask == NSWindowStyleMaskBorderless && native_palette.canBecomeKeyWindow);
    CHECK(wh_macos_set_content_origin(palette, 200, 240) == WH_OK);
    CHECK(NSEqualPoints(native_palette.frame.origin, NSMakePoint(200, 240)));
    CHECK(wh_window_set_shown(palette, true) == WH_OK && native_palette.parentWindow == parent);

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center postNotificationName:NSWindowDidMiniaturizeNotification object:parent];
    wh_state state;
    CHECK(wh_window_get_state(palette, &state) == WH_OK && !state.shown);
    CHECK(!native_palette.visible && native_palette.parentWindow == nil);
    [center postNotificationName:NSWindowDidDeminiaturizeNotification object:parent];
    CHECK(wh_window_get_state(palette, &state) == WH_OK && state.shown);
    CHECK(native_palette.visible && native_palette.parentWindow == parent);
    CHECK(NSEqualPoints(native_palette.frame.origin, NSMakePoint(200, 240)));

    NSWindow *child = [[NSWindow alloc] initWithContentRect:NSMakeRect(120, 240, 160, 110)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    child.releasedWhenClosed = NO;
    child.alphaValue = 0;
    __attribute__((objc_precise_lifetime)) SmokeChildDelegate *delegate = [SmokeChildDelegate new];
    child.delegate = delegate;
    NSView *content = child.contentView;
    Observations child_events = {0};
    wh_window *attached = NULL;
    const wh_window_options child_options = {"Attached child", 160, 110, NULL, on_event, &child_events};
    CHECK(wh_macos_attach_child(context, parent, child, &child_options, &attached) == WH_OK);
    CHECK(wh_macos_window(attached) == child && wh_macos_content_view(attached) == content);
    CHECK(wh_window_set_shown(attached, true) == WH_OK && child.parentWindow == parent);
    CHECK(child.delegate == delegate);
    [child close];
    CHECK(child_events.closed == 1 && wh_macos_window(attached) == nil && child.delegate == delegate);
    CHECK(!child.visible && child.parentWindow == nil);
    CHECK(wh_window_destroy(attached) == WH_OK);
    CHECK(parent.visible);

    [parent close];
    CHECK(events.closed == 1 && events.close_requests == 0);
    CHECK(wh_macos_window(palette) == nil && native_palette.parentWindow == nil);
    CHECK(wh_macos_set_content_origin(palette, 240, 260) == WH_INVALID_STATE);
    CHECK(wh_window_destroy(palette) == WH_OK);
    puts("Existing AppKit parent: ordering, position, visibility and closing passed");
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        wh_context *context;
        wh_window *main_window, *panel, *automatic;
        Observations main_events = {0}, panel_events = {0};
        CHECK(wh_context_create(&context) == WH_OK);
        const wh_window_options main_options = {"Host", 420, 260, NULL, on_event, &main_events};
        CHECK(wh_window_create(context, &main_options, &main_window) == WH_OK);
        const wh_window_options panel_options = {"Panel", 240, 160, main_window, on_event, &panel_events};
        const wh_window_options automatic_options = {"Automatic", 240, 160, main_window, NULL, NULL};
        CHECK(wh_window_create(context, &panel_options, &panel) == WH_OK);
        CHECK(wh_window_create(context, &automatic_options, &automatic) == WH_OK);

        NSWindow *native = wh_macos_window(main_window);
        id<NSWindowDelegate> delegate = native.delegate;
        NSWindow *native_panel = wh_macos_window(panel);
        CHECK(native && wh_macos_content_view(main_window) == native.contentView);
        CHECK([native_panel isKindOfClass:NSPanel.class]);
        CHECK(!native.visible && !native_panel.visible);
        // Exercise native ordering without covering other applications or requesting key status.
        native.alphaValue = 0;
        native_panel.alphaValue = 0;
        CHECK(wh_window_set_shown(panel, true) == WH_OK && native_panel.parentWindow == nil);
        CHECK(wh_window_set_shown(main_window, true) == WH_OK);
        CHECK(native.visible && native_panel.visible && native_panel.parentWindow == native);
        CHECK(wh_window_set_shown(main_window, false) == WH_OK);
        CHECK(!native.visible && !native_panel.visible && native_panel.parentWindow == nil);
        CHECK(wh_window_set_shown(main_window, true) == WH_OK && native_panel.parentWindow == native);
        CHECK(wh_window_set_shown(main_window, false) == WH_OK && native_panel.parentWindow == nil);
        CHECK(wh_window_set_content_size(main_window, 560, 320) == WH_OK);
        wh_metrics metrics;
        CHECK(wh_window_get_metrics(main_window, &metrics) == WH_OK);
        CHECK(metrics.width == 560 && metrics.height == 320 && metrics.scale > 0);
        CHECK(metrics.pixel_width == (uint32_t)ceil(560 * metrics.scale));
        CHECK(metrics.pixel_height == (uint32_t)ceil(320 * metrics.scale));
        CHECK(main_events.resizes > 0);
        printf("AppKit metrics: %.0f x %.0f pt, %u x %u px, %.1fx\n",
               metrics.width, metrics.height, metrics.pixel_width, metrics.pixel_height, metrics.scale);

        [wh_macos_window(automatic) performClose:nil];
        CHECK(wh_macos_window(automatic) == nil);
        CHECK(wh_window_destroy(automatic) == WH_OK);

        CHECK(wh_window_set_shown(main_window, true) == WH_OK && native_panel.parentWindow == native);
        [native performClose:nil];
        const uint64_t first = main_events.request;
        CHECK(first != 0 && main_events.close_requests == 1);
        [native performClose:nil];
        CHECK(main_events.close_requests == 1);
        CHECK(wh_window_resolve_close(main_window, first, WH_CLOSE_CANCEL) == WH_OK);
        CHECK(wh_macos_window(main_window) == native && wh_macos_window(panel) != nil);
        [native performClose:nil];
        CHECK(main_events.close_requests == 2 && main_events.request != first);
        CHECK(wh_window_resolve_close(main_window, main_events.request, WH_CLOSE_ACCEPT) == WH_OK);
        CHECK(main_events.closed == 1 && panel_events.closed == 1);
        CHECK(native.delegate == nil && native_panel.delegate == nil);
        CHECK(!native.visible && !native_panel.visible && native_panel.parentWindow == nil);
        CHECK(wh_window_destroy(panel) == WH_OK);
        CHECK(wh_window_destroy(main_window) == WH_OK);
        check_existing_parent(context);
        CHECK(wh_context_destroy(context) == WH_OK);
        // A retained delegate may still receive a late notification without a live C handle.
        [delegate windowDidResize:[NSNotification notificationWithName:NSWindowDidResizeNotification object:native]];
        CHECK(![delegate windowShouldClose:native] && main_events.close_requests == 2);
        puts("AppKit window ordering, close delegation and owned window lifetime passed");
    }
    return 0;
}
