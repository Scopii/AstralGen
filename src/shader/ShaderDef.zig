const VertexAttribute = @import("../render/types/pass/VertexAttribute.zig").VertexAttribute;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const rc = @import("../.configs/renderConfig.zig");
const vk = @import("../.modules/vk.zig").c;
const vhE = @import("../render/help/Enums.zig");
const std = @import("std");

pub const ShaderDef = struct {
    typ: vhE.ShaderStage,
    shaderFilePath: []const u8,
    spvFile: []const u8,

    pub fn init(typ: vhE.ShaderStage, shaderFilePath: []const u8, spvFile: []const u8) ShaderDef {
        return ShaderDef{
            .typ = typ,
            .shaderFilePath = shaderFilePath,
            .spvFile = spvFile,
        };
    }
};
