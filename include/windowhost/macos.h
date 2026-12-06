#ifndef WINDOWHOST_MACOS_H
#define WINDOWHOST_MACOS_H

#include <windowhost/windowhost.h>

#ifndef __OBJC__
#error "Include windowhost/macos.h from Objective-C or Objective-C++."
#endif

@class NSWindow;
@class NSView;

#ifdef __cplusplus
extern "C" {
#endif

/* Borrow on the main thread until closing begins. The host can attach
   subviews or present a sheet. Window ownership, the content view and the
   delegate stay with the library. Both functions return nil during and after
   close. The C handle must still be valid. */
NSWindow *wh_macos_window(const wh_window *window);
NSView *wh_macos_content_view(const wh_window *window);

#ifdef __cplusplus
}
#endif

#endif
