const std = @import("std");
const SimpleMap = @import("SimpleMap.zig").SimpleMap;

fn FindSmallestIntType(number: usize) type {
    return std.math.IntFittingRange(0, number);
}

pub fn LinkedMap(comptime ItemType: type, comptime capacity: u32, comptime keyType: type, comptime keyMax: u32) type {
    const keyRange = keyMax + 1;
    const sentinel = keyRange;
    const smallKeyType = FindSmallestIntType(sentinel);

    const RawKey = switch (@typeInfo(keyType)) {
        .@"enum" => |e| e.tag_type,
        .int => keyType,
        else => @compileError("SimpleMap: keyType must be an int or enum(int)"),
    };

    comptime {
        if (@typeInfo(RawKey).int.signedness != .unsigned) @compileError("SimpleMap: keyType must be unsigned");
        if (keyMax < capacity) @compileError("MapArray: keyMax must be >= size");
        if (keyMax > std.math.maxInt(RawKey)) @compileError("MapArray: keyMax must fit in keyType");
        if (keyRange < capacity) @compileError("LinkedMap: keyRange (keyMax+1) must be >= capacity so smallKeyType can hold indices");
    }

    return struct {
        const Self = @This();

        slotMap: SimpleMap(ItemType, capacity, keyType, keyMax) = .{},
        links: [capacity]smallKeyType = .{sentinel} ** capacity,

        inline fn toRaw(key: keyType) RawKey {
            return if (@typeInfo(keyType) == .@"enum") @intFromEnum(key) else key;
        }

        inline fn fromRaw(raw: RawKey) keyType {
            return if (@typeInfo(keyType) == .@"enum") @enumFromInt(raw) else raw;
        }

        pub fn upsert(self: *Self, key: keyType, item: ItemType) void {
            if (self.isKeyUsed(key) == false) {
                self.insert(key, item);
            } else {
                self.update(key, item);
            }
        }

        // Functions with Changed logic:

        pub fn swapByKey(self: *Self, key1: keyType, key2: keyType) void {
            const castedKey1: smallKeyType = @intCast(toRaw(key1));
            const castedKey2: smallKeyType = @intCast(toRaw(key2));
            std.debug.assert(self.slotMap.keys[castedKey1] != sentinel);
            std.debug.assert(self.slotMap.keys[castedKey2] != sentinel);
            self.swapIndices(@intCast(self.slotMap.keys[castedKey1]), @intCast(self.slotMap.keys[castedKey2]));
        }

        pub fn relink(self: *Self, index: u32, key: keyType) void {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            const oldKey = self.links[index];

            const oldIndex = self.slotMap.keys[oldKey];
            self.links[oldIndex] = sentinel;

            if (oldKey != sentinel) self.slotMap.keys[oldKey] = sentinel;
            self.slotMap.keys[castedKey] = @intCast(index);
            self.links[index] = castedKey;
        }

        pub fn unlink(self: *Self, key: keyType) void {
            const castedKey: smallKeyType = @intCast(toRaw(key));
            const index = self.slotMap.keys[castedKey];
            if (index == sentinel) return;
            self.unlinkIndex(@intCast(index));
        }

        pub fn remove(self: *Self, key: keyType) void {
            self.removeIndex(@intCast(self.getIndexByKey(key)));
        }

        pub inline fn isLinked(self: *const Self, index: u32) bool {
            return self.links[index] != sentinel;
        }

        // Additional Logic + SlotMap Functionality:

        pub fn insert(self: *Self, key: keyType, item: ItemType) void {
            const index = self.slotMap.len;
            self.slotMap.insert(key, item);
            self.links[index] = @intCast(toRaw(key));
        }

        pub fn clear(self: *Self) void {
            self.slotMap.clear();
            @memset(&self.links, sentinel);
        }

        pub fn appendUnlinked(self: *Self, item: ItemType) void {
            self.slotMap.append(item);
        }

        // Exclusive Linked Map Functions:

        pub fn removeLast(self: *Self) void {
            const key = self.links[self.slotMap.len - 1];
            if (key != sentinel) self.slotMap.keys[key] = sentinel;

            self.links[self.slotMap.len - 1] = sentinel;
            self.slotMap.len -= 1;
        }

        pub inline fn getKeyByIndex(self: *const Self, index: u32) keyType {
            std.debug.assert(self.isLinked(index));
            return fromRaw(@intCast(self.links[index]));
        }

        pub fn swapIndices(self: *Self, index1: u32, index2: u32) void {
            if (index1 == index2) return;
            const tempItem = self.slotMap.items[index1];
            self.slotMap.items[index1] = self.slotMap.items[index2];
            self.slotMap.items[index2] = tempItem;

            const tempLink = self.links[index1];
            self.links[index1] = self.links[index2];
            self.links[index2] = tempLink;

            if (self.links[index1] != sentinel) self.slotMap.keys[self.links[index1]] = @intCast(index1);
            if (self.links[index2] != sentinel) self.slotMap.keys[self.links[index2]] = @intCast(index2);
        }

        pub fn removeIndex(self: *Self, index: u32) void {
            const keyIndex = self.links[index];
            if (keyIndex != sentinel) self.slotMap.keys[keyIndex] = sentinel;

            const lastIndex = self.slotMap.len - 1;
            self.slotMap.len -= 1;

            if (index != lastIndex) {
                const lastKey = self.links[lastIndex];
                // Move last item to removed position
                self.slotMap.items[index] = self.slotMap.items[lastIndex];
                self.links[index] = lastKey;
                // Update key mapping if last item has a key
                if (lastKey != sentinel) self.slotMap.keys[lastKey] = @intCast(index);
            }
            self.links[lastIndex] = sentinel;
        }

        pub fn unlinkIndex(self: *Self, index: u32) void {
            const key = self.links[index];
            if (key != sentinel) {
                self.slotMap.keys[key] = sentinel;
                self.links[index] = sentinel;
            }
        }

        // Direct Function Mappings:

        pub fn update(self: *Self, key: keyType, item: ItemType) void {
            self.slotMap.update(key, item);
        }

        pub fn isKeyUsed(self: *const Self, key: keyType) bool {
            return self.slotMap.isKeyUsed(key);
        }

        pub inline fn isKeyValid(self: *const Self, key: keyType) bool {
            return self.slotMap.isKeyValid(key);
        }

        pub inline fn isIndexUsed(self: *const Self, index: u32) bool {
            return self.slotMap.isIndexUsed(index);
        }

        pub inline fn isFull(self: *const Self) bool {
            return self.slotMap.isFull();
        }

        pub inline fn getItems(self: *Self) []ItemType {
            return self.slotMap.getItems();
        }

        pub inline fn getConstItems(self: *const Self) []const ItemType {
            return self.slotMap.getConstItems();
        }

        pub inline fn getByKey(self: *const Self, key: keyType) ItemType {
            return self.slotMap.getByKey(key);
        }

        pub inline fn getByKeySave(self: *const Self, key: keyType) ?ItemType {
            return if (self.slotMap.isKeyUsed(key)) self.getByKey(key) else null;
        }

        pub inline fn getIndexByKey(self: *const Self, key: keyType) smallKeyType {
            return self.slotMap.getIndexByKey(key);
        }

        pub inline fn getIndexByKeySave(self: *const Self, key: keyType) ?smallKeyType {
            return if (self.slotMap.isKeyUsed(key)) self.slotMap.getIndexByKey(key) else null;
        }

        pub inline fn getPtrByKey(self: *Self, key: keyType) *ItemType {
            return self.slotMap.getPtrByKey(key);
        }

        pub inline fn getPtrByKeySave(self: *Self, key: keyType) ?*ItemType {
            return if (self.slotMap.isKeyUsed(key)) self.slotMap.getPtrByKey(key) else null;
        }

        pub inline fn getConstPtrByKey(self: *const Self, key: keyType) *const ItemType {
            return self.slotMap.getConstPtrByKey(key);
        }

        pub inline fn getConstPtrByKeySave(self: *const Self, key: keyType) ?*const ItemType {
            return if (self.slotMap.isKeyUsed(key)) self.slotMap.getConstPtrByKey(key) else null;
        }

        pub inline fn getByIndex(self: *const Self, index: u32) ItemType {
            return self.slotMap.getByIndex(index);
        }

        pub inline fn getByIndexSave(self: *const Self, index: u32) ?ItemType {
            return if (self.slotMap.isIndexUsed(index)) self.slotMap.getByIndex(index) else null;
        }

        pub inline fn getPtrByIndex(self: *Self, index: u32) *ItemType {
            return self.slotMap.getPtrByIndex(index);
        }

        pub inline fn getPtrByIndexSave(self: *Self, index: u32) *ItemType {
            return if (self.slotMap.isIndexUsed(index)) self.slotMap.getPtrByIndex(index) else null;
        }

        pub inline fn getConstPtrByIndex(self: *const Self, index: u32) *const ItemType {
            return self.slotMap.getConstPtrByIndex(index);
        }

        pub inline fn getConstPtrByIndexSav(self: *const Self, index: u32) ?*const ItemType {
            return if (self.slotMap.isIndexUsed(index)) self.slotMap.getConstPtrByIndex(index) else null;
        }

        pub inline fn getLen(self: *const Self) u32 {
            return self.slotMap.getLen();
        }
    };
}
