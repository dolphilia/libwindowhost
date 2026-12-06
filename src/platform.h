#ifndef WINDOWHOST_PLATFORM_H
#define WINDOWHOST_PLATFORM_H

#include <windowhost/windowhost.h>

bool wh_platform_is_ui_thread(void);
bool wh_platform_ready(void);
void *wh_platform_create(wh_window *window, const wh_window_options *options);
void wh_platform_destroy(void *native);
/* Disconnect native callbacks before the model can be freed by destroy. */
void wh_platform_close(void *native);
void wh_platform_set_shown(void *native, void *owner, bool shown);
void wh_platform_request_focus(void *native);
void wh_platform_set_content_size(void *native, double width, double height);
wh_metrics wh_platform_metrics(void *native);

/* Private entry points shared by platform implementations. */
void *wh_live_native(const wh_window *window);
void wh_native_metrics_changed(wh_window *window);
void wh_native_focus_changed(wh_window *window, bool focused);
void wh_native_minimized_changed(wh_window *window, bool minimized);

#endif
