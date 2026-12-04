const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ShaderDef = @import("ShaderDef.zig").ShaderDef;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const sc = @import("../.configs/shaderConfig.zig");
const std = @import("std");

pub const AlignedShaderData = []align(@alignOf(u32)) u8;

pub const ShaderData = struct {
    shaders: SimpleMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shadersToCompile: SimpleMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shaderTimeStamps: SimpleMap(i128, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shaderData: SimpleMap(AlignedShaderData, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

    rootPath: []u8 = &[_]u8{},
    shaderPath: []const u8 = &[_]u8{},
    shaderOutputPath: []const u8 = &[_]u8{},
};
