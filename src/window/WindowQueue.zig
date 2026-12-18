const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const Window = @import("../window/Window.zig").Window;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const WindowQueue = struct {
    windowEvents: FixedList(WindowEvent, rc.MAX_WINDOWS * 2) = .{},

    pub fn append(self: *WindowQueue, windowEvent: WindowEvent) void {
        self.windowEvents.append(windowEvent) catch |err| std.debug.print("WindowQueue.appendEvent failed: {}\n", .{err});
    }

    pub fn get(self: *WindowQueue) []const WindowEvent {
        return self.windowEvents.constSlice();
    }

    pub fn clear(self: *WindowQueue) void {
        self.windowEvents.clear();
    }

    pub const WindowEvent = union(enum) {
        addWindow: AddWindowEvent,
    };

    pub const AddWindowEvent = struct {
        title: String(30, "NO_WINDOW_TITLE"),
        w: c_int,
        h: c_int,
        x: c_int,
        y: c_int,
        resize: bool,
        viewIds: FixedList(ViewportId, rc.MAX_VIEWPORTS_PER_WINDOW) = .{},
        uiTags: Window.UiTags = .{},
    };
};
