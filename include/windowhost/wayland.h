#ifndef WINDOWHOST_WAYLAND_H
#define WINDOWHOST_WAYLAND_H
#include "windowhost.h"
#ifdef __cplusplus
extern "C" {
#endif
struct wl_display;
struct wl_shm;
struct wl_surface;

/* 初期化から終了まで同じ UI スレッドを使用。終了前に窓とコンテキストを破棄する。 */
wh_result wh_wayland_initialize(void);
wh_result wh_wayland_shutdown(void);
/* ミリ秒。0 はポーリング、-1 は無期限。wake だけは別スレッドからも呼べる。
   呼び出し側は終了前に起床を送るスレッドを停止する。 */
wh_result wh_wayland_dispatch(int timeout_ms);
wh_result wh_wayland_wake(void);
/* 借用。窓は表示要求後に最初の configure を受けてから描画できる。 */
struct wl_display *wh_wayland_display(void);
struct wl_shm *wh_wayland_shm(void);
struct wl_surface *wh_wayland_surface(const wh_window *window);
bool wh_wayland_configured(const wh_window *window);
#ifdef __cplusplus
}
#endif
#endif
