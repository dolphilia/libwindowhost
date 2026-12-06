#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include "platform.h"
#include <windowhost/win32.h>

#include <limits.h>
#include <math.h>
#include <stdlib.h>

typedef struct {
    wh_window *model;
    HWND window;
    bool destroying;
} win_window;

static const wchar_t window_class[] = L"WindowHostNativeWindow";
static volatile LONG ui_thread;
static bool registered;

static LRESULT CALLBACK dispatch(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam)
{
    if (message == WM_NCCREATE) {
        const CREATESTRUCTW *create = (const CREATESTRUCTW *)lparam;
        win_window *win = create->lpCreateParams;
        win->window = hwnd;
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)win);
    }
    win_window *win = (win_window *)GetWindowLongPtrW(hwnd, GWLP_USERDATA);
    if (!win || !win->model) return DefWindowProcW(hwnd, message, wparam, lparam);

    switch (message) {
        case WM_CLOSE:
            wh_window_request_close(win->model, NULL);
            return 0;
        case WM_ACTIVATE:
            wh_native_focus_changed(win->model, LOWORD(wparam) != WA_INACTIVE);
            break;
        case WM_SIZE:
            wh_native_minimized_changed(win->model, wparam == SIZE_MINIMIZED);
            if (wparam != SIZE_MINIMIZED) wh_native_metrics_changed(win->model);
            break;
        case WM_DPICHANGED: {
            const RECT *frame = (const RECT *)lparam;
            SetWindowPos(hwnd, NULL, frame->left, frame->top, frame->right - frame->left,
                         frame->bottom - frame->top, SWP_NOACTIVATE | SWP_NOZORDER);
            wh_native_metrics_changed(win->model);
            return 0;
        }
        case WM_DESTROY:
            win->destroying = true;
            wh_native_closed(win->model);
            break;
    }
    return DefWindowProcW(hwnd, message, wparam, lparam);
}

wh_result wh_win32_initialize(void)
{
    const LONG thread = (LONG)GetCurrentThreadId();
    const LONG previous = InterlockedCompareExchange(&ui_thread, thread, 0);
    if (previous && previous != thread) return WH_WRONG_THREAD;
    if (registered) return WH_OK;
    const WNDCLASSW cls = {
        .lpfnWndProc = dispatch, .hInstance = GetModuleHandleW(NULL),
        .hCursor = LoadCursorW(NULL, MAKEINTRESOURCEW(32512)),
        .hbrBackground = (HBRUSH)(COLOR_WINDOW + 1), .lpszClassName = window_class,
    };
    registered = RegisterClassW(&cls) != 0;
    return registered ? WH_OK : WH_PLATFORM_ERROR;
}

bool wh_platform_is_ui_thread(void)
{
    const LONG thread = InterlockedCompareExchange(&ui_thread, 0, 0);
    return !thread || (DWORD)thread == GetCurrentThreadId();
}

bool wh_platform_ready(void) { return registered; }

static unsigned window_dpi(HWND hwnd)
{
    const unsigned dpi = hwnd ? GetDpiForWindow(hwnd) : GetDpiForSystem();
    return dpi ? dpi : USER_DEFAULT_SCREEN_DPI;
}

static bool frame_for_content(double width, double height, DWORD style, DWORD extended, unsigned dpi, RECT *frame)
{
    RECT border = {0};
    if (!AdjustWindowRectExForDpi(&border, style, FALSE, extended, dpi)) return false;
    const double x = ceil(width * dpi / 96.0) + border.right - border.left;
    const double y = ceil(height * dpi / 96.0) + border.bottom - border.top;
    if (x > INT_MAX || y > INT_MAX) return false;
    *frame = (RECT){0, 0, (LONG)x, (LONG)y};
    return true;
}

void *wh_platform_create(wh_window *model, const wh_window_options *options, void *platform_options)
{
    (void)platform_options;
    const DWORD style = options->owner ? (WS_POPUP | WS_CAPTION | WS_THICKFRAME | WS_SYSMENU) : WS_OVERLAPPEDWINDOW;
    const DWORD extended = options->owner ? WS_EX_TOOLWINDOW : 0;
    RECT frame;
    if (!frame_for_content(options->width, options->height, style, extended, window_dpi(NULL), &frame)) return NULL;
    const int chars = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, options->title, -1, NULL, 0);
    if (!chars || (size_t)chars > SIZE_MAX / sizeof(wchar_t)) return NULL;
    wchar_t *title = malloc((size_t)chars * sizeof(*title));
    win_window *win = calloc(1, sizeof(*win));
    if (!title || !win) {
        free(title);
        free(win);
        return NULL;
    }
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, options->title, -1, title, chars);
    win->model = model;
    const HWND owner = wh_win32_window(options->owner);
    RECT parent = {0};
    if (owner) GetWindowRect(owner, &parent);
    const HWND hwnd = CreateWindowExW(extended, window_class, title, style,
        owner ? parent.left + 24 : CW_USEDEFAULT, owner ? parent.top + 48 : CW_USEDEFAULT,
        frame.right, frame.bottom, owner,
        NULL, GetModuleHandleW(NULL), win);
    free(title);
    if (!hwnd) {
        free(win);
        return NULL;
    }
    return win;
}

void wh_platform_destroy(void *native) { free(native); }

void wh_platform_close(void *native)
{
    win_window *win = native;
    const HWND hwnd = win->window;
    win->model = NULL;
    win->window = NULL;
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
    if (!win->destroying) DestroyWindow(hwnd);
}

void wh_platform_set_shown(void *native, void *owner, bool shown)
{
    (void)owner;
    const win_window *win = native;
    ShowWindow(win->window, shown ? SW_SHOWNA : SW_HIDE);
}

void wh_platform_request_focus(void *native)
{
    const win_window *win = native;
    SetForegroundWindow(win->window);
}

void wh_platform_set_content_size(void *native, double width, double height)
{
    const HWND hwnd = ((win_window *)native)->window;
    RECT frame;
    if (frame_for_content(width, height, (DWORD)GetWindowLongPtrW(hwnd, GWL_STYLE),
            (DWORD)GetWindowLongPtrW(hwnd, GWL_EXSTYLE), window_dpi(hwnd), &frame))
        SetWindowPos(hwnd, NULL, 0, 0, frame.right, frame.bottom,
                     SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
}

wh_metrics wh_platform_metrics(void *native)
{
    const HWND hwnd = ((win_window *)native)->window;
    RECT client = {0};
    GetClientRect(hwnd, &client);
    const double scale = window_dpi(hwnd) / 96.0;
    return (wh_metrics){client.right / scale, client.bottom / scale,
                        (uint32_t)client.right, (uint32_t)client.bottom, scale};
}

void *wh_win32_window(const wh_window *window)
{
    const win_window *win = wh_live_native(window);
    return win ? win->window : NULL;
}
