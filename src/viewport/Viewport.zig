const FixedList = @import("../.structures/FixedList.zig").FixedList;
const EntityId = @import("../.configs/idConfig.zig").EntityId;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");

pub const Viewport = struct {
    name: String(30, "NO_VIEWPORT_NAME"),
    areaX: f32 = 0.0,
    areaY: f32 = 0.0,
    areaWidth: f32 = 1.0,
    areaHeight: f32 = 1.0,
    renderCamEntityId: ?EntityId,
    viewCamEntityId: ?EntityId,
    opacity: f32 = 1.0,

    outputTuples: FixedList(struct { texName: String(30, "NO_COMPOSITE_TEX_NAME"), passName: String(30, "NO_COMPOSITE_PASS_NAME") }, rc.MAX_COMPOSITES_PER_VIEWPORT) = .{},

    pub fn calcViewWidth(self: *const Viewport, swapchainWidth: u32) u32 {
        return @intFromFloat(@as(f32, @floatFromInt(swapchainWidth)) * self.areaWidth);
    }

    pub fn calcViewHeight(self: *const Viewport, swapchainHeight: u32) u32 {
        return @intFromFloat(@as(f32, @floatFromInt(swapchainHeight)) * self.areaHeight);
    }

    pub fn calcViewX(self: *const Viewport, swapchainWidth: u32) i32 {
        return @intFromFloat(@as(f32, @floatFromInt(swapchainWidth)) * self.areaX);
    }

    pub fn calcViewY(self: *const Viewport, swapchainHeight: u32) i32 {
        return @intFromFloat(@as(f32, @floatFromInt(swapchainHeight)) * self.areaY);
    }
};
