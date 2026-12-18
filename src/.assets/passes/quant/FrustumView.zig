const sc = @import("../../../.configs/shaderConfig.zig");
const vk = @import("../../../.modules/vk.zig").c;
const p = @import("../passImport.zig");

pub const frustumViewPass = p.PassDefinition.init(.{
    .name = "FrustumView",
    .outputTex = "DebugPlaneTex",
    .execution = .execTaskOrMesh(.{ .groupX = 1, .groupY = 1, .groupZ = 1 }),
    .attributes = &.{
        p.PassAttrib.shader("FrustumMesh"),
        p.PassAttrib.shader("QuantFrag"),
        //
        p.PassAttrib.color(.{ .in = "DebugPlaneTex", .from = "QuantPlaneDebug" }, .ColorAtt, .ColorAttReadWrite, null), // .{ .R = 0.0, .G = 0.0, .B = 0.0, .A = 0.0 }
        p.PassAttrib.depthStencil(.{ .in = "DebugPlaneDepthTex", .from = "QuantPlaneDebug" }, .EarlyAndLateFragTest, .DepthStencilReadWrite, null), // Depth Barrier STILL in use!
        //
        p.PassAttrib.buf(.{ .in = "MainCamUB" }, .Mesh, .UniformRead, 0),
        p.PassAttrib.buf(.{ .in = "DebugCamUB" }, .Mesh, .UniformRead, 1),
        //
        p.PassAttrib.state(.{ .depthTest = .False }), // Depth Currently not in Use
        p.PassAttrib.state(.{ .depthWrite = .False }), // Depth Currently not in Use
        p.PassAttrib.state(.{ .lineWidth = 2.0 }),
    },
});
