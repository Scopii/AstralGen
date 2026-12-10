const TextureStringLink = @import("../../../renderGraph/components.zig").TextureStringLink;
const BufferStringLink = @import("../../../renderGraph/components.zig").BufferStringLink;
const TextureLink = @import("../../../renderGraph/components.zig").TextureLink;
const BufferLink = @import("../../../renderGraph/components.zig").BufferLink;
const RenderStateUnion = @import("../pass/RenderState.zig").RenderStateUnion;
const DepthStencilAttSlot = @import("AttachmentUse.zig").DepthStencilAttSlot;
const DepthStencilAttFill = @import("AttachmentUse.zig").DepthStencilAttFill;
const FixedList = @import("../../../.structures/FixedList.zig").FixedList;
const ClearDepthStencil = @import("AttachmentUse.zig").ClearDepthStencil;
const PassLink = @import("../../../renderGraph/components.zig").PassLink;
const VertexBufferSlot = @import("VertexBufferUse.zig").VertexBufSlot;
const VertexBufferFill = @import("VertexBufferUse.zig").VertexBufFill;
const VertexAttribute = @import("VertexAttribute.zig").VertexAttribute;
const BufPassId = @import("../../../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../../../.configs/idConfig.zig").TexPassId;
const ShaderDef = @import("../../../shader/ShaderDef.zig").ShaderDef;
const ShaderId = @import("../../../.configs/idConfig.zig").ShaderId;
const IndexBufferSlot = @import("IndexBufferUse.zig").IndexBufSlot;
const IndexBufferFill = @import("IndexBufferUse.zig").IndexBufFill;
const RenderState = @import("../pass/RenderState.zig").RenderState;
const PassId = @import("../../../.configs/idConfig.zig").PassId;
const ColorAttSlot = @import("AttachmentUse.zig").ColorAttSlot;
const ColorAttFill = @import("AttachmentUse.zig").ColorAttFill;
const BufId = @import("../../../.configs/idConfig.zig").BufId;
const TexId = @import("../../../.configs/idConfig.zig").TexId;
const ClearColor = @import("AttachmentUse.zig").ClearColor;
const String = @import("../../../globalHelper.zig").String;
const TextureSlot = @import("TextureUse.zig").TextureSlot;
const TextureFill = @import("TextureUse.zig").TextureFill;
const rc = @import("../../../.configs/renderConfig.zig");
const BufferSlot = @import("BufferUse.zig").BufferSlot;
const BufferFill = @import("BufferUse.zig").BufferFill;
const vhE = @import("../../help/Enums.zig");
const std = @import("std");

pub const TaskOrMeshExec = struct { groupX: u32, groupY: u32, groupZ: u32 };

pub const ComputeExec = struct { groupX: u32, groupY: u32, groupZ: u32, outputTexDispatch: bool };

pub const VertexExec = struct { vertexCount: u32, instanceCount: u32, firstVertex: u32, firstInstance: u32 };

pub const VertexIndexedExec = struct { indexCount: u32, instanceCount: u32, firstIndex: u32, vertexOffset: i32, firstInstance: u32 };

pub const ComputeIndirectExecSlot = struct { indirectBuf: []const u8, indirectBufOffset: u64 = 0 };
pub const ComputeIndirectExecFill = struct { indirectBuf: BufPassId, indirectBufOffset: u64 = 0 };
pub const ComputeIndirectExec = struct { indirectBuf: BufId, indirectBufOffset: u64 = 0 };

pub const TaskOrMeshIndirectExecSlot = struct { indirectBuf: []const u8, bufOffset: u64 = 0 }; // drawCount: u32, stride: u32 missing?
pub const TaskOrMeshIndirectExecFill = struct { indirectBufId: BufPassId, bufOffset: u64 = 0 }; // drawCount: u32, stride: u32 missing?
pub const TaskOrMeshIndirectExec = struct { indirectBufId: BufId, bufOffset: u64 = 0, drawCount: u32, stride: u32 };

