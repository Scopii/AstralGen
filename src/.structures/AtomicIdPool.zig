const FixedList = @import("KeyPool.zig").FixedList; 
const KeyPool = @import("KeyPool.zig").KeyPool; 
const std = @import("std");


pub fn AtomicIdPool(comptime IdT: type) type {
    return struct {
        const Self = @This();
        mutex: std.Thread.Mutex = .{},
        pool: KeyPool(IdT.Backing, IdT.MAX) = .{},
        inUse: std.StaticBitSet(IdT.MAX) = .initEmpty(),
        pendingFree: FixedList(IdT, IdT.MAX) = .{},

        pub fn reserve(self: *Self) !IdT {
            self.mutex.lock();
            defer self.mutex.unlock();
            const raw = self.pool.tryReserveKey() orelse return error.IdPoolFull;
            self.inUse.set(raw);
            return IdT.id(raw);
        }

        pub fn deferFree(self: *Self, id: IdT) void {
            self.mutex.lock();
            defer self.mutex.unlock();
            const raw = id.val();
            if (!self.inUse.isSet(raw)) @panic("AtomicIdPool: double free");
            self.inUse.unset(raw);
            self.pendingFree.appendAssumeCapacity(id);
        }

        // Called ONCE at the frame sync barrier (no lock contention).
        pub fn flushFrees(self: *Self) void {
            for (self.pendingFree.constSlice()) |id| self.pool.freeKey(id.val());
            self.pendingFree.clear();
        }
    };
}
