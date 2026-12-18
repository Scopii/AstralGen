const sc = @import("../../../.configs/shaderConfig.zig");
const vk = @import("../../../.modules/vk.zig").c;
const p = @import("../passImport.zig");

pub const quantCompPass = p.PassDefinition.init(.{
    .name = "QuantComp",
    .outputTex = null,
    .execution = .execCompute(.{ .groupX = 1, .groupY = 1, .groupZ = 1, .outputTexDispatch = false }),
    .attributes = &.{
        p.PassAttrib.shader("QuantComp"),
        //
        p.PassAttrib.buf(.{ .in = "QuantIndirectSB" }, .Compute, .StorageReadWrite, 0),
        p.PassAttrib.buf(.{ .in = "EntitySB" }, .Compute, .StorageRead, 1),
    },
});
