const UnionList = @import("../.structures/UnionList.zig").UnionList;
const std = @import("std");

pub const ShaderQueue = struct {
    shaderEvents: UnionList(ShaderEvent, 127) = .{},

    pub fn append(self: *ShaderQueue, rendererEvent: ShaderEvent) void {
        self.shaderEvents.append(rendererEvent) catch |err| std.debug.print("RendererQueue.appendEvent failed: {}\n", .{err});
    }

    pub fn get(self: *ShaderQueue) []const ShaderEvent {
        return self.shaderEvents.constSlice();
    }

    pub fn clear(self: *ShaderQueue) void {
        self.shaderEvents.clear();
    }

    pub const ShaderEvent = union(enum) {
        none: void,
        // compileShader: *LoadedShader,
    };
};
