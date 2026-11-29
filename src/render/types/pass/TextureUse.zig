const TextureStringLink = @import("../../../renderGraph/components.zig").TextureStringLink;
const TextureLink = @import("../../../renderGraph/components.zig").TextureLink;
const TexId = @import("../../../.configs/idConfig.zig").TexId;
const vhE = @import("../../help/Enums.zig");

pub fn TextureRaw(comptime TexTyp: type) type {
    return struct {
        tex: TexTyp,
        stage: vhE.PipeStage = .TopOfPipe,
        access: vhE.PipeAccess = .None,
        layout: vhE.ImageLayout,
        descUse: vhE.TexDescriptor,
        shaderSlot: ?u32 = null,

        pub fn swapTex(self: @This(), newTex: anytype) TextureRaw(@TypeOf(newTex)) {
            return .{ .tex = newTex, .stage = self.stage, .access = self.access, .layout = self.layout, .descUse = self.descUse, .shaderSlot = self.shaderSlot };
        }
    };
}

pub const TextureSlot = TextureRaw(TextureStringLink);
pub const TextureFill = TextureRaw(TextureLink);
