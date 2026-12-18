const sc = @import("../../../.configs/shaderConfig.zig");
const vk = @import("../../../.modules/vk.zig").c;
const p = @import("../passImport.zig");

pub const depthViewPass = p.PassDefinition.init(.{
    .name = "DepthView",
    .outputTex = "DepthViewTex",
    .renderScaling = 2.0,
    .execution = .execCompute(.{ .groupX = 8, .groupY = 8, .groupZ = 1, .outputTexDispatch = true }),
    .attributes = &.{
        p.PassAttrib.shader("DepthViewComp"),
        //
        p.PassAttrib.buf(.{ .in = "MainCamUB", .from = null }, .Compute, .UniformRead, 3),
        p.PassAttrib.tex(.{ .in = "DepthViewTex", .from = null }, .Compute, .StorageWrite, 0),
        p.PassAttrib.tex(.{ .in = "DebugGridDepthTex", .from = "EditorGridGridDebug" }, .Compute, .SampledRead, 1),
    },
});
