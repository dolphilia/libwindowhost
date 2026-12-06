#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <stdlib.h>
#include <windowhost/win32.h>

#define CHECK(condition) do { \
    if (!(condition)) { fprintf(stderr, "%d: %s\n", __LINE__, #condition); exit(1); } \
} while (0)

typedef struct {
    wh_window *parent, *panel;
    unsigned close_count, parent_closed_at, panel_closed_at, requests;
    bool allow_close;
} fixture;

static void handle(wh_window *window, const wh_event *event, void *opaque)
{
    fixture *f = opaque;
    if (event->kind == WH_CLOSE_REQUESTED) {
        ++f->requests;
        CHECK(wh_window_resolve_close(window, event->state.pending_close,
              f->allow_close ? WH_CLOSE_ACCEPT : WH_CLOSE_CANCEL) == WH_OK);
    } else if (event->kind == WH_CLOSED) {
        const unsigned position = ++f->close_count;
        if (window == f->panel) f->panel_closed_at = position;
        if (window == f->parent) f->parent_closed_at = position;
    }
}

static wh_state state(wh_window *window)
{
    wh_state result;
    CHECK(wh_window_get_state(window, &result) == WH_OK);
    return result;
}

int main(void)
{
    CHECK(SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2));
    CHECK(wh_win32_initialize() == WH_OK);
    wh_context *context;
    CHECK(wh_context_create(&context) == WH_OK);
    fixture test = {0};
    const wh_window_options parent_options = {"Window host Win32", 380, 280, NULL, handle, &test};
    CHECK(wh_window_create(context, &parent_options, &test.parent) == WH_OK);
    const wh_window_options panel_options = {"Owned panel", 260, 180, test.parent, handle, &test};
    CHECK(wh_window_create(context, &panel_options, &test.panel) == WH_OK);
    const HWND parent = wh_win32_window(test.parent), panel = wh_win32_window(test.panel);
    CHECK(parent && panel && GetWindow(panel, GW_OWNER) == parent);
    CHECK(wh_window_set_shown(test.panel, true) == WH_OK);
    CHECK(!state(test.panel).shown && !IsWindowVisible(panel));
    CHECK(wh_window_set_shown(test.parent, true) == WH_OK);
    CHECK(state(test.panel).shown && IsWindowVisible(panel));

    wh_metrics before, after;
    CHECK(wh_window_get_metrics(test.panel, &before) == WH_OK);
    CHECK(before.width >= 260 && before.width < 262 && before.height >= 180 && before.height < 182);
    CHECK(wh_window_set_content_size(test.panel, 310, 205) == WH_OK);
    CHECK(wh_window_get_metrics(test.panel, &after) == WH_OK);
    CHECK(after.width >= 310 && after.width < 312 && after.height >= 205 && after.height < 207);
    ShowWindow(parent, SW_MINIMIZE);
    CHECK(state(test.parent).minimized && !state(test.panel).shown && !IsWindowVisible(panel));
    ShowWindow(parent, SW_RESTORE);
    CHECK(!state(test.parent).minimized && state(test.panel).shown && IsWindowVisible(panel));

    SendMessageW(parent, WM_CLOSE, 0, 0);
    CHECK(test.requests == 1 && !state(test.parent).closed && IsWindow(parent) && IsWindow(panel));
    test.allow_close = true;
    SendMessageW(parent, WM_CLOSE, 0, 0);
    CHECK(test.requests == 2 && state(test.parent).closed && state(test.panel).closed);
    CHECK(!IsWindow(parent) && !IsWindow(panel));
    CHECK(test.panel_closed_at == 1 && test.parent_closed_at == 2);
    CHECK(wh_window_destroy(test.panel) == WH_OK && wh_window_destroy(test.parent) == WH_OK);
    CHECK(wh_context_destroy(context) == WH_OK);
    puts("Win32 owned panel, resize, minimize, restore, close cancellation and child-first close passed");
    return 0;
}
