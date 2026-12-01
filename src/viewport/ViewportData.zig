const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const rc = @import("../.configs/renderConfig.zig");
const Viewport = @import("Viewport.zig").Viewport;

pub const ViewportData = struct {
    updateCounter: u64 = 0,
    viewports: LinkedMap(Viewport, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    activeViewportIds: LinkedMap(ViewportId, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    selectedViewportId: ?ViewportId = null,
};
