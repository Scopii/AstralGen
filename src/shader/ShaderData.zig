const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const ShaderDef = @import("ShaderDef.zig").ShaderDef;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const sc = @import("../.configs/shaderConfig.zig");
const std = @import("std");

pub const AlignedShaderData = []align(@alignOf(u32)) u8;

pub const ShaderJob = struct {
    shaderId: ShaderId,
    shaderDef: ShaderDef,
};

pub const CompileResult = struct {
    shaderId: ShaderId,
    shaderDef: ShaderDef,
    ok: bool,
};

pub const ShaderData = struct {
    shaders: SimpleMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shadersToCompile: SimpleMap(ShaderJob, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shaderTimeStamps: SimpleMap(std.Io.Timestamp, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shaderData: SimpleMap(AlignedShaderData, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
    shadersInFlight: [sc.SHADER_MAX]bool = @splat(false),

    compileGroup: std.Io.Group = .init,
    completedBuf: []CompileResult = &.{},
    completedQueue: std.Io.Queue(CompileResult) = .init(&.{}),

    shaderPath: []const u8 = &.{},
    shaderOutputPath: []const u8 = &.{},
    shaderDir: ?std.Io.Dir = null,
    shaderOutputDir: ?std.Io.Dir = null,
};
