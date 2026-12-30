#include "imgui_ctx.h"
#include "imgui.h"

extern "C"
{

    ImGuiContext *igui_create_context(ImFontAtlas *shared_font_atlas)
    {
        return ImGui::CreateContext(shared_font_atlas);
    }

    void igui_destroy_context(ImGuiContext *ctx)
    {
        ImGui::DestroyContext(ctx);
    }

    void igui_set_current_context(ImGuiContext *ctx)
    {
        ImGui::SetCurrentContext(ctx);
    }

    ImGuiContext *igui_get_current_context(void)
    {
        return ImGui::GetCurrentContext();
    }

    ImFontAtlas *igui_get_font_atlas(void)
    {
        return ImGui::GetIO().Fonts;
    }

    float igui_get_mouse_wheel(void)
    {
        return ImGui::GetIO().MouseWheel;
    }

    IguiInputFlags igui_get_input_flags(void)
    {
        const ImGuiIO &io = ImGui::GetIO();
        return IguiInputFlags{
            io.WantCaptureMouse,
            io.WantCaptureKeyboard,
            io.WantTextInput,
        };
    }

    void igui_dl_channels_split(int count)
    {
        ImGui::GetWindowDrawList()->ChannelsSplit(count);
    }

    void igui_dl_channels_set_current(int channel_index)
    {
        ImGui::GetWindowDrawList()->ChannelsSetCurrent(channel_index);
    }

    void igui_dl_channels_merge(void)
    {
        ImGui::GetWindowDrawList()->ChannelsMerge();
    }
}