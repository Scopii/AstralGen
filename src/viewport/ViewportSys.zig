const WindowData = @import("../window/WindowData.zig").WindowData;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const ViewportData = @import("ViewportData.zig").ViewportData;
const EngineData = @import("../EngineData.zig").EngineData;
const Viewport = @import("Viewport.zig").Viewport;
const std = @import("std");

pub const ViewportSys = struct {
    pub fn update(self: *ViewportData, windowData: *const WindowData) void {
        if (windowData.mainWindow) |mainWindow| {
            if (mainWindow.viewIds.constSlice().len > 0) {
                self.selectedViewportId = mainWindow.viewIds.constSlice()[0]; // ONLY TAKES FIRST!
            } else self.selectedViewportId = null;
        } else self.selectedViewportId = null;

        self.activeViewportIds.clear();

        for (windowData.activeWindows.constSlice()) |window| {
            for (window.viewIds.constSlice()) |viewId| {
                if (self.activeViewportIds.isKeyUsed(viewId) == false) {
                    self.activeViewportIds.insert(viewId, viewId);
                }
            }
        }
    }

    pub fn addViewport(self: *ViewportData, viewId: ViewportId, viewport: Viewport) void {
        self.viewports.upsert(viewId, viewport);

        self.updateCounter += 1;
    }

    pub fn removeViewport(self: *ViewportData, viewId: ViewportId) !void {
        self.viewports.remove(viewId);

        self.updateCounter += 1;
    }
};
