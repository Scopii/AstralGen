const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const CameraId = @import("../.configs/idConfig.zig").CameraId;
const Viewport = @import("ViewportTypes.zig").Viewport;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const ViewportQueue = struct {
    viewportEvents: FixedList(ViewportEvent, rc.MAX_VIEWPORTS * 2) = .{},

    pub fn append(self: *ViewportQueue, windowEvent: ViewportEvent) void {
        self.viewportEvents.append(windowEvent) catch |err| std.debug.print("WindowQueue.appendEvent failed: {}\n", .{err});
    }

    pub fn get(self: *ViewportQueue) []const ViewportEvent {
        return self.viewportEvents.constSlice();
    }

    pub fn clear(self: *ViewportQueue) void {
        self.viewportEvents.clear();
    }

    pub const ViewportEvent = union(enum) {
        createDefault: void,
        removeViewport: RemoveViewport,
        setName: SetName,
        setAreaX: SetAreaX,
        setAreaY: SetAreaY,
        setAreaWidth: SetAreaWidth,
        setAreaHeight: SetAreaHeight,
        setRenderCam: SetRenderCam,
        setViewCam: SetViewCam,
        setOpacity: SetOpacity,
        appendOutputTuple: AppendOutputTuple,
        removeOutputTuple: RemoveOutputTuple,
        swapOutputTuple: SwapOutputTuples,
    };

    pub const RemoveViewport = struct {id: ViewportId};
    pub const SetName = struct { id: ViewportId, name: Viewport.ViewportString };
    pub const SetAreaX = struct { id: ViewportId, areaX: f32 };
    pub const SetAreaY = struct { id: ViewportId, areaY: f32 };
    pub const SetAreaWidth = struct { id: ViewportId, areaWidth: f32 };
    pub const SetAreaHeight = struct { id: ViewportId, areaHeight: f32 };
    pub const SetRenderCam = struct { id: ViewportId, camId: ?CameraId };
    pub const SetViewCam = struct { id: ViewportId, camId: ?CameraId };
    pub const SetOpacity = struct { id: ViewportId, opacity: f32 };
    pub const AppendOutputTuple = struct { id: ViewportId, outputTuple: Viewport.OutputTuple };
    pub const RemoveOutputTuple = struct { id: ViewportId, index: u8 };
    pub const SwapOutputTuples = struct { id: ViewportId, index1: u8, index2: u8 };
};
