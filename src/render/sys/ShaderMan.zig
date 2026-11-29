const LoadedShader = @import("../../shader/LoadedShader.zig").LoadedShader;
const LinkedMap = @import("../../.structures/LinkedMap.zig").LinkedMap;
const ShaderId = @import("../../.configs/idConfig.zig").ShaderId;
const shaderCon = @import("../../.configs/shaderConfig.zig");
const ResourceMan = @import("ResourceMan.zig").ResourceMan;
const Shader = @import("../types/base/Shader.zig").Shader;
const Context = @import("Context.zig").Context;
const vk = @import("../../.modules/vk.zig").c;
const std = @import("std");

pub const ShaderMan = struct {
    gpi: vk.VkDevice,
    shaders: LinkedMap(Shader, shaderCon.SHADER_MAX, u8, shaderCon.SHADER_MAX) = .{},

    pub fn init(context: *const Context) !ShaderMan {
        return .{ .gpi = context.gpi };
    }

    pub fn deinit(self: *ShaderMan) void {
        const gpi = self.gpi;
        for (self.shaders.getItems()) |*shader| shader.deinit(gpi);
    }

    pub fn isShaderIdUsed(self: *ShaderMan, shaderId: u8) bool {
        return self.shaders.isKeyUsed(shaderId);
    }

    pub fn createShaders(self: *ShaderMan, loadedShaders: []const LoadedShader, resMan: *const ResourceMan) !void {
        for (loadedShaders) |loadedShader| {
            const shaderObj = try Shader.init(self.gpi, loadedShader, resMan);
            const id = loadedShader.shaderInf.id.val();
            const name = loadedShader.shaderInf.spvFile;

            if (self.shaders.isKeyUsed(id) == true) {
                self.shaders.getPtrByKey(id).*.deinit(self.gpi);
                std.debug.print("Shader {} updated ({s})\n", .{ id, name });
            } else std.debug.print("Shader {} created ({s})\n", .{ id, name });
            self.shaders.upsert(id, shaderObj);
        }
    }

    pub fn getShaders(self: *ShaderMan, shaderIds: []const ShaderId) [8]Shader {
        var shaders: [8]Shader = undefined;
        for (0..shaderIds.len) |i| {
            shaders[i] = self.shaders.getByKey(shaderIds[i].val());
        }
        return shaders;
    }
};