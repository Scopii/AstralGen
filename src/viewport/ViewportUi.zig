const ViewportData = @import("Viewport.zig").ViewportData;
const Viewport = @import("ViewportTypes.zig").Viewport;
const WindowData = @import("../window/WindowData.zig").WindowData;
const Window = @import("../window/Window.zig").Window;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const UiKit = @import("../ui/UiKit.zig");
const zgui = @import("zgui");
const std = @import("std");

pub const ViewportUiData = struct {};

pub const ViewportUi = struct {
    const Rect = struct { x0: f32, y0: f32, x1: f32, y1: f32 };

    pub fn draw(_: *ViewportUiData, ui: *UiData, windowData: *const WindowData, viewportData: *const ViewportData) void {
        for (windowData.activeWindows.constSlice()) |*window| {
            if (!UiSys.isFrameActive(ui, window.id)) continue;
            const drawOverlay = window.uiTag.ViewportOverlay and window.drawsUi();
            const drawSelection = window.isRender() and window.viewIds.len > 1;
            if (!drawOverlay and !drawSelection) continue;

            UiSys.selectWindow(ui, window);
            if (drawOverlay) {
                if (UiSys.beginTab(ui, window, .ViewportOverlay, "Viewport Overlay")) {
                    zgui.text("This UI controls the entire OS window.", .{});
                    if (zgui.button("Settings", .{})) std.debug.print("Settings clicked on Window {}\n", .{window.id.val()});
                    UiSys.endTab(ui, window);
                }
                drawViewportOverlay(window, viewportData); // Foreground draw list, visible on every tab
            }
            if (drawSelection) drawSelectedViewportOutline(window, windowData, viewportData);
        }
    }

    fn viewportRect(window: *const Window, viewport: *const Viewport) Rect {
        const width: f32 = @floatFromInt(window.extent.width);
        const height: f32 = @floatFromInt(window.extent.height);
        const x0 = @trunc(width * viewport.areaX);
        const y0 = @trunc(height * viewport.areaY);
        return .{
            .x0 = x0,
            .y0 = y0,
            .x1 = x0 + @trunc(width * viewport.areaWidth),
            .y1 = y0 + @trunc(height * viewport.areaHeight),
        };
    }

    fn drawViewportOverlay(window: *const Window, viewportData: *const ViewportData) void {
        const width: f32 = @floatFromInt(window.extent.width);
        const height: f32 = @floatFromInt(window.extent.height);

        const drawList = zgui.getForegroundDrawList();
        drawList.addRect(.{
            .pmin = .{ 0.0, 0.0 },
            .pmax = .{ width, height },
            .col = zgui.colorConvertFloat4ToU32(.{ 0.3, 0.3, 0.3, 1.0 }),
            .thickness = 1.0,
        });

        for (window.viewIds.constSlice()) |viewId| {
            if (!viewportData.viewports.isKeyUsed(viewId)) continue;

            const viewport = viewportData.viewports.getConstPtrByKey(viewId);
            const r = viewportRect(window, viewport);

            drawList.addRect(.{
                .pmin = .{ r.x0, r.y0 },
                .pmax = .{ r.x1, r.y1 },
                .col = zgui.colorConvertFloat4ToU32(.{ 0.3, 0.3, 0.3, 1.0 }),
                .thickness = 1.0,
            });

            var textY = r.y0 + 100.0;
            for (viewport.outputTuples.constSlice()) |*outputTuple| {
                drawList.addTextUnformatted(
                    .{ r.x0 + 10.0, textY },
                    zgui.colorConvertFloat4ToU32(.{ 0.9, 0.8, 0.7, 1.0 }),
                    outputTuple.passName.get(),
                );
                const passNameLen: f32 = @floatFromInt(outputTuple.passName.len);
                drawList.addTextUnformatted(
                    .{ r.x0 + 10.0 + (passNameLen * 8.0), textY },
                    zgui.colorConvertFloat4ToU32(.{ 0.7, 0.8, 0.9, 1.0 }),
                    outputTuple.texName.get(),
                );
                textY += 20.0;
            }

            drawList.addTextUnformatted(
                .{ r.x0 + 10.0, r.y1 - 20.0 },
                zgui.colorConvertFloat4ToU32(.{ 0.8, 0.8, 0.8, 1.0 }),
                viewport.name.get(),
            );
        }
    }

    fn drawSelectedViewportOutline(window: *const Window, windowData: *const WindowData, viewportData: *const ViewportData) void {
        const selectedId = viewportData.getWindowSelectedViewport(window) orelse return;
        if (!viewportData.viewports.isKeyValid(selectedId) or !viewportData.viewports.isKeyUsed(selectedId)) return;
        const vp = viewportData.viewports.getConstPtrByKey(selectedId);

        const r = viewportRect(window, vp);
        const x0 = r.x0 + 1.0;
        const y0 = r.y0 + 1.0;
        const x1 = r.x1 - 1.0;
        const y1 = r.y1 - 1.0;
        if (x1 <= x0 or y1 <= y0) return;

        const isFocused = windowData.focusedWindowId == window.id;
        const col = if (isFocused and window.viewportCaptured)
            UiKit.C.ok
        else if (isFocused)
            UiKit.C.primary
        else
            UiKit.mix(UiKit.C.border, UiKit.C.primary, 0.45);

        zgui.getForegroundDrawList().addRect(.{
            .pmin = .{ x0, y0 },
            .pmax = .{ x1, y1 },
            .col = zgui.colorConvertFloat4ToU32(col),
            .thickness = if (isFocused) 2.0 else 1.5,
        });
    }
};
