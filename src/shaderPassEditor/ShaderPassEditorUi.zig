const ShaderPassEditorData = @import("../shaderPassEditor/ShaderPassEditor.zig").ShaderPassEditorData;
const ShaderPassEditorSys = @import("../shaderPassEditor/ShaderPassEditor.zig").ShaderPassEditorSys;
const WindowData = @import("../window/WindowData.zig").WindowData;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const zgui = @import("zgui");

pub const ShaderPassEditorUi = struct {
    pub fn draw(shaderPassEditor: *ShaderPassEditorData, ui: *const UiData, windowData: *const WindowData) void {
        if (!windowData.uiActive) return;

        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.ShaderPassEditor) continue;
            UiSys.selectWindow(ui, window);
        }
    }
};