const BufUseKind = enum { UniformRead, StorageRead, StorageWrite, StorageReadWrite, IndirectRead };
const TextureUseKind = enum { SampledRead, StorageRead, StorageWrite, StorageReadWrite };

pub const PassExecutionFill = union(enum) {
    compute: ComputeExec,
    computeIndirect: ComputeIndirectExecFill,
    taskOrMesh: TaskOrMeshExec,
    taskOrMeshIndirect: TaskOrMeshIndirectExecFill,
    vertex: VertexExec,
    vertexIndexed: VertexIndexedExec,
};

pub const PassExecutionSlot = union(enum) {
    compute: ComputeExec,
    computeIndirect: ComputeIndirectExecSlot,
    taskOrMesh: TaskOrMeshExec,
    taskOrMeshIndirect: TaskOrMeshIndirectExecSlot,
    vertex: VertexExec,
    vertexIndexed: VertexIndexedExec,

    pub fn execCompute(passExec: ComputeExec) PassExecutionSlot {
        return .{ .compute = passExec };
    }

    pub fn execComputeIndirect(passExec: ComputeIndirectExecSlot) PassExecutionSlot {
        return .{ .computeIndirect = passExec };
    }

    pub fn execVertex(passExec: VertexExec) PassExecutionSlot {
        return .{ .vertex = passExec };
    }

    pub fn execVertexIndexed(passExec: VertexIndexedExec) PassExecutionSlot {
        return .{ .vertexIndexed = passExec };
    }

    pub fn execTaskOrMesh(passExec: TaskOrMeshExec) PassExecutionSlot {
        return .{ .taskOrMesh = passExec };
    }

    pub fn execTaskOrMeshIndirect(passExec: TaskOrMeshIndirectExecSlot) PassExecutionSlot {
        return .{ .taskOrMeshIndirect = passExec };
    }
};

const AttributeCounts = struct {
    comps: u8 = 0,
    verts: u8 = 0,
    frags: u8 = 0,
    tasks: u8 = 0,
    bufAndTex: u8 = 0,
    meshForTasks: u8 = 0,
    meshOnly: u8 = 0,
    colorAtts: u8 = 0,
    depthStencilAtts: u8 = 0,
    vertBufs: u8 = 0,
    indexBufs: u8 = 0,
    vertAttributes: u8 = 0,
    renderStateChanges: u8 = 0,
};

pub const PassProperty = union(enum) {
    shaderFill: ShaderId,
    bufSlot: BufferFill,
    texSlot: TextureFill,

    colorAtt: ColorAttFill,
    depthStencilAtt: DepthStencilAttFill,

    vertexBuffer: VertexBufferFill,
    indexBuffer: IndexBufferFill,
    vertexAttribute: VertexAttribute,

    renderState: RenderStateUnion,

    texLink: TextureLink,
    bufLink: BufferLink,
    passLink: PassId,
};

