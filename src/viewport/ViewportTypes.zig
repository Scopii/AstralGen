const FixedList = @import("../.structures/FixedList.zig").FixedList;
const CameraId = @import("../.configs/idConfig.zig").CameraId;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");

pub const Viewport = struct {
    name: ViewportString = .{},
    areaX: f32 = 0.0,
    areaY: f32 = 0.0,
    areaWidth: f32 = 1.0,
    areaHeight: f32 = 1.0,
    renderCamId: ?CameraId = null, // Marked
    viewCamId: ?CameraId = null, // Marked
    opacity: f32 = 1.0,

    outputTuples: FixedList(OutputTuple, rc.MAX_COMPOSITES_PER_VIEWPORT) = .{},

    pub const OutputTuple = struct { texName: String(30, "NO_COMPOSITE_TEX_NAME"), passName: String(30, "NO_COMPOSITE_PASS_NAME") };
    pub const ViewportString = String(30, "NO_VIEWPORT_NAME");
    pub const PixelRect = struct { x: i32, y: i32, width: u32, height: u32 };

    pub fn calcPixelRect(self: *const Viewport, extentWidth: c_int, extentHeight: c_int) PixelRect {
        const w: f32 = @floatFromInt(extentWidth);
        const h: f32 = @floatFromInt(extentHeight);
        return .{
            .x = @trunc(w * self.areaX),
            .y = @trunc(h * self.areaY),
            .width = @trunc(w * self.areaWidth),
            .height = @trunc(h * self.areaHeight),
        };
    }
};

pub const ViewportGpuData = extern struct {
    areaX: f32 = 0.0,
    areaY: f32 = 0.0,
    areaWidth: f32 = 1.0,
    areaHeight: f32 = 1.0,
    opacity: f32 = 1.0,
};
