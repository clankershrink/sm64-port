#ifdef TARGET_GX

#include <string.h>
#include "macros.h" // for UNUSED

#include "../configfile.h"
#include "gfx_gx.h"
#include "gfx_gx_wm.h"

static GXRModeObj active_rmode;
static GXRModeObj *rmode = &active_rmode;
static void *framebuffer[2];
static bool fb;
static volatile bool pending_video_reconfig = false;

static void gfx_gx_wm_build_rmode(void)
{
    GXRModeObj *pref = VIDEO_GetPreferredMode(NULL);
    const u32 tv_fmt = pref->viTVMode >> 2;
    const bool is_pal_region = (tv_fmt == VI_PAL || tv_fmt == VI_EURGB60);
    GXRModeObj *selected = pref;

    switch (configWiiVideoMode) {
        case 1: // 240p
            if (is_pal_region) {
                selected = &TVEurgb60Hz240Ds;
            } else if (tv_fmt == VI_MPAL) {
                selected = &TVMpal240Ds;
            } else {
                selected = &TVNtsc240Ds;
            }
            break;
        case 2: // 480p (requires Component / HDMI cable or Dolphin)
            if (VIDEO_HaveComponentCable()) {
                if (is_pal_region) {
                    selected = &TVEurgb60Hz480Prog;
                } else if (tv_fmt == VI_MPAL) {
                    selected = &TVMpal480Prog;
                } else {
                    selected = &TVNtsc480Prog;
                }
            } else {
                selected = is_pal_region ? &TVEurgb60Hz480IntDf : &TVNtsc480IntDf;
            }
            break;
        case 3: // PAL60
            selected = &TVEurgb60Hz480IntDf;
            break;
        default: // 0 = Auto (480p on Component/Dolphin, PAL60 on PAL CRT)
            if (tv_fmt == VI_PAL) {
                selected = &TVEurgb60Hz480IntDf;
            }
            break;
    }

    memcpy(&active_rmode, selected, sizeof(GXRModeObj));
    if (configWiiViWidth720) {
        active_rmode.viWidth = 720;
        active_rmode.viXOrigin = 0;
    }
    rmode = &active_rmode;
}

static void gfx_gx_wm_apply_video_mode(bool reinit_efb)
{
    if (reinit_efb) {
        GX_DrawDone();
    }
    VIDEO_SetBlack(true);
    gfx_gx_wm_build_rmode();

    VIDEO_Configure(rmode);
    VIDEO_ClearFrameBuffer(rmode, framebuffer[0], COLOR_BLACK);
    VIDEO_ClearFrameBuffer(rmode, framebuffer[1], COLOR_BLACK);
    VIDEO_SetNextFramebuffer(framebuffer[fb]);
    VIDEO_Flush();
    VIDEO_WaitVSync();
    if (rmode->viTVMode & VI_NON_INTERLACE)
        VIDEO_WaitVSync();

    if (reinit_efb) {
        gx_setup_efb();
    }

    VIDEO_SetBlack(false);
    VIDEO_Flush();
}

void gfx_gx_wm_request_video_reconfig(void)
{
    pending_video_reconfig = true;
}

bool gfx_gx_wm_supports_480p(void)
{
    return VIDEO_HaveComponentCable() != 0;
}

static void gfx_gx_wm_init(UNUSED const char *game_name, UNUSED bool start_in_fullscreen)
{
    VIDEO_Init();
    VIDEO_SetBlack(true);

    // Allocate double buffers large enough for all 480i/480p/240p modes so live switching never reallocates
    framebuffer[0] = MEM_K0_TO_K1(SYS_AllocateFramebuffer(&TVEurgb60Hz480IntDf));
    framebuffer[1] = MEM_K0_TO_K1(SYS_AllocateFramebuffer(&TVEurgb60Hz480IntDf));

    gfx_gx_wm_apply_video_mode(false);
}

GXRModeObj *gfx_gx_wm_get_rmode(void)
{
    return rmode;
}

static void gfx_gx_wm_set_keyboard_callbacks(UNUSED bool (*on_key_down)(int scancode), UNUSED bool (*on_key_up)(int scancode), UNUSED void (*on_all_keys_up)(void))
{
}

static void gfx_gx_wm_set_fullscreen_changed_callback(UNUSED void (*on_fullscreen_changed)(bool is_now_fullscreen))
{
}

static void gfx_gx_wm_set_fullscreen(UNUSED bool enable)
{
}

static void gfx_gx_wm_main_loop(void (*run_one_game_iter)(void))
{
    run_one_game_iter();
}

static void gfx_gx_wm_get_dimensions(uint32_t *width, uint32_t *height)
{
    *width = rmode->fbWidth;
    *height = rmode->xfbHeight;
}

static void gfx_gx_wm_handle_events(void)
{
}

static bool gfx_gx_wm_start_frame(void)
{
    if (pending_video_reconfig) {
        pending_video_reconfig = false;
        gfx_gx_wm_apply_video_mode(true);
    }
    return true;
}

static void gfx_gx_wm_swap_buffers_begin(void)
{
    fb ^= 1; // flip frame buffer

    GX_CopyDisp(framebuffer[fb], GX_TRUE);
    GX_Flush();

    VIDEO_SetNextFramebuffer(framebuffer[fb]);
    VIDEO_Flush();
    VIDEO_WaitVSync();
    if (!config60Fps) {
        VIDEO_WaitVSync();
    }
}

static void gfx_gx_wm_swap_buffers_end(void)
{
}

static double gfx_gx_wm_get_time(void)
{
    return 0.0;
}

struct GfxWindowManagerAPI gfx_gx_wm_api =
{
    gfx_gx_wm_init,
    gfx_gx_wm_set_keyboard_callbacks,
    gfx_gx_wm_set_fullscreen_changed_callback,
    gfx_gx_wm_set_fullscreen,
    gfx_gx_wm_main_loop,
    gfx_gx_wm_get_dimensions,
    gfx_gx_wm_handle_events,
    gfx_gx_wm_start_frame,
    gfx_gx_wm_swap_buffers_begin,
    gfx_gx_wm_swap_buffers_end,
    gfx_gx_wm_get_time
};

#endif
