const WindowData = @import("../window/WindowData.zig").WindowData;
const Renderer = @import("../render/Renderer.zig").Renderer;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const zgui = @import("zgui");
const std = @import("std");
const ig = @import("c");

const ProfilerData = @import("Profiler.zig").ProfilerData;

pub const ProfilerUi = struct {
    pub fn draw(_: *ProfilerData, ui: *const UiData, windowData: *const WindowData, _: *const Renderer) void {

        // Draws Profiling Information from Renderer CmdRecorder Output

        if (!windowData.uiActive) return;

        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.ShaderPassEditor) continue;
            UiSys.selectWindow(ui, window);
        }
    }
};
