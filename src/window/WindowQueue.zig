const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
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
        addDefaultWindow: AddDefaultWindow,
        deleteWindow: DeleteWindow,
        setUiTag: SetUiTag,
        setHeight: SetHeight,
        setWidth: SetWidth,
        setX: SetX,
        setY: SetY,
        setOpacity: SetOpacity,
        setTitle: SetTitle,
        setBordered: SetBordered,
        setAllowResize: SetAllowResize,
        setRelativeMouse: SetRelativeMouse,
        setUiVisible: SetUiVisible,
        setViewportCaptured: SetViewportCaptured,
        appendViewport: AppendViewport,
        removeViewport: RemoveViewport,
        swapViewports: SwapViewports,
    };

    pub const AddWindowEvent = struct {
        title: String(30, "NO_WINDOW_TITLE"),
        kind: Window.Kind = .render,
        w: c_int,
        h: c_int,
        x: c_int,
        y: c_int,
        resize: bool,
        viewIds: FixedList(ViewportId, rc.MAX_VIEWPORTS_PER_WINDOW) = .{},
        uiTags: Window.UiTags = .{},
    };
    pub const AddDefaultWindow = struct {};
    pub const DeleteWindow = struct { id: WindowId };
    pub const SetUiTag = struct { id: WindowId, uiTag: Window.UiTags.Tag, val: bool };
    pub const SetHeight = struct { id: WindowId, height: c_int };
    pub const SetWidth = struct { id: WindowId, width: c_int };
    pub const SetX = struct { id: WindowId, x: c_int };
    pub const SetY = struct { id: WindowId, y: c_int };
    pub const SetOpacity = struct { id: WindowId, opacity: f32 };
    pub const SetTitle = struct { id: WindowId, title: Window.WindowString };
    pub const SetBordered = struct { id: WindowId, val: bool };
    pub const SetAllowResize = struct { id: WindowId, val: bool };
    pub const SetRelativeMouse = struct { id: WindowId, val: bool };
    pub const SetUiVisible = struct { id: WindowId, val: bool };
    pub const SetViewportCaptured = struct { id: WindowId, val: bool };
    pub const AppendViewport = struct { id: WindowId, viewId: ViewportId };
    pub const RemoveViewport = struct { id: WindowId, index: u8 };
    pub const SwapViewports = struct { id: WindowId, index1: u8, index2: u8 };
};
