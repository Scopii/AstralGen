const AtomicIdPool = @import("../.structures/AtomicIdPool.zig").AtomicIdPool;
const ic = @import("../.configs/idConfig.zig");

pub const IdAllocator = struct {
    shaderInputPool: AtomicIdPool(ic.ShaderInputId) = .{},
    shaderDefPool: AtomicIdPool(ic.ShaderId) = .{},
    passInputPool: AtomicIdPool(ic.PassInputId) = .{},
    passDefPool: AtomicIdPool(ic.PassDefId) = .{},

    pub fn flushAll(self: *IdAllocator) void {
        self.shaderInputPool.flushFrees();
        self.shaderDefPool.flushFrees();
        self.passInputPool.flushFrees();
        self.passDefPool.flushFrees();
    }
};
