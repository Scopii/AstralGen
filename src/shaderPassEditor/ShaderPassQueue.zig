const FixedList = @import("../.structures/FixedList.zig").FixedList;
const spe = @import("ShaderPassEditor.zig");
const ic = @import("../.configs/idConfig.zig");
const std = @import("std");

pub const ShaderPassQueue = struct {
    events: FixedList(Event, 128) = .{},

    pub fn append(self: *ShaderPassQueue, event: Event) void {
        self.events.append(event) catch |err| std.debug.print("ShaderPassQueue.append failed: {}\n", .{err});
    }

    pub fn get(self: *const ShaderPassQueue) []const Event {
        return self.events.constSlice();
    }

    pub fn clear(self: *ShaderPassQueue) void {
        self.events.clear();
    }

    pub const Event = union(enum) {
        createInput: struct { id: ic.ShaderInputId, item: spe.ShaderInput },
        updateInput: struct { id: ic.ShaderInputId, item: spe.ShaderInput },
        deleteInput: ic.ShaderInputId,

        createShader: struct { id: ic.ShaderId, item: spe.ShaderDefinition },
        updateShader: struct { id: ic.ShaderId, item: spe.ShaderDefinition },
        deleteShader: ic.ShaderId,

        createPass: struct { id: ic.PassDefId, item: spe.PassDefinition },
        updatePass: struct { id: ic.PassDefId, item: spe.PassDefinition },
        deletePass: ic.PassDefId,
    };
};
