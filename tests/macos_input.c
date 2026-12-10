#include <libcocoa/windows.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <windowhost/macos_input.h>

#define CHECK(expression) do { \
    if (!(expression)) { \
        fprintf(stderr, "line %d: %s\n", __LINE__, #expression); \
        exit(EXIT_FAILURE); \
    } \
} while (0)

typedef struct {
    int commands;
    wh_command last;
    bool extend;
} record;

static bool on_command(void *userdata, wh_command command, bool extend)
{
    record *seen = userdata;
    ++seen->commands;
    seen->last = command;
    seen->extend = extend;
    return true;
}

static void perform(void *view, const char *selector)
{
    ((BOOL (*)(void *, SEL, SEL, id))objc_msgSend)(view, sel_registerName("tryToPerform:with:"),
                                                  sel_registerName(selector), nil);
}

int main(void)
{
    CHECK(libcocoa_application_initialize());
    wh_context *context;
    CHECK(wh_context_create(&context) == WH_OK);
    wh_window *window;
    const wh_window_options options = {.title = "input", .width = 200, .height = 120};
    CHECK(wh_window_create(context, &options, &window) == WH_OK);

    record seen = {0};
    const wh_input_callbacks callbacks = {.command = on_command};
    wh_input *input;
    CHECK(wh_input_create(window, &callbacks, &seen, &input) == WH_OK);
    void *view = wh_macos_input_view(input);
    CHECK(view);

    perform(view, "moveUp:");
    CHECK(seen.commands == 1 && seen.last == WH_COMMAND_MOVE_UP && !seen.extend);
    perform(view, "moveWordLeftAndModifySelection:");
    CHECK(seen.commands == 2 && seen.last == WH_COMMAND_MOVE_WORD_LEFT && seen.extend);
    perform(view, "deleteForward:");
    CHECK(seen.commands == 3 && seen.last == WH_COMMAND_DELETE_FORWARD && !seen.extend);
    perform(view, "complete:");
    CHECK(seen.commands == 3);
    /* Edit menu actions reach the view itself. */
    ((void (*)(void *, SEL, id))objc_msgSend)(view, sel_registerName("paste:"), nil);
    CHECK(seen.commands == 4 && seen.last == WH_COMMAND_PASTE);
    ((void (*)(void *, SEL, id))objc_msgSend)(view, sel_registerName("redo:"), nil);
    CHECK(seen.commands == 5 && seen.last == WH_COMMAND_REDO);

    wh_input_destroy(input);
    CHECK(wh_window_destroy(window) == WH_OK);
    CHECK(wh_context_destroy(context) == WH_OK);
    return EXIT_SUCCESS;
}
