#import <AppKit/AppKit.h>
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
    wh_window *requested_window;
    uint64_t close_request;
    wh_window *closed[2];
    unsigned closed_count;
} Observations;

static void on_event(wh_window *window, const wh_event *event, void *userdata)
{
    Observations *observations = userdata;
    if (event->kind == WH_CLOSE_REQUESTED) {
        observations->requested_window = window;
        observations->close_request = event->state.pending_close;
    } else if (event->kind == WH_CLOSED) {
        CHECK(observations->closed_count < 2);
        CHECK(event->state.closed && event->state.pending_close == 0);
        CHECK(wh_macos_window(window) == nil && wh_macos_content_view(window) == nil);
        observations->closed[observations->closed_count++] = window;
    }
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        Observations events = {0};
        wh_context *context;
        wh_window *main_window, *panel;
        CHECK(wh_context_create(&context) == WH_OK);
        const wh_window_options main_options = {"AppKit consumer", 360, 240, NULL, on_event, &events};
        CHECK(wh_window_create(context, &main_options, &main_window) == WH_OK);
        const wh_window_options panel_options = {"Owned panel", 240, 160, main_window, on_event, &events};
        CHECK(wh_window_create(context, &panel_options, &panel) == WH_OK);

        NSView *host_view = [[NSView alloc] initWithFrame:NSMakeRect(10, 10, 100, 40)];
        {
            NSWindow *native_main = wh_macos_window(main_window);
            NSWindow *native_panel = wh_macos_window(panel);
            NSView *content = wh_macos_content_view(panel);
            CHECK(native_main && native_panel && content && content == native_panel.contentView);
            [content addSubview:host_view];
            CHECK(host_view.superview == content);

            // Exercise window ordering without covering other applications.
            native_main.alphaValue = 0;
            native_panel.alphaValue = 0;
            CHECK(wh_window_set_shown(panel, true) == WH_OK);
            CHECK(wh_window_set_shown(main_window, true) == WH_OK);
            CHECK(native_main.visible && native_panel.visible && native_panel.parentWindow == native_main);

            [native_main performClose:nil];
            wh_state state;
            CHECK(wh_window_get_state(main_window, &state) == WH_OK);
            CHECK(events.requested_window == main_window);
            CHECK(events.close_request != 0 && state.pending_close == events.close_request);
            CHECK(events.closed_count == 0 && host_view.superview == content);
            [host_view removeFromSuperview];
            CHECK(host_view.superview == nil);
        }

        CHECK(wh_window_resolve_close(main_window, events.close_request, WH_CLOSE_ACCEPT) == WH_OK);
        CHECK(events.closed_count == 2 && events.closed[0] == panel && events.closed[1] == main_window);
        CHECK(host_view.superview == nil);
        CHECK(wh_window_destroy(panel) == WH_OK);
        CHECK(wh_window_destroy(main_window) == WH_OK);
        CHECK(wh_context_destroy(context) == WH_OK);
    }
    return EXIT_SUCCESS;
}
