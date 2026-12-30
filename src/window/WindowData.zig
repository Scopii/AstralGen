const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const Window = @import("../window/Window.zig").Window;
const sdl = @import("../.modules/sdl.zig").c;
const vk = @import("../.modules/vk.zig").c;
const rc = @import("../.configs/renderConfig.zig");

pub const WindowData = struct {
    updateCounter: u64 = 0,
    windows: LinkedMap(Window, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},
    activeWindows: FixedList(Window, rc.MAX_WINDOWS) = .{},
    focusedWindowId: ?WindowId = null,
    changedWindows: FixedList(Window, rc.MAX_WINDOWS) = .{},
    openWindows: u8 = 0,
    appExit: bool = false,
    windowProps: sdl.SDL_PropertiesID = 0,

    pub fn getFocusedWindow(self: *const WindowData) ?*const Window {
        const wid = self.focusedWindowId orelse return null;
        if (!self.windows.isKeyValid(wid)) return null;
        return self.windows.getConstPtrByKeySave(wid);
    }

    pub fn getFocusedWindowPtr(self: *WindowData) ?*Window {
        const wid = self.focusedWindowId orelse return null;
        if (!self.windows.isKeyValid(wid)) return null;
        return self.windows.getPtrByKeySave(wid);
    }
};
