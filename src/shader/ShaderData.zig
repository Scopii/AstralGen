const LoadedShader = @import("../shader/LoadedShader.zig").LoadedShader;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const ShaderInf = @import("../shader/LoadedShader.zig").ShaderInf;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const sc = @import("../.configs/shaderConfig.zig");
const std = @import("std");

pub const ShaderData = struct {
    shaders: LinkedMap(LoadedShader, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shadersToCompile: LinkedMap(ShaderInf, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

    rootPath: []u8 = &[_]u8{},
    shaderPath: []const u8 = &[_]u8{},
    shaderOutputPath: []const u8 = &[_]u8{},
};
