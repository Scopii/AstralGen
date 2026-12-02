const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const vkE = @import("../render/help/Enums.zig");

pub const ShaderInf = struct {
    typ: vkE.ShaderStage,
    file: []const u8,
    spvFile: []const u8,

    pub fn init(typ: vkE.ShaderStage, file: []const u8, spvFile: []const u8) ShaderInf {
        return .{ .typ = typ, .file = file, .spvFile = spvFile };
    }
};
