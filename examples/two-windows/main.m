#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <windowhost/macos.h>

@interface Demo : NSObject <NSApplicationDelegate>
- (void)handleWindow:(wh_window *)window event:(const wh_event *)event;
@end

static void handle_event(wh_window *window, const wh_event *event, void *userdata)
{
    [(__bridge Demo *)userdata handleWindow:window event:event];
}

static void set_content(NSWindow *window, NSArray<NSView *> *views)
{
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *content = window.contentView;
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:20],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:content.trailingAnchor constant:-20],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-20],
    ]];
}

static void set_metrics(NSTextField *label, wh_metrics metrics)
{
    label.stringValue = [NSString stringWithFormat:@"%.0f × %.0f pt   %.0f × %.0f px   %.2f×",
        metrics.width, metrics.height, (double)metrics.pixel_width, (double)metrics.pixel_height, metrics.scale];
}

@implementation Demo {
    wh_context *_context;
    wh_window *_mainWindow;
    wh_window *_panel;
    NSTextField *_input;
    NSTextField *_mainMetrics;
    NSTextField *_panelMetrics;
    NSTextField *_focus;
    NSTextField *_status;
    BOOL _ready;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    const wh_window_options mainOptions = {"Window Host Demo", 500, 340, NULL,
        handle_event, (__bridge void *)self};
    if (wh_context_create(&_context) != WH_OK || wh_window_create(_context, &mainOptions, &_mainWindow) != WH_OK) {
        fputs("Failed to create the main window\n", stderr);
        [NSApp terminate:nil];
        return;
    }
    const wh_window_options panelOptions = {"Owned Panel", 280, 150, _mainWindow,
        handle_event, (__bridge void *)self};
    if (wh_window_create(_context, &panelOptions, &_panel) != WH_OK) {
        fputs("Failed to create the owned panel\n", stderr);
        [NSApp terminate:nil];
        return;
    }

    NSMenu *menu = [NSMenu new];
    NSMenuItem *appItem = [NSMenuItem new];
    [menu addItem:appItem];
    appItem.submenu = [NSMenu new];
    NSMenuItem *quit = [appItem.submenu addItemWithTitle:@"Quit Window Host Demo"
        action:@selector(closeMain:) keyEquivalent:@"q"];
    quit.target = self;
    NSApp.mainMenu = menu;

    _input = [NSTextField textFieldWithString:@""];
    _input.placeholderString = @"Type here, then cancel a close request";
    [_input.widthAnchor constraintEqualToConstant:335].active = YES;
    _mainMetrics = [NSTextField labelWithString:@""];
    _panelMetrics = [NSTextField labelWithString:@""];
    _focus = [NSTextField labelWithString:@"Key window · none"];
    _status = [NSTextField labelWithString:@""];

    NSWindow *main = wh_macos_window(_mainWindow);
    NSWindow *panel = wh_macos_window(_panel);
    main.contentMinSize = NSMakeSize(410, 310);
    panel.contentMinSize = NSMakeSize(255, 120);
    set_content(main, @[
        _input, _mainMetrics, _focus,
        [NSButton buttonWithTitle:@"Show panel" target:self action:@selector(showPanel:)],
        [NSButton buttonWithTitle:@"Hide panel" target:self action:@selector(hidePanel:)],
        [NSButton buttonWithTitle:@"Focus panel" target:self action:@selector(focusPanel:)],
        [NSButton buttonWithTitle:@"Resize main window" target:self action:@selector(resizeMain:)],
        [NSButton buttonWithTitle:@"Request close" target:self action:@selector(closeMain:)],
        _status,
    ]);
    set_content(panel, @[
        _panelMetrics,
        [NSButton buttonWithTitle:@"Focus main window" target:self action:@selector(focusMain:)],
    ]);
    [main center];
    [panel setFrameTopLeftPoint:NSMakePoint(NSMaxX(main.frame) - 30, NSMaxY(main.frame) - 38)];
    [main makeFirstResponder:_input];
    [self updateMetrics];
    _ready = YES;
    wh_window_set_shown(_mainWindow, true);
    wh_window_set_shown(_panel, true);
    [NSApp activate];
    wh_window_request_focus(_mainWindow);
}

