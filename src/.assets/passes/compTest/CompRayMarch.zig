const sc = @import("../../../.configs/shaderConfig.zig");
const vk = @import("../../../.modules/vk.zig").c;
const p = @import("../passImport.zig");

pub const compRayMarchPass = p.PassDefinition.init(.{
    .name = "CompRayMarch",
    .outputTex = "RayMarchTex",
    .execution = .execCompute(.{ .groupX = 8, .groupY = 8, .groupZ = 1, .outputTexDispatch = true }),
    .attributes = &.{
        p.PassAttrib.shader("CompRayMarch"),
        //
        p.PassAttrib.buf(.{ .in = "EntitySB" }, .Compute, .StorageRead, 0),
        p.PassAttrib.buf(.{ .in = "MainCamUB" }, .Compute, .UniformRead, 1),
        p.PassAttrib.buf(.{ .in = "ReadbackSB" }, .Compute, .StorageWrite, 3),
        p.PassAttrib.tex(.{ .in = "RayMarchTex" }, .Compute, .StorageWrite, 2),
        p.PassAttrib.tex(.{ .in = "TestTileTex" }, .Compute, .SampledRead, 4),
    },
});
