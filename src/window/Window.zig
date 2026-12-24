const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const sdl = @import("../.modules/sdl.zig").c;
const vk = @import("../.modules/vk.zig").c;
const std = @import("std");

pub const Window = struct {
    pub const WindowString = String(30, "NO_WINDOW_NAME");

    pub const WindowState = enum { active, inactive, needCreation, needUpdate, needDelete, needInactive, needActive };
    pub const UiTags = packed struct {
        DemoUi: bool = false,
        BaseUi: bool = false,
        PassInfo: bool = false,
        ShaderPassEditor: bool = false,
        RenderGraphEditor: bool = false,
        Profiler: bool = false,

        pub const Tag = std.meta.FieldEnum(UiTags);

        pub fn set(self: *UiTags, tag: Tag, val: bool) void {
            switch (tag) {
                inline else => |t| @field(self, @tagName(t)) = val,
            }
        }
    };

    pub const WindowExtent = struct { width: c_int, height: c_int };

    name: WindowString,
    uiTag: UiTags,
    handle: *sdl.SDL_Window,
    state: WindowState = .needCreation,
    extent: WindowExtent,
    id: WindowId,
    resizeTex: bool,
    relativeMouse: bool = false,
    viewIds: FixedList(ViewportId, rc.MAX_VIEWPORTS_PER_WINDOW) = .{},

    pub fn init(windowProps: sdl.SDL_PropertiesID, extent: WindowExtent, resizeTex: bool, viewIds: []const ViewportId, name: []const u8, uiTag: UiTags) !Window {
        const winHandle = sdl.SDL_CreateWindowWithProperties(windowProps) orelse {
            std.log.err("SDL_CreateWindowWithProperties failed: {s}\n", .{sdl.SDL_GetError()});
            return error.WindowInitFailed;
        };
        const windowId = sdl.SDL_GetWindowID(winHandle);

        var window = Window{
            .name = try .string(name),
            .uiTag = uiTag,
            .handle = winHandle,
            .extent = extent,
            .id = .id(windowId),
            .resizeTex = resizeTex,
        };

        try window.viewIds.appendSlice(viewIds);

        window.extent = window.getPixelExtent();
        return window;
    }

    pub fn deinit(self: *const Window) void {
        sdl.SDL_DestroyWindow(self.handle);
    }

    pub fn getState(self: *Window) WindowState {
        return self.state;
    }

    pub fn setState(self: *Window, state: WindowState) void {
        self.state = state;
    }

    pub fn show(self: *const Window) void {
        _ = sdl.SDL_ShowWindow(self.handle);
    }

    pub fn hide(self: *const Window) void {
        _ = sdl.SDL_HideWindow(self.handle);
    }

    pub fn setOpacity(self: *const Window, val: f32) void {
        _ = sdl.SDL_SetWindowOpacity(self.handle, val);
    }

    pub fn minimize(self: *const Window) void {
        _ = sdl.SDL_MinimizeWindow(self.handle);
    }

    pub fn maximize(self: *const Window) void {
        _ = sdl.SDL_MaximizeWindow(self.handle);
    }

    pub fn restore(self: *const Window) void {
        _ = sdl.SDL_RestoreWindow(self.handle);
    }

    pub fn getPosition(self: *const Window) struct { x: c_int, y: c_int } {
        const x: c_int = 0;
        const y: c_int = 0;
        _ = sdl.SDL_GetWindowPosition(self.handle, x, y);
        return .{ .x = x, .y = y };
    }

    pub fn setHeight(self: *const Window, height: c_int) void {
        const extent = self.getExtent();
        _ = sdl.SDL_SetWindowSize(self.handle, extent.width, height);
    }

    pub fn setWidth(self: *const Window, width: c_int) void {
        const extent = self.getExtent();
        _ = sdl.SDL_SetWindowSize(self.handle, width, extent.height);
    }

    pub fn setX(self: *const Window, x: c_int) void {
        const pos = self.getPosition();
        _ = sdl.SDL_SetWindowPosition(self.handle, x, pos.y);
    }

    pub fn setY(self: *const Window, y: c_int) void {
        const pos = self.getPosition();
        _ = sdl.SDL_SetWindowPosition(self.handle, pos.x, y);
    }

    pub fn setTitle(self: *Window, windowString: WindowString) void {
        self.name = windowString;
        _ = sdl.SDL_SetWindowTitle(self.handle, self.name.getCString());
    }

    pub fn setAllowResize(self: *const Window, val: bool) void {
        _ = sdl.SDL_SetWindowResizable(self.handle, val);
    }

    pub fn getOpacity(self: *const Window) u32 {
        return sdl.SDL_GetWindowOpacity(self.handle);
    }

    pub fn setBordered(self: *const Window, val: bool) void {
        _ = sdl.SDL_SetWindowBordered(self.handle, val);
    }

    pub fn setRelativeMouseMode(self: *Window, val: bool) void {
        _ = sdl.SDL_SetWindowRelativeMouseMode(self.handle, val);
        self.relativeMouse = val;
    }

    pub fn setFullscreenExclusive(self: *Window, val: bool) void {
        const displayID = sdl.SDL_GetDisplayForWindow(self.handle);
        var closestMode: sdl.SDL_DisplayMode = undefined;

        const fullscreenMode = sdl.SDL_GetDesktopDisplayMode(displayID);
        if (fullscreenMode == null) {
            std.log.err("Failed to get display mode: {s}", .{sdl.SDL_GetError()});
            return;
        }
        _ = sdl.SDL_GetClosestFullscreenDisplayMode(displayID, fullscreenMode.*.w, fullscreenMode.*.h, 0.0, true, &closestMode);
        _ = sdl.SDL_SetWindowFullscreenMode(self.handle, &closestMode);
        _ = sdl.SDL_SetWindowFullscreen(self.handle, val);
    }

    pub fn setFullscreenBorderless(self: *Window, val: bool) void {
        _ = sdl.SDL_SetWindowFullscreenMode(self.handle, null);
        _ = sdl.SDL_SetWindowFullscreen(self.handle, val);
    }

    pub fn isFullscreen(self: *const Window) bool {
        const flags = sdl.SDL_GetWindowFlags(self.handle);
        return (flags & sdl.SDL_WINDOW_FULLSCREEN) != 0;
    }

    pub fn getPixelExtent(self: *const Window) WindowExtent {
        var width: c_int = 0;
        var height: c_int = 0;
        _ = sdl.SDL_GetWindowSizeInPixels(self.handle, &width, &height);
        return .{ .width = width, .height = height };
    }

    pub fn getExtent(self: *const Window) WindowExtent {
        var width: c_int = 0;
        var height: c_int = 0;
        _ = sdl.SDL_GetWindowSize(self.handle, &width, &height);
        return .{ .width = width, .height = height };
    }
};
