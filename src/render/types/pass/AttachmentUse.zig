const TextureStringLink = @import("../../../renderGraph/components.zig").TextureStringLink;
const TextureLink = @import("../../../renderGraph/components.zig").TextureLink;
const TexId = @import("../../../.configs/idConfig.zig").TexId;
const vhE = @import("../../help/Enums.zig");

pub fn Attachment(comptime TexTyp: type, comptime ClearTyp: type) type {
    return struct {
        tex: TexTyp,
        stage: vhE.PipeStage,
        access: vhE.PipeAccess,
        layout: vhE.ImageLayout,
        clear: ?ClearTyp,

        pub fn swapTex(self: @This(), newTex: anytype) Attachment(@TypeOf(newTex), ClearTyp) {
            return .{ .tex = newTex, .stage = self.stage, .access = self.access, .layout = self.layout, .clear = self.clear };
        }
    };
}

pub const ClearColor = struct { R: f32, G: f32, B: f32, A: f32 };
pub const ColorAttSlot = Attachment(TextureStringLink, ClearColor);
pub const ColorAttFill = Attachment(TextureLink, ClearColor);

pub const ClearDepthStencil = struct { depth: ?f32 = null, stencil: ?u32 = null };
pub const DepthStencilAttSlot = Attachment(TextureStringLink, ClearDepthStencil);
pub const DepthStencilAttFill = Attachment(TextureLink, ClearDepthStencil);
