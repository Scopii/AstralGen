#pragma once
#include <stdbool.h>
#ifdef __cplusplus
extern "C"
{
#endif

    typedef struct ImGuiContext ImGuiContext;
    typedef struct ImFontAtlas ImFontAtlas;
    typedef struct IguiInputFlags
    {
        bool want_capture_mouse;
        bool want_capture_keyboard;
        bool want_text_input;
    } IguiInputFlags;

    ImGuiContext *igui_create_context(ImFontAtlas *shared_font_atlas);
    void igui_destroy_context(ImGuiContext *ctx);
    void igui_set_current_context(ImGuiContext *ctx);
    ImGuiContext *igui_get_current_context(void);
    ImFontAtlas *igui_get_font_atlas(void);
    float igui_get_mouse_wheel(void);
    IguiInputFlags igui_get_input_flags(void);

    // Draw list channels of the current window (draw backgrounds after measuring content, one merged draw call)
    void igui_dl_channels_split(int count);
    void igui_dl_channels_set_current(int channel_index);
    void igui_dl_channels_merge(void);

#ifdef __cplusplus
}
#endif