- (void)updateMetrics {
    wh_metrics metrics;
    if (wh_window_get_metrics(_mainWindow, &metrics) == WH_OK) set_metrics(_mainMetrics, metrics);
    if (wh_window_get_metrics(_panel, &metrics) == WH_OK) set_metrics(_panelMetrics, metrics);
}

- (void)showPanel:(id)sender { wh_window_set_shown(_panel, true); }
- (void)hidePanel:(id)sender { wh_window_set_shown(_panel, false); }
- (void)focusPanel:(id)sender {
    wh_window_set_shown(_panel, true);
    wh_window_request_focus(_panel);
}
- (void)focusMain:(id)sender { wh_window_request_focus(_mainWindow); }
- (void)closeMain:(id)sender { wh_window_request_close(_mainWindow, NULL); }
- (void)resizeMain:(id)sender {
    wh_metrics metrics;
    if (wh_window_get_metrics(_mainWindow, &metrics) != WH_OK) return;
    if (metrics.width < 580) wh_window_set_content_size(_mainWindow, 650, 415);
    else wh_window_set_content_size(_mainWindow, 500, 340);
}

- (void)confirmClose:(uint64_t)request {
    NSWindow *main = wh_macos_window(_mainWindow);
    wh_state state;
    if (!main || wh_window_get_state(_mainWindow, &state) != WH_OK || state.pending_close != request) return;
    NSResponder *first = main.firstResponder;
    __weak NSResponder *restore = first == _input.currentEditor ? _input : first;
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Close the main window?";
    alert.informativeText = @"The owned panel will also close.";
    [alert addButtonWithTitle:@"Keep Open"].keyEquivalent = @"\r";
    [alert addButtonWithTitle:@"Close"].keyEquivalent = @"";
    [alert beginSheetModalForWindow:main completionHandler:^(NSModalResponse response) {
        if (response == NSAlertSecondButtonReturn) {
            wh_window_resolve_close(self->_mainWindow, request, WH_CLOSE_ACCEPT);
        } else if (wh_window_resolve_close(self->_mainWindow, request, WH_CLOSE_CANCEL) == WH_OK) {
            NSResponder *target = restore;
            if (target) [main makeFirstResponder:target];
            self->_status.stringValue = @"Close canceled";
        }
    }];
}

- (void)handleWindow:(wh_window *)window event:(const wh_event *)event {
    if (!_ready) return;
    if (event->kind == WH_METRICS_CHANGED) {
        set_metrics(window == _mainWindow ? _mainMetrics : _panelMetrics, event->metrics);
    } else if (event->kind == WH_STATE_CHANGED) {
        wh_state mainState, panelState;
        wh_window_get_state(_mainWindow, &mainState);
        wh_window_get_state(_panel, &panelState);
        _focus.stringValue = mainState.focused ? @"Key window · main" :
            (panelState.focused ? @"Key window · panel" : @"Key window · none");
    } else if (event->kind == WH_CLOSE_REQUESTED) {
        const uint64_t request = event->state.pending_close;
        if (window == _mainWindow) {
            _status.stringValue = @"Close requested";
            dispatch_async(dispatch_get_main_queue(), ^{ [self confirmClose:request]; });
        } else {
            wh_window_resolve_close(window, request, WH_CLOSE_CANCEL);
            dispatch_async(dispatch_get_main_queue(), ^{ [self hidePanel:nil]; });
        }
    } else if (event->kind == WH_CLOSED && window == _mainWindow) {
        dispatch_async(dispatch_get_main_queue(), ^{ [NSApp terminate:nil]; });
    }
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    _ready = NO;
    if (_panel) wh_window_destroy(_panel);
    if (_mainWindow) wh_window_destroy(_mainWindow);
    if (_context) wh_context_destroy(_context);
    _panel = NULL;
    _mainWindow = NULL;
    _context = NULL;
}
@end

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) Demo *demo = [Demo new];
        NSApp.delegate = demo;
        [NSApp run];
    }
    return EXIT_SUCCESS;
}