pub const PassAttribute = union(enum) {
    shaderSlot: []const u8,
    bufSlot: BufferSlot,
    texSlot: TextureSlot,

    colorAtt: ColorAttSlot,
    depthStencilAtt: DepthStencilAttSlot,

    vertexBuffer: VertexBufferSlot,
    indexBuffer: IndexBufferSlot,
    vertexAttribute: VertexAttribute,

    renderState: RenderStateUnion,

    texLink: TextureStringLink,
    bufLink: BufferStringLink,
    passLink: PassLink,

    pub fn shader(shaderSlot: []const u8) PassAttribute {
        return .{ .shaderSlot = shaderSlot };
    }

    pub fn buf(bufLink: BufferStringLink, stage: vhE.PipeStage, bufUseKind: BufUseKind, shaderSlot: ?u8) PassAttribute {
        const access: vhE.PipeAccess = switch (bufUseKind) {
            .UniformRead => .UniformRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
            .IndirectRead => .IndirectRead,
        };
        return .{ .bufSlot = BufferSlot{ .buf = bufLink, .stage = stage, .access = access, .shaderSlot = if (shaderSlot) |slot| slot else null } };
    }

    pub fn tex(texLink: TextureStringLink, stage: vhE.PipeStage, texUseKind: TextureUseKind, shaderSlot: ?u8) PassAttribute {
        const layout: vhE.ImageLayout = switch (texUseKind) {
            .SampledRead => .ReadOnly,
            .StorageRead, .StorageWrite, .StorageReadWrite => .General,
        };

        const descUse: vhE.TexDescriptor = switch (texUseKind) {
            .SampledRead => .Sampled,
            .StorageRead, .StorageWrite, .StorageReadWrite => .Storage,
        };

        const access: vhE.PipeAccess = switch (texUseKind) {
            .SampledRead => .SampledRead,
            .StorageRead => .StorageRead,
            .StorageWrite => .StorageWrite,
            .StorageReadWrite => .StorageReadWrite,
        };

        return .{ .texSlot = TextureSlot{
            .tex = texLink,
            .stage = stage,
            .access = access,
            .layout = layout,
            .shaderSlot = if (shaderSlot) |slot| slot else null,
            .descUse = descUse,
        } };
    }

    pub fn texDep(texLink: TextureStringLink) PassAttribute {
        return .{ .texLink = texLink };
    }

    pub fn bufDep(bufLink: BufferStringLink) PassAttribute {
        return .{ .bufLink = bufLink };
    }

    pub fn passDep(passLink: PassLink) PassAttribute {
        return .{ .passLink = passLink };
    }

    pub fn color(texLink: TextureStringLink, stage: vhE.PipeStage, access: vhE.PipeAccess, clearColor: ?ClearColor) PassAttribute {
        return .{ .colorAtt = ColorAttSlot{ .tex = texLink, .stage = stage, .access = access, .layout = if (access.isReadOnly()) .ReadOnly else .Attachment, .clear = clearColor } };
    }

    pub fn depthStencil(texLink: TextureStringLink, stage: vhE.PipeStage, access: vhE.PipeAccess, clear: ?ClearDepthStencil) PassAttribute {
        return .{ .depthStencilAtt = DepthStencilAttSlot{ .tex = texLink, .stage = stage, .access = access, .layout = if (access.isReadOnly()) .ReadOnly else .Attachment, .clear = clear } };
    }

    pub fn vertexBuf(bufLink: BufferStringLink, binding: u32, stride: u32, inputRate: c_uint) PassAttribute {
        return .{ .vertexBuffer = VertexBufferSlot{ .buf = bufLink, .binding = binding, .stride = stride, .inputRate = inputRate } };
    }

    pub fn indexBuf(bufLink: BufferStringLink, indexType: c_uint) PassAttribute {
        return .{ .indexBuffer = IndexBufferSlot{ .buf = bufLink, .indexType = indexType } };
    }

    pub fn vertexAttrib(location: u32, binding: u32, format: c_uint, offset: u32) PassAttribute {
        return .{ .vertexAttribute = VertexAttribute{ .location = location, .binding = binding, .format = format, .offset = offset } };
    }

    pub fn state(stateUnion: RenderStateUnion) PassAttribute {
        return .{ .renderState = stateUnion };
    }
};

pub const Pass = struct {
    name: String(30, "PASS_NAME_MISSING"),
    renderScaling: f32,
    outputTex: ?TexPassId,
    execution: PassExecutionFill,
    passProperties: FixedList(PassProperty, rc.MAX_PASS_ATTRIBUTES) = .{},
};

