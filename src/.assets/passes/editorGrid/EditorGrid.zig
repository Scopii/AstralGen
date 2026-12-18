const sc = @import("../../../.configs/shaderConfig.zig");
const vk = @import("../../../.modules/vk.zig").c;
const p = @import("../passImport.zig");

pub const editorGridGridDebugPass = p.PassDefinition.init(.{
    .name = "EditorGridGridDebug",
    .outputTex = "DebugGridTex",
    .execution = .execTaskOrMesh(.{ .groupX = 1, .groupY = 1, .groupZ = 1 }),
    .attributes = &.{
        p.PassAttrib.shader("EditorGridMesh"),
        p.PassAttrib.shader("EditorGridFrag"),
        //
        p.PassAttrib.color(.{ .in = "DebugGridTex", .from = "QuantGridDebug" }, .ColorAtt, .ColorAttReadWrite, null), //.{ .R = 0.0, .G = 0.0, .B = 0.0, .A = 0.0 }
        p.PassAttrib.depthStencil(.{ .in = "DebugGridDepthTex", .from = "QuantGridDebug" }, .EarlyAndLateFragTest, .DepthStencilReadWrite, null),
        //
        p.PassAttrib.buf(.{ .in = "DebugCamUB" }, .Mesh, .UniformRead, 0),
        //
        p.PassAttrib.state(.{ .colorBlend = .False }),
        p.PassAttrib.state(.{ .depthTest = .True }),
        p.PassAttrib.state(.{ .depthWrite = .True }),
        p.PassAttrib.state(.{ .depthCompare = .Greater }),
        p.PassAttrib.state(.{ .cullMode = .None }),
    },
});

pub const editorGridPlaneDebugPass = p.PassDefinition.init(.{
    .name = "EditorGridPlaneDebug",
    .outputTex = "DebugPlaneTex",
    .execution = .execTaskOrMesh(.{ .groupX = 1, .groupY = 1, .groupZ = 1 }),
    .attributes = &.{
        p.PassAttrib.shader("EditorGridMesh"),
        p.PassAttrib.shader("EditorGridFrag"),
        //
        p.PassAttrib.color(.{ .in = "DebugPlaneTex", .from = "FrustumView" }, .ColorAtt, .ColorAttReadWrite, null), // .{ .R = 0.0, .G = 0.0, .B = 0.0, .A = 0.0 }
        p.PassAttrib.depthStencil(.{ .in = "DebugPlaneDepthTex", .from = "FrustumView" }, .EarlyAndLateFragTest, .DepthStencilReadWrite, null),
        //
        p.PassAttrib.buf(.{ .in = "DebugCamUB" }, .Mesh, .UniformRead, 0),
        //
        p.PassAttrib.state(.{ .colorBlend = .False }),
        p.PassAttrib.state(.{ .depthTest = .True }),
        p.PassAttrib.state(.{ .depthWrite = .True }),
        p.PassAttrib.state(.{ .depthCompare = .Greater }),
        p.PassAttrib.state(.{ .cullMode = .None }),
    },
});
