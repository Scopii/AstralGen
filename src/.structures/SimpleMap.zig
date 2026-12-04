const std = @import("std");

fn FindSmallestIntType(number: usize) type {
    return std.math.IntFittingRange(0, number);
}

pub fn SimpleMap(comptime ItemType: type, comptime capacity: u32, comptime keyType: type, comptime keyMax: u32) type {
    const keyRange = keyMax + 1;
    const sentinel = keyRange;
    const smallKeyType = FindSmallestIntType(sentinel);
    const indexType = FindSmallestIntType(capacity + 1);

    const RawKey = switch (@typeInfo(keyType)) {
        .@"enum" => |e| e.tag_type,
        .int => keyType,
        else => @compileError("SimpleMap: keyType must be an int or enum(int)"),
    };

    comptime {
        if (@typeInfo(RawKey).int.signedness != .unsigned) @compileError("SimpleMap: keyType must be unsigned");
        if (keyMax > std.math.maxInt(RawKey)) @compileError("MapArray: keyMax must fit in keyType");
        if (keyRange < capacity) @compileError("LinkedMap: keyRange (keyMax+1) must be >= capacity so smallKeyType can hold indices");
    }

    return struct {
        const Self = @This();
        len: indexType = 0,

        keys: [keyRange]smallKeyType = .{sentinel} ** keyRange,
        items: [capacity]ItemType = undefined,

        inline fn toRaw(key: keyType) RawKey {
            return if (@typeInfo(keyType) == .@"enum") @intFromEnum(key) else key;
        }

        pub fn upsert(self: *Self, key: keyType, item: ItemType) void {
            const raw = toRaw(key);
            if (self.keys[raw] == sentinel) {
                // Insert
                const index = self.len;
                self.keys[raw] = index;
                self.items[index] = item;
                self.len += 1;
            } else {
                // Update
                const index = self.keys[raw];
                self.items[index] = item;
            }
        }

        // Slot Map Functions (Changed in LinkedMap):

        pub fn swapKeys(self: *Self, key1: keyType, key2: keyType) void {
            const castedKey1: smallKeyType = @intCast(toRaw(key1));
            const castedKey2: smallKeyType = @intCast(toRaw(key2));

            const index1 = self.keys[castedKey1];
            self.keys[castedKey1] = self.keys[castedKey2];
            self.keys[castedKey2] = index1;
        }

        pub fn link(self: *Self, index: u32, key: keyType) void {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            self.keys[castedKey] = @intCast(index);
        }

        pub fn unlink(self: *Self, key: keyType) void {
            self.keys[@as(usize, @intCast(toRaw(key)))] = sentinel;
        }

        // Slot Map Base Functionality:

        pub fn insert(self: *Self, key: keyType, item: ItemType) void {
            std.debug.assert(self.len < capacity);
            const castedKey: smallKeyType = @intCast(toRaw(key));
            std.debug.assert(self.keys[castedKey] == sentinel);
            const index = self.len;

            self.keys[castedKey] = index;
            self.items[index] = item;
            self.len += 1;
        }

        pub fn clear(self: *Self) void {
            self.len = 0;
            @memset(&self.keys, sentinel);
        }

        pub fn append(self: *Self, item: ItemType) void {
            std.debug.assert(self.slotMap.getLen() < capacity);
            self.items[self.len] = item;
            self.len += 1;
        }

        // Direct Function Mappings:

        pub fn update(self: *Self, key: keyType, item: ItemType) void {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            std.debug.assert(self.keys[castedKey] != sentinel);
            const index = self.keys[castedKey];
            self.items[index] = item;
        }

        pub fn isKeyUsed(self: *const Self, key: keyType) bool {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            return self.keys[castedKey] != sentinel;
        }

        pub inline fn isKeyValid(_: *const Self, key: keyType) bool {
            return toRaw(key) < keyRange;
        }

        pub inline fn isIndexUsed(self: *const Self, index: u32) bool {
            return index < self.len;
        }

        pub inline fn isFull(self: *const Self) bool {
            return self.len >= capacity;
        }

        pub inline fn getItems(self: *Self) []ItemType {
            return self.items[0..self.len];
        }

        pub inline fn getConstItems(self: *const Self) []const ItemType {
            return self.items[0..self.len];
        }

        pub inline fn getByKey(self: *const Self, key: keyType) ItemType {
            std.debug.assert(self.keys[toRaw(key)] != sentinel);
            return self.items[self.keys[toRaw(key)]];
        }

        pub inline fn getByKeySave(self: *const Self, key: keyType) ?ItemType {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            if (self.keys[castedKey] == sentinel) return null;
            return self.items[self.keys[toRaw(key)]];
        }

        pub inline fn getIndexByKey(self: *const Self, key: keyType) smallKeyType {
            std.debug.assert(self.keys[toRaw(key)] != sentinel);
            return self.keys[toRaw(key)];
        }

        pub inline fn getIndexByKeySave(self: *const Self, key: keyType) ?smallKeyType {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            if (self.keys[castedKey] == sentinel) return null;
            return self.keys[castedKey];
        }

        pub inline fn getPtrByKey(self: *Self, key: keyType) *ItemType {
            std.debug.assert(self.keys[toRaw(key)] != sentinel);
            return &self.items[self.keys[toRaw(key)]];
        }

        pub inline fn getPtrByKeySave(self: *Self, key: keyType) ?*ItemType {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            const index = self.keys[castedKey];
            return if (index == sentinel) null else &self.items[index];
        }

        pub inline fn getConstPtrByKey(self: *const Self, key: keyType) *const ItemType {
            std.debug.assert(self.keys[toRaw(key)] != sentinel);
            return &self.items[self.keys[toRaw(key)]];
        }

        pub inline fn getConstPtrByKeySave(self: *const Self, key: keyType) ?*const ItemType {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            const index = self.keys[castedKey];
            return if (index == sentinel) null else &self.items[index];
        }

        pub inline fn getByIndex(self: *const Self, index: u32) ItemType {
            std.debug.assert(index < self.len);
            return self.items[index];
        }

        pub inline fn getByIndexSave(self: *const Self, index: u32) ?ItemType {
            std.debug.assert(index < self.len);
            return if (self.isIndexUsed(index)) self.items[index] else null;
        }

        pub inline fn getPtrByIndex(self: *Self, index: u32) *ItemType {
            std.debug.assert(index < self.len);
            return &self.items[index];
        }

        pub inline fn getPtrByIndexSave(self: *Self, index: u32) ?*ItemType {
            std.debug.assert(index < self.len);
            return if (self.isIndexUsed(index)) &self.items[index] else null;
        }

        pub inline fn getConstPtrByIndex(self: *const Self, index: u32) *const ItemType {
            std.debug.assert(index < self.len);
            return &self.items[index];
        }

        pub inline fn getConstPtrByIndexSave(self: *const Self, index: u32) ?*const ItemType {
            std.debug.assert(index < self.len);
            return if (self.isIndexUsed(index)) &self.items[index] else null;
        }

        pub inline fn getLen(self: *const Self) u32 {
            return self.len;
        }
    };
}