pub const PassDefinition = struct {
    name: String(30, "PASS_NAME_MISSING") = .{},
    renderScaling: f32 = 1.0,
    outputTex: ?[]const u8, // Should be String!
    execution: PassExecutionSlot,
    passAttributes: FixedList(PassAttribute, rc.MAX_PASS_ATTRIBUTES) = .{},

    pub fn init(def: struct { name: []const u8, execution: PassExecutionSlot, renderScaling: f32 = 1.0, outputTex: ?[]const u8, attributes: []const PassAttribute }) PassDefinition {
        var passDef = PassDefinition{
            .outputTex = def.outputTex,
            .renderScaling = def.renderScaling,
            .execution = def.execution,
        };
        passDef.name.fill(def.name);
        std.debug.assert(def.attributes.len <= rc.MAX_PASS_ATTRIBUTES);
        passDef.passAttributes.appendSliceAssumeCapacity(def.attributes);
        return passDef;
    }

    pub fn validate(self: *const PassDefinition) !void {
        var counts = AttributeCounts{};

        for (self.passAttributes.constSlice()) |attribute| {
            switch (attribute) {
                .texLink, .bufLink, .passLink, .shaderSlot => {},

                // .shader => |shaderInf| {
                //     switch (shaderInf.typ) {
                //         .comp => counts.comps += 1,
                //         .vert => counts.verts += 1,
                //         .task => counts.tasks += 1,
                //         .meshWithTask => counts.meshForTasks += 1,
                //         .meshNoTask => counts.meshOnly += 1,
                //         .frag => counts.frags += 1,
                //     }
                // },

                .bufSlot => counts.bufAndTex += 1,
                .texSlot => counts.bufAndTex += 1,

                .colorAtt => counts.colorAtts += 1,
                .depthStencilAtt => counts.depthStencilAtts += 1,

                .vertexBuffer => counts.vertBufs += 1,
                .indexBuffer => counts.indexBufs += 1,
                .vertexAttribute => counts.vertAttributes += 1,

                .renderState => counts.renderStateChanges += 1,
            }
        }

        if (counts.renderStateChanges > 31) return error.PassDefTooManyRenderChanges;

        if (counts.bufAndTex >= 14) return error.PassDefTooManyResources;

        // switch (self.execution) {
        //     .compute => try isComputeValid(counts),
        //     .computeIndirect => try isComputeValid(counts),
        //     .taskOrMesh => try isTaskOrMeshValid(counts),
        //     .taskOrMeshIndirect => try isTaskOrMeshValid(counts),
        //     .vertex, .vertexIndexed => try isGraphicsValid(counts),
        // }
    }

    // pub fn isComputeValid(counts: AttributeCounts) !void {
    //     if (counts.comps != 1) return error.ComputePassNeedsCompShader;
    //     if (counts.verts != 0) return error.ComputePassHasVertShader;
    //     if (counts.frags != 0) return error.ComputePassHasFragShader;
    //     if (counts.tasks != 0) return error.ComputePassHasTaskShader;
    //     if (counts.meshForTasks != 0) return error.ComputePassHasMeshWithTaskShader;
    //     if (counts.meshOnly != 0) return error.ComputePassHasMeshNoTaskShader;

    //     if (counts.colorAtts != 0) return error.ComputePassHasColorAtts;
    //     if (counts.depthStencilAtts != 0) return error.ComputePassHasDepthStencilAtts;

    //     if (counts.vertBufs != 0) return error.ComputePassHasVertexBufs;
    //     if (counts.indexBufs != 0) return error.ComputePassHasIndexBufs;
    //     if (counts.vertAttributes != 0) return error.ComputePassHasVertAttributes;
    // }

    // pub fn isTaskOrMeshValid(counts: AttributeCounts) !void {
    //     if (counts.comps != 0) return error.MeshOrTaskPassHasCompShader;
    //     if (counts.verts != 0) return error.MeshOrTaskPassHasVertShader;
    //     if (counts.frags != 1) return error.MeshOrTaskPassNeedsFragShader;

    //     const isValidMesh = (counts.tasks == 0 and counts.meshForTasks == 0 and counts.meshOnly == 1);
    //     const isValidTaskMesh = (counts.tasks == 1 and counts.meshForTasks == 1 and counts.meshOnly == 0);
    //     if (isValidMesh or isValidTaskMesh) {} else return error.MeshOrTaskPassNeedsInvalidShaders;

    //     if (counts.colorAtts > 8) return error.MeshOrTaskPassHasTooManyColorAtts;
    //     if (counts.depthStencilAtts > 1) return error.MeshOrTaskPassHasTooManyDepthStencilAtts;

    //     if (counts.vertBufs != 0) return error.MeshOrTaskPassHasVertexBufs;
    //     if (counts.indexBufs != 0) return error.MeshOrTaskPassHasIndexBufs;
    //     if (counts.vertAttributes != 0) return error.MeshOrTaskPassHasVertAttributes;
    // }

    // pub fn isGraphicsValid(counts: AttributeCounts) !void {
    //     if (counts.comps != 0) return error.GraphicsPassHasCompShader;
    //     if (counts.verts != 1) return error.GraphicsPassNeedsVertShader;
    //     if (counts.frags != 1) return error.GraphicsPassNeedsFragShader;
    //     if (counts.tasks != 0) return error.GraphicsPassHasTaskShader;
    //     if (counts.meshForTasks != 0) return error.GraphicsPassHasMeshWithTaskShader;
    //     if (counts.meshOnly != 0) return error.GraphicsPassHasMeshNoTaskShader;

    //     if (counts.colorAtts > 8) return error.GraphicsPassHasTooManyColorAtts;
    //     if (counts.depthStencilAtts > 1) return error.GraphicsPassHasTooManyDepthStencilAtts;

    //     if (counts.vertBufs > 4) return error.GraphicsPassTooManyVertexBufs;
    //     if (counts.indexBufs > 1) return error.GraphicsPassHasTooManyIndexBufs;
    //     if (counts.vertAttributes > 16) return error.GraphicsPassHasTooManyVertAttributes;
    // }
};

