const WindowData = @import("../window/WindowData.zig").WindowData;
const ViewportData = @import("ViewportData.zig").ViewportData;
const EngineData = @import("../EngineData.zig").EngineData;
const std = @import("std");

pub const ViewportSys = struct {
    pub fn update(viewportData: *ViewportData, windowData: *const WindowData) void {
        if (windowData.mainWindow) |mainWindow| {
            if (mainWindow.viewIds.constSlice().len > 0) {
                viewportData.selectedViewportId = mainWindow.viewIds.constSlice()[0]; // ONLY TAKES FIRST!
            } else viewportData.selectedViewportId = null;
        } else viewportData.selectedViewportId = null;

        viewportData.activeViewportIds.clear();

        for (windowData.activeWindows.constSlice()) |window| {
            for (window.viewIds.constSlice()) |viewId| {
                if (viewportData.activeViewportIds.isKeyUsed(viewId) == false) {
                    viewportData.activeViewportIds.insert(viewId, viewId);
                }
            }
        }
    }
};
