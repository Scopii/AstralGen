const AlignedShaderData = @import("../../shader/ShaderData.zig").AlignedShaderData;
const LinkedMap = @import("../../.structures/LinkedMap.zig").LinkedMap;
const ShaderDef = @import("../../shader/ShaderDef.zig").ShaderDef;
const ShaderId = @import("../../.configs/idConfig.zig").ShaderId;
const ResourceMan = @import("ResourceMan.zig").ResourceMan;
const Shader = @import("../types/base/Shader.zig").Shader;
const sc = @import("../../.configs/shaderConfig.zig");
const Context = @import("Context.zig").Context;
const vk = @import("../../.modules/vk.zig").c;
const std = @import("std");

pub const ShaderMan = struct {
    gpi: vk.VkDevice,
    shaders: LinkedMap(Shader, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

    pub fn init(context: *const Context) !ShaderMan {
        return .{ .gpi = context.gpi };
    }

    pub fn deinit(self: *ShaderMan) void {
        const gpi = self.gpi;
        for (self.shaders.getItems()) |*shader| shader.deinit(gpi);
    }

    pub fn isShaderIdUsed(self: *ShaderMan, shaderId: ShaderId) bool {
        return self.shaders.isKeyUsed(shaderId);
    }

    pub fn createShaders(self: *ShaderMan, shaderId: ShaderId, shaderDef: ShaderDef, data: AlignedShaderData, resMan: *const ResourceMan) !void {
        const shaderObj = try Shader.init(self.gpi, shaderDef, data, resMan);
        const name = shaderDef.spvFile;

        if (self.shaders.isKeyUsed(shaderId) == true) {
            self.shaders.getPtrByKey(shaderId).*.deinit(self.gpi);
            std.debug.print("Shader {} updated ({s})\n", .{ shaderId.val(), name });
        } else std.debug.print("Shader {} created ({s})\n", .{ shaderId.val(), name });
        self.shaders.upsert(shaderId, shaderObj);
    }

    pub fn getShaders(self: *ShaderMan, shaderIds: []const ShaderId) [8]Shader {
        var shaders: [8]Shader = undefined;
        for (0..shaderIds.len) |i| {
            shaders[i] = self.shaders.getByKey(shaderIds[i]);
        }
        return shaders;
    }
};
