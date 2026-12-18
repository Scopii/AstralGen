const ViewportData = @import("../viewport/ViewportData.zig").ViewportData;
const WindowData = @import("../window/WindowData.zig").WindowData;
const Window = @import("../window/Window.zig").Window;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const zgui = @import("zgui");
const std = @import("std");
const ig = @import("c");

pub const PassInspectorData = struct {};

pub const PassInspectorUi = struct {
    pub fn draw(_: *PassInspectorData, ui: *const UiData, windowData: *const WindowData, viewportData: *const ViewportData) void {
        if (!windowData.uiActive) return;

        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.PassInfo) continue;
            UiSys.selectWindow(ui, window);

            if (UiSys.beginTab(ui, window, "Pass Info")) {
                zgui.text("This UI controls the entire OS window.", .{});
                if (zgui.button("Settings", .{})) std.debug.print("Settings clicked on Window {}\n", .{window.id.val()});
                UiSys.endTab(ui, window);
            }
            drawViewportOverlay(window, viewportData); // Foreground draw list, visible on every tab
        }
    }

    fn drawViewportOverlay(window: *const Window, viewportData: *const ViewportData) void {
        const width: f32 = @floatFromInt(window.extent.width);
        const height: f32 = @floatFromInt(window.extent.height);

        const drawList = zgui.getForegroundDrawList();
        drawList.addRect(.{
            .pmin = .{ 0.0, 0.0 },
            .pmax = .{ width, height },
            .col = zgui.colorConvertFloat4ToU32(.{ 0.3, 0.3, 0.3, 1.0 }), // White
            .thickness = 1.0,
        });

        // Viewports:
        for (window.viewIds.constSlice()) |viewId| {
            if (viewportData.viewports.isKeyUsed(viewId) == false) continue;

            const viewport = viewportData.viewports.getConstPtrByKey(viewId);
            // Viewport Border
            const viewX = @trunc(width * viewport.areaX);
            const viewY = @trunc(height * viewport.areaY);
            const viewWidth = @trunc(width * viewport.areaWidth);
            const viewHeight = @trunc(height * viewport.areaHeight);

            drawList.addRect(.{
                .pmin = .{ viewX, viewY },
                .pmax = .{ viewX + viewWidth, viewY + viewHeight },
                .col = zgui.colorConvertFloat4ToU32(.{ 0.3, 0.3, 0.3, 1.0 }),
                .thickness = 1.0,
            });

            var textY = viewY + 100.0;
            for (viewport.outputTuples.constSlice()) |outputTuple| {
                drawList.addTextUnformatted(
                    .{ viewX + 10, textY },
                    zgui.colorConvertFloat4ToU32(.{ 0.9, 0.8, 0.7, 1.0 }),
                    outputTuple.passName.get(),
                );
                const passNameLen: f32 = outputTuple.passName.len;
                drawList.addTextUnformatted(
                    .{ viewX + 10 + (passNameLen * 8), textY },
                    zgui.colorConvertFloat4ToU32(.{ 0.7, 0.8, 0.9, 1.0 }),
                    outputTuple.texName.get(),
                );
                textY += 20.0;
            }

            // Viewport Name
            drawList.addTextUnformatted(
                .{ viewX + 10, viewY + viewHeight - 20 },
                zgui.colorConvertFloat4ToU32(.{ 0.8, 0.8, 0.8, 1.0 }),
                viewport.name.get(),
            );
        }
    }
};
