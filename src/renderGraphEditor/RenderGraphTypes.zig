// const FixedList = @import("../.structures/FixedList.zig").FixedList;
// const String = @import("../globalHelper.zig").String;

// const rc = @import("../.configs/renderConfig.zig");
// const sc = @import("../.configs/shaderConfig.zig");
// const ic = @import("../.configs/idConfig.zig");
// const std = @import("std");

// const PassId = ic.PassId;
// const BufPassId = ic.BufPassId;
// const TexPassId = ic.TexPassId;
// const ShaderId = ic.ShaderId;
// const ViewportId = ic.ViewportId;
// const WindowId = ic.WindowId;

// const ShareMode = @import("BaseTypes.zig").ShareMode;
// const MemUsage = @import("BaseTypes.zig").MemUsage;
// const BufferType = @import("BaseTypes.zig").BufferType;
// const UpdateType = @import("BaseTypes.zig").UpdateType;
// const ResizeType = @import("BaseTypes.zig").ResizeType;
// const TexFormat = @import("BaseTypes.zig").TexFormat;
// const TexUsage = @import("BaseTypes.zig").TexUsage;

// const NAME_CAP = 30;

// pub const NameStr = String(NAME_CAP, "");

// pub const BufferDef = struct {
//     name: NameStr = .{},
//     posX: f32,
//     posY: f32,

//     share: ShareMode = .transient,
//     mem: MemUsage = .Gpu,
//     typ: BufferType = .Storage,
//     elementSize: u32 = 4,
//     len: u32 = 1,
//     update: UpdateType = .Rarely,
//     resize: ResizeType = .Block,
// };

// pub const TextureDef = struct {
//     name: NameStr = .{},
//     posX: f32,
//     posY: f32,

//     share: ShareMode = .transient,
//     mem: MemUsage = .Gpu,
//     format: TexFormat = .Color16,
//     width: u32 = 16,
//     height: u32 = 9,
//     depth: u32 = 1,
//     fitPass: bool = true,
//     update: UpdateType = .Rarely,
//     resize: ResizeType = .Block,
//     usage: TexUsage = .{},
// };

// pub const PassLink = union(enum) {
//     // MISSING
//     buf: struct { index: u8, id: BufPassId },
//     tex: struct { index: u8, id: TexPassId },
// };

// pub const TaskMeshExec = struct { taskShaderId: ?ShaderId = null, meshShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, groupX: u32 = 1, groupY: u32 = 1, groupZ: u32 = 1 };
// pub const MeshExec = struct { meshShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, groupX: u32 = 1, groupY: u32 = 1, groupZ: u32 = 1 };
// pub const ComputeExec = struct { compShaderId: ?ShaderId = null, groupX: u32 = 1, groupY: u32 = 1, groupZ: u32 = 1, outputTexDispatch: bool = false };

// pub const VertexExec = struct { vertexShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, vertexCount: u32 = 3, instanceCount: u32 = 1, firstVertex: u32 = 0, firstInstance: u32 = 0 };
// pub const VertexIndexedExec = struct { vertexShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, indexCount: u32 = 3, instanceCount: u32 = 1, firstIndex: u32 = 0, vertexOffset: i32 = 0, firstInstance: u32 = 0 };

// pub const ComputeIndirectExec = struct { compShaderId: ?ShaderId = null, indirectBuf: ?BufPassId = null, indirectBufOffset: u64 = 0 };
// pub const MeshIndirectExec = struct { meshShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, indirectBuf: ?BufPassId = null, indirectBufOffset: u64 = 0 };
// pub const TaskMeshIndirectExec = struct { taskShaderId: ?ShaderId = null, meshShaderId: ?ShaderId = null, fragShaderId: ?ShaderId = null, indirectBuf: ?BufPassId = null, indirectBufOffset: u64 = 0 };

// pub const PassExec = union(enum) {
//     taskMesh: TaskMeshExec,
//     mesh: MeshExec,
//     compute: ComputeExec,
//     vertex: VertexExec,
//     vertexIndexed: VertexIndexedExec,
//     computeIndirect: ComputeIndirectExec,
//     meshIndirect: MeshIndirectExec,
//     taskMeshIndirect: TaskMeshIndirectExec,
// };

// pub const BufSlot = struct {};
// pub const TexSlot = struct {};
// pub const ColorAttSlot = struct {};
// pub const DepthStencilAttSlot = struct {};
// pub const VertexBufSlot = struct {};
// pub const IndexBufSlot = struct {};
// pub const VertexAttrib = struct {};

// pub const PassSlots = union(enum) {
//     buf: BufSlot,
//     tex: TexSlot,
//     colorAtt: ColorAttSlot,
//     depthStencilAtt: DepthStencilAttSlot,
//     vertexBuf: VertexBufSlot,
//     indexBuf: IndexBufSlot,
//     vertexAttrib: VertexAttrib,
// };

// pub const PassNode = struct {
//     name: NameStr = .{},
//     posX: f32,
//     posY: f32,

//     renderScaling: f32 = 1.0,
//     execution: ?PassExec = null,
//     slots: FixedList(PassSlots, rc.PASS_LINK_MAX) = .{},
//     filledSlots: FixedList(PassLink, rc.PASS_LINK_MAX) = .{},
// };

// pub const ViewportLink = union(enum) {
//     tex: struct { index: u8, id: TexPassId },

//     //(compositing Viewports to Viewports, requires significant graph changes, later!)
//     //viewport: struct {index: u8, id: ViewportId},
// };

// pub const ViewportNode = struct {
//     name: NameStr = .{},
//     posX: f32,
//     posY: f32,

//     renderCam: ?BufPassId = null, // TEMPORARY!
//     viewCam: ?BufPassId = null, // TEMPORARY!

//     // Needs no OpenSlot list because all connext to same Input
//     filledSlots: FixedList(ViewportLink, rc.VIEWPORT_LINK_MAX) = .{},
// };

// pub const WindowLink = union(enum) {
//     viewport: struct { index: u8, id: ViewportId },
// };

// pub const WindowNode = struct {
//     name: NameStr = .{},
//     posX: f32,
//     posY: f32,

//     width: u32 = 880,
//     height: u32 = 495,
//     x: i32 = 60,
//     y: i32 = 60,
//     resizable: bool = true,

//     // Needs no OpenSlot list because all connext to same Input
//     filledSlots: FixedList(WindowLink, rc.WINDOW_LINK_MAX) = .{},
// };
