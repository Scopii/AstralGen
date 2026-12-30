const FixedList = @import("FixedList.zig").FixedList;
const KeyPool = @import("KeyPool.zig").KeyPool;
const std = @import("std");

pub fn AtomicIdPool(comptime IdT: type) type {
    return struct {
        const Self = @This();
        lock: std.atomic.Value(bool) = .init(false),
        pool: KeyPool(IdT.Backing, IdT.MAX) = .{},
        inUse: [IdT.MAX]bool = @splat(false),
        pendingFree: FixedList(IdT, IdT.MAX) = .{},

        inline fn acquire(self: *Self) void {
            while (self.lock.swap(true, .acquire)) std.atomic.spinLoopHint();
        }

        inline fn release(self: *Self) void {
            self.lock.store(false, .release);
        }

        pub fn reserve(self: *Self) !IdT {
            self.acquire();
            defer self.release();
            const raw = self.pool.tryReserveKey() orelse return error.IdPoolFull;
            self.inUse[raw] = true;
            return IdT.id(raw);
        }

        pub fn deferFree(self: *Self, id: IdT) void {
            self.acquire();
            defer self.release();
            const raw = id.val();
            if (!self.inUse[raw]) @panic("AtomicIdPool: double free");
            self.inUse[raw] = false;
            self.pendingFree.appendAssumeCapacity(id);
        }

        // Called ONCE at the frame sync barrier (no lock contention).
        pub fn flushFrees(self: *Self) void {
            for (self.pendingFree.constSlice()) |id| self.pool.freeKey(id.val());
            self.pendingFree.clear();
        }
    };
}
