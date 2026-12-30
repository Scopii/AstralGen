const IdAdvanced = @import("../globalHelper.zig").IdAdvanced;
const Id = @import("../globalHelper.zig").Id;
const rc = @import("renderConfig.zig");
const sc = @import("shaderConfig.zig");

pub const EntityId = Id(u32, .EntityId, rc.ENTITY_MAX);

pub const WindowId = Id(u32, .WindowId, rc.MAX_WINDOW_KEYSPACE);
pub const ViewportId = Id(u8, .ViewportId, rc.MAX_VIEWPORTS);

pub const ShaderId = Id(u8, .ShaderId, sc.SHADER_MAX);

pub const TexId = Id(u16, .TexId, rc.TEX_MAX * rc.MAX_IN_FLIGHT);
pub const BufId = Id(u16, .BufId, rc.BUF_MAX * rc.MAX_IN_FLIGHT);

pub const PassId = Id(u16, .PassId, rc.PASS_MAX);
pub const BufPassId = Id(u16, .BufPassId, rc.BUF_MAX);
pub const TexPassId = Id(u16, .TexPassId, rc.TEX_MAX);

//
pub const ShaderLayoutId = Id(u16, .ShaderLayoutId, rc.SHADER_LAYOUT_MAX);
pub const ShaderInputId = Id(u16, .ShaderInputId, rc.SHADER_LAYOUT_MAX * rc.MAX_INPUTS_PER_SHADER_LAYOUT);
pub const PassInputId = Id(u16, .PassInputId, rc.PASS_MAX * rc.MAX_INPUTS_PER_PASS);
pub const PassDefId = Id(u16, .PassDefId, rc.PASS_MAX);

pub const CameraId = Id(u8, .CameraId, rc.CAMERA_MAX);

pub const BufPresetId = Id(u8, .BufPresetId, rc.BUF_MAX);
pub const TexPresetId = Id(u8, .TexPresetId, rc.TEX_MAX);

pub const BufVirtualId = Id(u16, .BufVirtualId, rc.BUF_MAX);
pub const TexVirtualId = Id(u16, .TexVirtualId, rc.TEX_MAX);

// pub const TexPassId = IdAdvanced(u16, .TexPassId, &.{
//     .{ .RayMarchInputTex, null },
//     .{ .GridTex, null },
//     .{ .GridDepthTex, null },
//     .{ .DebugGridInputTex, null },
//     .{ .DebugGridOutputTex, null },
//     .{ .DebugGridDepthTex, null },
//     .{ .DebugGridDepthOutputTex, null },
//     .{ .PlaneTex, null },
//     .{ .PlaneDepthTex, null },
//     .{ .DebugPlaneInputTex, null },
//     .{ .DebugPlaneOutputTex, null },
//     .{ .DebugPlaneOutputFrustumViewTex, null },
//     .{ .DebugPlaneDepthTex, null },
//     .{ .DepthViewTex, null },
//     .{ .TestTileTex, null },
//     .{ .ImguiFontTex, null },
//     // .{ .Swapchain, null },
// });
