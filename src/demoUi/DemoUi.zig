const WindowData = @import("../window/WindowData.zig").WindowData;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const zgui = @import("zgui");

pub const DemoUi = struct {
    pub fn draw(ui: *const UiData, windowData: *const WindowData) void {
        if (!windowData.uiActive) return;

        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.DemoUi) continue;
            UiSys.selectWindow(ui, window);
            zgui.showDemoWindow(null);
        }
    }
};
