const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const vkE = @import("../render/help/Enums.zig");

pub const ShaderDef = struct {
    typ: vkE.ShaderStage,
    shaderFilePath: []const u8,
    spvFile: []const u8,

    pub fn init(typ: vkE.ShaderStage, shaderFilePath: []const u8, spvFile: []const u8) ShaderDef {
        return .{ .typ = typ, .shaderFilePath = shaderFilePath, .spvFile = spvFile };
    }
};
