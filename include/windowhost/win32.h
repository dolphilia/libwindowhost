#ifndef WINDOWHOST_WIN32_H
#define WINDOWHOST_WIN32_H

#include "windowhost.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Initialize once on the GUI thread before creating a context. The app owns
 * the message loop and selects its preferred process DPI awareness before
 * creating windows. */
wh_result wh_win32_initialize(void);
/* Borrowed HWND, available on the GUI thread until closing begins. */
void *wh_win32_window(const wh_window *window);

#ifdef __cplusplus
}
#endif
#endif
