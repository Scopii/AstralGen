const std = @import("std");

pub fn String(comptime capacity: u32, comptime default: []const u8) type {
    return struct {
        const Self = @This();
        const LenType = std.math.IntFittingRange(0, capacity);

        comptime {
            if (capacity < default.len) @compileError("String Length too small to fit Default");
        }

        content: [capacity + 1]u8 = init_content: {
            var initial: [capacity + 1]u8 = undefined;
            @memcpy(initial[0..default.len], default[0..default.len]);
            initial[default.len] = 0;
            break :init_content initial;
        },
        len: LenType = @intCast(default.len),

        pub fn string(newName: []const u8) !Self {
            if (newName.len > capacity) return error.StringCantFitNewString;

            var self = Self{}; // Starts with default content
            self.len = @intCast(newName.len);
            @memcpy(self.content[0..newName.len], newName);
            self.content[self.len] = 0;
            return self;
        }

        pub fn fill(self: *Self, newString: []const u8) void {
            self.len = @intCast(@min(newString.len, capacity));
            @memcpy(self.content[0..self.len], newString[0..self.len]);
            self.content[self.len] = 0;
        }

        pub fn set(self: *Self, newString: []const u8) !void {
            if (newString.len > capacity) return error.StringCantFitNewString;
            self.len = @intCast(newString.len);
            @memcpy(self.content[0..self.len], newString[0..self.len]);
            self.content[self.len] = 0;
        }

        pub fn get(self: *const Self) []const u8 {
            return self.content[0..self.len];
        }

        pub fn getCString(self: *const Self) [:0]const u8 {
            return self.content[0..self.len :0];
        }
    };
}

pub fn Id(comptime Int: type, comptime tag: anytype, comptime max: Int) type {
    return enum(Int) {
        _,
        const IdSelf = @This();
        pub const Backing = Int;
        pub const MAX: u32 = max;
        comptime {
            _ = tag;
        }

        pub fn id(integer: Int) IdSelf {
            std.debug.assert(integer < max);
            return @fromBackingInt(integer);
        }

        pub fn val(self: IdSelf) Int {
            return @backingInt(self);
        }

        pub fn typ() type {
            return Int;
        }
    };
}

pub fn IdAdvanced(comptime Int: type, comptime tag: anytype, comptime fields: []const struct { @EnumLiteral(), ?Int }) type {
    return packed struct {
        idEnum: Enum,
        const Self = @This();
        comptime {
            _ = tag;
        }

        pub const Enum = blk: {
            var names: [fields.len][]const u8 = undefined;
            var values: [fields.len]Int = undefined;
            for (fields, 0..) |field, index| {
                names[index] = @tagName(field[0]);
                values[index] = field[1] orelse std.math.maxInt(Int) - index;
            }
            break :blk @Enum(Int, .nonexhaustive, &names, &values);
        };

        pub fn id(integer: Int) Self {
            return .{ .idEnum = @fromBackingInt(integer) };
        }

        pub fn val(self: Self) Int {
            return @backingInt(self.idEnum);
        }

        pub fn get(idEnum: Enum) Self {
            return .{ .idEnum = idEnum };
        }
    };
}
