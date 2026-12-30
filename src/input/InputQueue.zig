const FixedList = @import("../.structures/FixedList.zig").FixedList;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const std = @import("std");

pub const ModMask = packed struct(u8) {
    ctrl: bool = false,
    shift: bool = false,
    alt: bool = false,
    gui: bool = false,
    _pad: u4 = 0,

    pub fn eql(a: ModMask, b: ModMask) bool {
        return @as(u8, @bitCast(a)) == @as(u8, @bitCast(b));
    }
};

pub const InputQueue = struct {
    inputEvents: FixedList(InputEvent, 1000) = .{},

    pub fn append(self: *InputQueue, inputEvent: InputEvent) void {
        self.inputEvents.append(inputEvent) catch |err| std.debug.print("InputQueue.appendEvent failed: {}\n", .{err});
    }

    pub fn get(self: *InputQueue) []const InputEvent {
        return self.inputEvents.constSlice();
    }

    pub fn clear(self: *InputQueue) void {
        self.inputEvents.clear();
    }
};

pub const InputEvent = union(enum) {
    key: struct { windowId: ?WindowId, scancode: c_uint, mods: ModMask, pressed: bool, repeat: bool },
    mouseButton: struct { windowId: ?WindowId, button: u8, pressed: bool, x: f32, y: f32 },
    mouseMove: struct { windowId: ?WindowId, x: f32, y: f32, dx: f32, dy: f32 },
    mouseWheel: struct { windowId: ?WindowId, dx: f32, dy: f32 },
    focusChanged: struct { focusedWindowId: ?WindowId },
};