// pub const SlotBinding = union(enum) {
//     unbound: void,
//     buf: struct { res: BufPassId, from: ?GraphPassId = null },
//     tex: struct { res: TexPassId, from: ?GraphPassId = null },
//     colorAtt: struct { res: TexPassId, from: ?GraphPassId = null, clear: ?ClearColor = null },
//     depthStencilAtt: struct { res: TexPassId, from: ?GraphPassId = null, clear: ?ClearDepthStencil = null },
// };

// pub const SlotBindInput = struct {
//     slot: []const u8,
//     binding: SlotBinding,

//     pub fn buf(slot: []const u8, res: BufPassId, from: ?GraphPassId) SlotBindInput {
//         return .{ .slot = slot, .binding = .{ .buf = .{ .res = res, .from = from } } };
//     }

//     pub fn tex(slot: []const u8, res: TexPassId, from: ?GraphPassId) SlotBindInput {
//         return .{ .slot = slot, .binding = .{ .tex = .{ .res = res, .from = from } } };
//     }

//     pub fn color(slot: []const u8, res: TexPassId, from: ?GraphPassId, clear: ?ClearColor) SlotBindInput {
//         return .{ .slot = slot, .binding = .{ .colorAtt = .{ .res = res, .from = from, .clear = clear } } };
//     }

//     pub fn depth(slot: []const u8, res: TexPassId, from: ?GraphPassId, clear: ?ClearDepthStencil) SlotBindInput {
//         return .{ .slot = slot, .binding = .{ .depthStencilAtt = .{ .res = res, .from = from, .clear = clear } } };
//     }
// };

// pub const GraphPass = struct {
//     passDefId: PassDefId,
//     bindings: [rc.MAX_PASS_SLOTS]SlotBinding = @splat(.unbound),
//     orderDeps: FixedList(GraphPassId, rc.MAX_PASS_ORDER_DEPS) = .{},

//     pub fn getOutputTex(self: *const GraphPass, passDef: *const PassDef) ?TexPassId {
//         const outIdx = passDef.outputSlotIdx orelse return null;
//         return switch (self.bindings[outIdx]) {
//             .tex => |t| t.res,
//             .colorAtt => |c| c.res,
//             else => null,
//         };
//     }
// };
