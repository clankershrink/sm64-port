#ifndef GFX_GX_WM_H
#define GFX_GX_WM_H

#define Mtx __Mtx
#define Vtx __Vtx
#define guPerspectiveF GXguPerspectiveF
#define guPerspective GXguPerspective
#define guOrtho GXguOrtho
#define guOrthoF GXguOrthoF
#include <gccore.h>
#undef Mtx
#undef Vtx
#undef guPerspectiveF
#undef guPerspective
#undef guOrtho
#undef guOrthoF

#include "gfx_window_manager_api.h"

extern struct GfxWindowManagerAPI gfx_gx_wm_api;

GXRModeObj *gfx_gx_wm_get_rmode(void);
void gfx_gx_wm_request_video_reconfig(void);
bool gfx_gx_wm_supports_480p(void);

#endif
