const ShaderPassQueue = @import("ShaderPassQueue.zig").ShaderPassQueue;
const IdAllocator = @import("../core/IdAllocator.zig").IdAllocator;
const RenderState = @import("../render/types/pass/RenderState.zig").RenderState;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const spt = @import("ShaderPassTypes.zig");
const std = @import("std");

const PipeStage = spt.PipeStage;
const PipeAccess = spt.PipeAccess;
const ShaderTexAccess = spt.ShaderTexAccess;
const StorageBufAccess = spt.StorageBufAccess;
const TexDim = spt.TexDim;
const TexElemType = spt.TexElemType;
const ColorAttAccess = spt.ColorAttAccess;
const DepthStencilAttAccess = spt.DepthStencilAttAccess;
const ShaderStage = spt.ShaderStage;
const VertexInputRate = spt.VertexInputRate;
const VertexFormat = spt.VertexFormat;
const IndexType = spt.IndexType;

const ShaderId = ic.ShaderId;
const PassDefId = ic.PassDefId;
const ShaderInputId = ic.ShaderInputId;
const PassInputId = ic.PassInputId;

pub const NAME_CAP = 30;
pub const NameStr = String(NAME_CAP, "EMPTY_NAME");
pub const SHADER_INPUT_MAX = 100;
pub const SHADER_MAX = 32;
pub const PASS_DEF_MAX = rc.PASS_MAX;
pub const SHADER_INPUTS_PER_SHADER = 10;

pub const ClearDepthStencil = struct { depth: ?f32 = null, stencil: ?u32 = null };
pub const ClearColor = struct { R: f32 = 0.0, G: f32 = 0.0, B: f32 = 0.0, A: f32 = 1.0 };

// Authoring definitions hold `id: ?PassInputId = null`; ShaderPassEditorSys is the sole
// allocator/deallocator of `passInputPool` and guarantees every committed PassDefinition
// (and every derived PassSlotKey) carries a valid non-null PassInputId.

pub const IndirectBufDef = struct {
    id: ?PassInputId = null,
    bufOffset: u64 = 0,
};

pub const IndexBufDef = struct {
    id: ?PassInputId = null,
    name: NameStr = NameStr.string("IndexBuf") catch unreachable,
    access: PipeAccess = .IndexRead,
    stage: PipeStage = .IndexInput,
    indexType: IndexType = .U32,
};

pub const ColorAttDef = struct {
    id: ?PassInputId = null,
    name: NameStr = NameStr.string("Color") catch unreachable,
    access: ColorAttAccess = .ReadWrite,
    clear: ?ClearColor = null,
};

pub const DepthStencilAttDef = struct {
    id: ?PassInputId = null,
    name: NameStr = NameStr.string("Depth") catch unreachable,
    access: DepthStencilAttAccess = .ReadWrite,
    clear: ?ClearDepthStencil = null, // cleared to null when access == .ReadOnly
};

pub const GraphicsPackage = struct {
    colorAtts: FixedList(ColorAttDef, rc.MAX_COLOR_ATTS) = .{},
    depthStencilAtt: ?DepthStencilAttDef = null,
    renderState: RenderState = .{},
};

pub const VertexBufDef = struct {
    id: ?PassInputId = null,
    name: NameStr = NameStr.string("VBuf") catch unreachable,
    binding: u32 = 0,
    stride: u32 = 16,
    access: PipeAccess = .VertexAttributeRead,
    stage: PipeStage = .VertexAttributeInput,
    inputRate: VertexInputRate = .Vertex,
};

pub const VertexAttrib = struct {
    location: u32 = 0,
    binding: u32 = 0,
    format: VertexFormat = .Vec3f,
    offset: u32 = 0,
};

pub const VertexPackage = struct {
    vertexBufs: FixedList(VertexBufDef, rc.MAX_VERTEX_BUFS) = .{},
    vertexAttribs: FixedList(VertexAttrib, rc.MAX_VERTEX_ATTRIBS) = .{},
};

pub const DispatchMode = union(enum) {
    direct: struct { x: u32 = 1, y: u32 = 1, z: u32 = 1, dispatchTargetTex: ?ShaderInputId = null },
    indirect: IndirectBufDef,
};

pub const MeshDrawMode = union(enum) {
    direct: struct { x: u32 = 1, y: u32 = 1, z: u32 = 1 },
    indirect: IndirectBufDef,
};

pub const VertexDrawMode = union(enum) {
    direct: struct { vertexCount: u32 = 3, instanceCount: u32 = 1, firstVertex: u32 = 0, firstInstance: u32 = 0 },
    indexed: struct { indexCount: u32 = 3, instanceCount: u32 = 1, firstIndex: u32 = 0, vertexOffset: i32 = 0, firstInstance: u32 = 0, indexBuf: IndexBufDef = .{} },
};

// Shader slot field names match @tagName(ShaderStage) verbatim so inline-else comptime
// helpers operate on every pass variant with zero positional indices and strict stage safety.
pub const ComputePass = struct {
    comp: ?ShaderId = null,
    mode: DispatchMode = .{ .direct = .{} },
};

pub const MeshPass = struct {
    meshNoTask: ?ShaderId = null,
    frag: ?ShaderId = null,
    mode: MeshDrawMode = .{ .direct = .{} },
    gfx: GraphicsPackage = .{},
};

pub const TaskMeshPass = struct {
    task: ?ShaderId = null,
    meshWithTask: ?ShaderId = null,
    frag: ?ShaderId = null,
    mode: MeshDrawMode = .{ .direct = .{} },
    gfx: GraphicsPackage = .{},
};

pub const VertexPass = struct {
    vert: ?ShaderId = null,
    frag: ?ShaderId = null,
    mode: VertexDrawMode = .{ .direct = .{} },
    gfx: GraphicsPackage = .{},
    vtx: VertexPackage = .{},
};

pub const PassExec = union(enum) {
    compute: ComputePass,
    mesh: MeshPass,
    taskMesh: TaskMeshPass,
    vertex: VertexPass,
};

pub const PassExecKind = std.meta.Tag(PassExec);

pub const PassDefinition = struct {
    name: NameStr = .{},
    exec: PassExec,

    pub fn acceptsStage(self: *const PassDefinition, stage: ShaderStage) bool {
        return switch (self.exec) {
            inline else => |*p| switch (stage) {
                inline else => |s| comptime @hasField(@TypeOf(p.*), @tagName(s)),
            },
        };
    }

    pub fn getShader(self: *const PassDefinition, stage: ShaderStage) ?ShaderId {
        return switch (self.exec) {
            inline else => |*p| switch (stage) {
                inline else => |s| if (comptime @hasField(@TypeOf(p.*), @tagName(s))) @field(p, @tagName(s)) else null,
            },
        };
    }

    pub fn bindShader(self: *PassDefinition, stage: ShaderStage, id: ?ShaderId) bool {
        return switch (self.exec) {
            inline else => |*p| switch (stage) {
                inline else => |s| {
                    const f = @tagName(s);
                    if (comptime @hasField(@TypeOf(p.*), f)) {
                        @field(p, f) = id;
                        return true;
                    }
                    return false;
                },
            },
        };
    }

    pub fn usesShader(self: *const PassDefinition, shaderId: ShaderId) bool {
        inline for (std.enums.values(ShaderStage)) |s| {
            if (self.getShader(s) == shaderId) return true;
        }
        return false;
    }

    pub fn graphics(self: *PassDefinition) ?*GraphicsPackage {
        return switch (self.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.*), "gfx")) &p.gfx else null,
        };
    }

    pub fn graphicsConst(self: *const PassDefinition) ?*const GraphicsPackage {
        return switch (self.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.*), "gfx")) &p.gfx else null,
        };
    }

    pub fn indirectBuf(self: *PassDefinition) ?*IndirectBufDef {
        return switch (self.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.mode), "indirect"))
                (if (p.mode == .indirect) &p.mode.indirect else null)
            else
                null,
        };
    }

    pub fn indirectBufConst(self: *const PassDefinition) ?*const IndirectBufDef {
        return switch (self.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.mode), "indirect"))
                (if (p.mode == .indirect) &p.mode.indirect else null)
            else
                null,
        };
    }

    // Preserves every compatible field across exec switches (name, matching stage shaders,
    // GraphicsPackage with its PassInputIds, and direct/indirect group settings across compute/mesh/taskMesh).
    pub fn withExecKind(self: *const PassDefinition, target: PassExecKind) PassDefinition {
        if (std.meta.activeTag(self.exec) == target) return self.*;
        var next = PassDefinition{
            .name = self.name,
            .exec = switch (target) {
                .compute => .{ .compute = .{} },
                .mesh => .{ .mesh = .{} },
                .taskMesh => .{ .taskMesh = .{} },
                .vertex => .{ .vertex = .{} },
            },
        };
        inline for (std.enums.values(ShaderStage)) |s| {
            if (self.getShader(s)) |sid| _ = next.bindShader(s, sid);
        }
        if (self.graphicsConst()) |oldGfx| if (next.graphics()) |newGfx| {
            newGfx.* = oldGfx.*;
        };
        const oldDir: ?[3]u32 = switch (self.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.mode), "indirect"))
                (if (p.mode == .direct) .{ p.mode.direct.x, p.mode.direct.y, p.mode.direct.z } else null)
            else
                null,
        };
        switch (next.exec) {
            inline else => |*p| if (comptime @hasField(@TypeOf(p.mode), "indirect")) {
                if (self.indirectBufConst()) |oldInd| {
                    p.mode = .{ .indirect = oldInd.* };
                } else if (oldDir) |d| {
                    p.mode.direct.x = d[0];
                    p.mode.direct.y = d[1];
                    p.mode.direct.z = d[2];
                }
            },
        }
        return next;
    }
};

// --- Derived Pass Slots (consumed by RenderGraphEditor / RenderCompiler) ---

pub const PassSlotKey = union(enum) {
    shaderInput: ShaderInputId,
    colorAtt: PassInputId,
    depthStencilAtt: PassInputId,
    vertexBuf: PassInputId,
    indexBuf: PassInputId,
    indirectBuf: PassInputId,

    pub fn eql(a: PassSlotKey, b: PassSlotKey) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return a.rawId() == b.rawId();
    }

    pub fn rawId(self: PassSlotKey) u32 {
        return switch (self) {
            inline else => |id| id.val(),
        };
    }
};

pub const SlotKind = enum {
    uniformBuf,
    storageBuf,
    vertexBuf,
    indexBuf,
    indirectBuf,
    texSampled,
    texStorage,
    colorAtt,
    depthStencilAtt,
};

pub const PassSlot = struct {
    key: PassSlotKey,
    kind: SlotKind,
    name: NameStr,
    isWrite: bool,
};

pub const PassDefinitionSlots = struct {
    slots: FixedList(PassSlot, rc.PASS_LINK_MAX) = .{},
    hasError: bool = false,
    errorMsg: String(96, "") = .{},
};

// --- Shader Input & Shader Definition ---

pub const BufSpec = struct { slangType: String(48, "uint") = .{} };
pub const TexSpec = struct { dim: TexDim = .Tex2D, elem: TexElemType = .Float4 };

pub const ShaderInput = struct {
    name: NameStr = .{},
    spec: Spec,

    pub const Spec = union(enum) {
        uniformBuf: BufSpec,
        storageBuf: BufSpec,
        tex: TexSpec,
    };

    pub fn switchSpec(self: *ShaderInput, target: std.meta.Tag(Spec)) void {
        if (std.meta.activeTag(self.spec) == target) return;
        const prevBuf: BufSpec = switch (self.spec) {
            .uniformBuf, .storageBuf => |b| b,
            .tex => .{},
        };
        self.spec = switch (target) {
            .uniformBuf => .{ .uniformBuf = prevBuf },
            .storageBuf => .{ .storageBuf = prevBuf },
            .tex => .{ .tex = .{} },
        };
    }
};

pub const ShaderAccess = struct {
    inputId: ShaderInputId,
    access: Access,

    pub const Access = union(enum) {
        uniformRead: void,
        storage: StorageBufAccess,
        tex: ShaderTexAccess,
    };

    pub fn isWrite(self: ShaderAccess) bool {
        return switch (self.access) {
            .uniformRead => false,
            .storage => |s| s.isWrite(),
            .tex => |t| t == .StorageWrite or t == .StorageReadWrite,
        };
    }
};

pub const ShaderDefinition = struct {
    name: NameStr = .{},
    stage: ShaderStage = .comp,
    shaderFilePath: String(100, "") = .{}, // RELATIVE TO SHADER CONFIG ROOT FOLDER
    inputAccesses: FixedList(ShaderAccess, SHADER_INPUTS_PER_SHADER) = .{},

    pub fn init(name: []const u8, stage: ShaderStage, shaderFilePath: []const u8) !ShaderDefinition {
        return .{
            .name = try .string(name),
            .stage = stage,
            .shaderFilePath = try .string(shaderFilePath),
        };
    }

    pub fn addUniform(self: *ShaderDefinition, inputId: ShaderInputId) !void {
        try self.inputAccesses.append(.{ .inputId = inputId, .access = .uniformRead });
    }

    pub fn addStorage(self: *ShaderDefinition, inputId: ShaderInputId, access: StorageBufAccess) !void {
        try self.inputAccesses.append(.{ .inputId = inputId, .access = .{ .storage = access } });
    }

    pub fn addTex(self: *ShaderDefinition, inputId: ShaderInputId, access: ShaderTexAccess) !void {
        try self.inputAccesses.append(.{ .inputId = inputId, .access = .{ .tex = access } });
    }
};

// --- System Data & Logic ---

pub const Kind = enum(u8) { input, shader, pass };

pub const ShaderPassEditorData = struct {
    updateCounter: u64 = 0,
    lastSlotUpdate: u64 = 0,

    shaderInputs: LinkedMap(ShaderInput, SHADER_INPUT_MAX, ShaderInputId, ic.ShaderInputId.MAX) = .{},
    shaderDefs: LinkedMap(ShaderDefinition, SHADER_MAX, ShaderId, ic.ShaderId.MAX) = .{},
    passDefs: LinkedMap(PassDefinition, PASS_DEF_MAX, PassDefId, ic.PassDefId.MAX) = .{},
    cachedSlots: LinkedMap(PassDefinitionSlots, PASS_DEF_MAX, PassDefId, ic.PassDefId.MAX) = .{},

    statusMsg: String(128, "") = .{},
    statusIsErr: bool = false,

    // Seed PassDefIds for upcoming RenderGraphEditor init
    quantCompPassId: ?PassDefId = null,
    quantGridPassId: ?PassDefId = null,
    quantPlanePassId: ?PassDefId = null,
    frustumViewPassId: ?PassDefId = null,
    editorGridPassId: ?PassDefId = null,
    depthViewPassId: ?PassDefId = null,
    compRayMarchPassId: ?PassDefId = null,
};

pub const ShaderPassEditorSys = struct {
    pub fn init(self: *ShaderPassEditorData, idAlloc: *IdAllocator) !void {
        // User-authored Shader Inputs
        const viewCam = try seedInput(self, idAlloc, "viewCam", .{ .uniformBuf = .{ .slangType = try .string("CameraData") } });
        const renderCam = try seedInput(self, idAlloc, "renderCam", .{ .uniformBuf = .{ .slangType = try .string("CameraData") } });
        const indirectCmds = try seedInput(self, idAlloc, "indirectCmds", .{ .storageBuf = .{ .slangType = try .string("IndirectCommand") } });
        const readback = try seedInput(self, idAlloc, "readback", .{ .storageBuf = .{ .slangType = try .string("ReadbackData") } });
        const entities = try seedInput(self, idAlloc, "entities", .{ .storageBuf = .{ .slangType = try .string("Object") } });
        const outputTex = try seedInput(self, idAlloc, "outputTex", .{ .tex = .{ .dim = .Tex2D, .elem = .Float4 } });
        const depthIn = try seedInput(self, idAlloc, "depthIn", .{ .tex = .{ .dim = .Tex2D, .elem = .Float } });
        const depthOut = try seedInput(self, idAlloc, "depthOut", .{ .tex = .{ .dim = .Tex2D, .elem = .Float4 } });
        const tileTex = try seedInput(self, idAlloc, "tileTex", .{ .tex = .{ .dim = .Tex2D, .elem = .Float4 } });

        // User-authored Shaders (ImGui & Composite remain engine-internal)
        var quantComp = try ShaderDefinition.init("QuantComp", .comp, "quant/comp.slang");
        try quantComp.addStorage(indirectCmds, .ReadWrite);
        try quantComp.addStorage(entities, .Read);
        const quantCompId = try seedShader(self, idAlloc, quantComp);

        var quantGrid = try ShaderDefinition.init("QuantGrid", .meshNoTask, "quant/mesh.slang");
        try quantGrid.addUniform(viewCam);
        try quantGrid.addUniform(renderCam);
        const quantGridId = try seedShader(self, idAlloc, quantGrid);

        var quantPlane = try ShaderDefinition.init("QuantPlane", .meshNoTask, "quant/mesh2.slang");
        try quantPlane.addUniform(viewCam);
        try quantPlane.addUniform(renderCam);
        const quantPlaneId = try seedShader(self, idAlloc, quantPlane);

        var frustumMesh = try ShaderDefinition.init("FrustumMesh", .meshNoTask, "quant/frustumMesh.slang");
        try frustumMesh.addUniform(viewCam);
        try frustumMesh.addUniform(renderCam);
        const frustumMeshId = try seedShader(self, idAlloc, frustumMesh);

        const quantFragId = try seedShader(self, idAlloc, try ShaderDefinition.init("QuantFrag", .frag, "quant/frag.slang"));

        var editorGridMesh = try ShaderDefinition.init("EditorGridMesh", .meshNoTask, "editorGrid/mesh.slang");
        try editorGridMesh.addUniform(viewCam);
        const editorGridMeshId = try seedShader(self, idAlloc, editorGridMesh);

        const editorGridFragId = try seedShader(self, idAlloc, try ShaderDefinition.init("EditorGridFrag", .frag, "editorGrid/frag.slang"));

        var compRayMarch = try ShaderDefinition.init("CompRayMarch", .comp, "compTest/comp.slang");
        try compRayMarch.addStorage(entities, .Read);
        try compRayMarch.addUniform(viewCam);
        try compRayMarch.addTex(outputTex, .StorageWrite);
        try compRayMarch.addStorage(readback, .Write);
        try compRayMarch.addTex(tileTex, .SampledRead);
        const compRayMarchId = try seedShader(self, idAlloc, compRayMarch);

        var depthViewComp = try ShaderDefinition.init("DepthViewComp", .comp, "depthView/reverseZcomp.slang");
        try depthViewComp.addTex(depthOut, .StorageWrite);
        try depthViewComp.addTex(depthIn, .SampledRead);
        try depthViewComp.addUniform(viewCam);
        const depthViewCompId = try seedShader(self, idAlloc, depthViewComp);

        // User-authored Pass Definitions (PassInputIds minted automatically by seedPass)
        self.quantCompPassId = try seedPass(self, idAlloc, .{
            .name = try .string("QuantComp"),
            .exec = .{ .compute = .{ .comp = quantCompId, .mode = .{ .direct = .{ .x = 1, .y = 1, .z = 1 } } } },
        });

        var quantGfx: GraphicsPackage = .{
            .depthStencilAtt = .{ .name = try NameStr.string("Depth"), .access = .ReadWrite, .clear = .{ .depth = 0.0 } },
        };
        try quantGfx.colorAtts.append(.{ .name = try NameStr.string("Color"), .access = .ReadWrite, .clear = .{ .R = 0, .G = 0, .B = 0, .A = 0 } });
        quantGfx.renderState.cullMode = .None;
        quantGfx.renderState.depthTest = .True;
        quantGfx.renderState.depthWrite = .True;
        quantGfx.renderState.depthCompare = .Greater;

        self.quantGridPassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("QuantGrid"),
            .exec = .{ .mesh = .{ .meshNoTask = quantGridId, .frag = quantFragId, .mode = .{ .indirect = .{} }, .gfx = quantGfx } },
        });
        self.quantPlanePassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("QuantPlane"),
            .exec = .{ .mesh = .{ .meshNoTask = quantPlaneId, .frag = quantFragId, .mode = .{ .indirect = .{} }, .gfx = quantGfx } },
        });

        var frustumGfx: GraphicsPackage = .{
            .depthStencilAtt = .{ .name = try NameStr.string("Depth"), .access = .ReadWrite },
        };
        try frustumGfx.colorAtts.append(.{ .name = try NameStr.string("Color"), .access = .ReadWrite });
        frustumGfx.renderState.depthTest = .False;
        frustumGfx.renderState.depthWrite = .False;
        frustumGfx.renderState.lineWidth = 2.0;
        self.frustumViewPassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("FrustumView"),
            .exec = .{ .mesh = .{ .meshNoTask = frustumMeshId, .frag = quantFragId, .gfx = frustumGfx } },
        });

        var gridGfx = quantGfx;
        gridGfx.colorAtts.buffer[0].clear = null;
        gridGfx.depthStencilAtt.?.clear = null;
        gridGfx.renderState.colorBlend = .False;
        self.editorGridPassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("EditorGrid"),
            .exec = .{ .mesh = .{ .meshNoTask = editorGridMeshId, .frag = editorGridFragId, .gfx = gridGfx } },
        });

        self.depthViewPassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("DepthView"),
            .exec = .{ .compute = .{ .comp = depthViewCompId, .mode = .{ .direct = .{ .x = 8, .y = 8, .z = 1, .dispatchTargetTex = depthOut } } } },
        });
        self.compRayMarchPassId = try seedPass(self, idAlloc, .{
            .name = try NameStr.string("CompRayMarch"),
            .exec = .{ .compute = .{ .comp = compRayMarchId, .mode = .{ .direct = .{ .x = 8, .y = 8, .z = 1, .dispatchTargetTex = outputTex } } } },
        });

        _ = normalize(self);
        rebuildPassSlots(self);
    }

    // Strict single-writer entry point: drains ShaderPassQueue, validates, mints/frees PassInputIds, normalizes, refreshes cachedSlots.
    pub fn update(self: *ShaderPassEditorData, queue: *ShaderPassQueue, idAlloc: *IdAllocator) void {
        if (queue.get().len == 0) return;
        for (queue.get()) |event| {
            switch (event) {
                .createInput => |ev| applyCreateInput(self, idAlloc, ev.id, ev.item),
                .updateInput => |ev| applyUpdateInput(self, ev.id, ev.item),
                .deleteInput => |id| applyDeleteInput(self, idAlloc, id),
                .createShader => |ev| applyCreateShader(self, idAlloc, ev.id, ev.item),
                .updateShader => |ev| applyUpdateShader(self, ev.id, ev.item),
                .deleteShader => |id| applyDeleteShader(self, idAlloc, id),
                .createPass => |ev| applyCreatePass(self, idAlloc, ev.id, ev.item),
                .updatePass => |ev| applyUpdatePass(self, idAlloc, ev.id, ev.item),
                .deletePass => |id| applyDeletePass(self, idAlloc, id),
            }
        }
        queue.clear();
        _ = normalize(self);
        rebuildPassSlots(self);
    }

    // --- Pure read-only helpers for UI & consumers ---

    pub fn mapConst(data: *const ShaderPassEditorData, comptime kind: Kind) switch (kind) {
        .input => *const @TypeOf(data.shaderInputs),
        .shader => *const @TypeOf(data.shaderDefs),
        .pass => *const @TypeOf(data.passDefs),
    } {
        return switch (kind) {
            .input => &data.shaderInputs,
            .shader => &data.shaderDefs,
            .pass => &data.passDefs,
        };
    }

    pub fn defaultAccessForInput(inputId: ShaderInputId, spec: ShaderInput.Spec) ShaderAccess {
        return .{
            .inputId = inputId,
            .access = switch (spec) {
                .uniformBuf => .uniformRead,
                .storageBuf => .{ .storage = .Read },
                .tex => .{ .tex = .SampledRead },
            },
        };
    }

    pub fn accessMatchesSpec(access: ShaderAccess.Access, spec: ShaderInput.Spec) bool {
        return switch (spec) {
            .uniformBuf => access == .uniformRead,
            .storageBuf => access == .storage,
            .tex => access == .tex,
        };
    }

    pub fn shaderHasInput(shader: *const ShaderDefinition, inputId: ShaderInputId) bool {
        for (shader.inputAccesses.constSlice()) |acc| if (acc.inputId == inputId) return true;
        return false;
    }

    pub fn canLinkInputToShader(data: *const ShaderPassEditorData, inputId: ShaderInputId, shaderId: ShaderId) bool {
        if (!data.shaderInputs.isKeyUsed(inputId) or !data.shaderDefs.isKeyUsed(shaderId)) return false;
        const sh = data.shaderDefs.getConstPtrByKey(shaderId);
        return sh.inputAccesses.len < SHADER_INPUTS_PER_SHADER and !shaderHasInput(sh, inputId);
    }

    pub fn canLinkShaderToPass(data: *const ShaderPassEditorData, shaderId: ShaderId, passId: PassDefId) bool {
        if (!data.shaderDefs.isKeyUsed(shaderId) or !data.passDefs.isKeyUsed(passId)) return false;
        return data.passDefs.getConstPtrByKey(passId).acceptsStage(data.shaderDefs.getConstPtrByKey(shaderId).stage);
    }

    pub fn makeUniqueName(data: *const ShaderPassEditorData, comptime kind: Kind, base: []const u8) NameStr {
        var i: u32 = 1;
        while (i < 1000) : (i += 1) {
            var buf: [NAME_CAP + 1]u8 = undefined;
            const s = std.fmt.bufPrint(&buf, "{s}_{d}", .{ base, i }) catch break;
            if (!isDuplicateName(data, kind, s, null)) return NameStr.string(s) catch .{};
        }
        return NameStr.string(base) catch .{};
    }

    // --- Startup seed helpers ---

    fn seedInput(self: *ShaderPassEditorData, idAlloc: *IdAllocator, name: []const u8, spec: ShaderInput.Spec) !ShaderInputId {
        const id = try idAlloc.shaderInputPool.reserve();
        self.shaderInputs.upsert(id, .{ .name = try .string(name), .spec = spec });
        self.updateCounter += 1;
        return id;
    }

    fn seedShader(self: *ShaderPassEditorData, idAlloc: *IdAllocator, def: ShaderDefinition) !ShaderId {
        const id = try idAlloc.shaderDefPool.reserve();
        self.shaderDefs.upsert(id, def);
        self.updateCounter += 1;
        return id;
    }

    fn seedPass(self: *ShaderPassEditorData, idAlloc: *IdAllocator, defIn: PassDefinition) !PassDefId {
        var def = defIn;
        try mintPassInputIds(&def, idAlloc);
        const id = try idAlloc.passDefPool.reserve();
        self.passDefs.upsert(id, def);
        self.updateCounter += 1;
        return id;
    }

    // --- Queue event handlers ---

    fn setStatus(self: *ShaderPassEditorData, isErr: bool, comptime fmt: []const u8, args: anytype) void {
        self.statusIsErr = isErr;
        var buf: [128]u8 = undefined;
        self.statusMsg.fill(std.fmt.bufPrint(&buf, fmt, args) catch "Status overflow");
    }

    fn isEmptyName(name: []const u8) bool {
        return std.mem.trim(u8, name, " \t\r\n").len == 0;
    }

    fn isDuplicateName(data: *const ShaderPassEditorData, comptime kind: Kind, name: []const u8, ignoreRaw: ?u32) bool {
        const m = mapConst(data, kind);
        for (m.getConstItems(), 0..) |*item, idx| {
            const raw: u32 = m.getKeyByIndex(@intCast(idx)).val();
            if (ignoreRaw != null and raw == ignoreRaw.?) continue;
            if (std.mem.eql(u8, item.name.get(), name)) return true;
        }
        return false;
    }

    fn applyCreateInput(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: ShaderInputId, item: ShaderInput) void {
        const name = item.name.get();
        if (self.shaderInputs.isFull() or self.shaderInputs.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .input, name, null)) {
            idAlloc.shaderInputPool.deferFree(id);
            return setStatus(self, true, "Create input rejected ('{s}')", .{name});
        }
        self.shaderInputs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created input '{s}'", .{name});
    }

    pub const NormalizeStats = struct {
        droppedInputs: u32 = 0,
        clearedPassSlots: u32 = 0,
        clearedTargetTex: u32 = 0,
        clearedDepthClear: u32 = 0,

        pub fn total(self: NormalizeStats) u32 {
            return self.droppedInputs + self.clearedPassSlots + self.clearedTargetTex + self.clearedDepthClear;
        }
    };

    // Idempotent cross-entity invariant sweep: strips dangling/mismatched/duplicate shader input accesses,
    // missing/stage-mismatched pass shader slots, invalid compute dispatchTargetTex, and ReadOnly depth clears.
    pub fn normalize(self: *ShaderPassEditorData) NormalizeStats {
        var stats: NormalizeStats = .{};

        for (self.shaderDefs.getItems()) |*sh| {
            var i: usize = sh.inputAccesses.len;
            while (i > 0) {
                i -= 1;
                const acc = sh.inputAccesses.buffer[i];
                const inp = self.shaderInputs.getConstPtrByKeySave(acc.inputId);
                var dup = false;
                for (sh.inputAccesses.buffer[0..i]) |prev| {
                    if (prev.inputId == acc.inputId) {
                        dup = true;
                        break;
                    }
                }
                if (inp == null or !accessMatchesSpec(acc.access, inp.?.spec) or dup) {
                    sh.inputAccesses.removeInOrder(@intCast(i));
                    stats.droppedInputs += 1;
                }
            }
        }

        for (self.passDefs.getItems()) |*p| {
            for (std.enums.values(ShaderStage)) |s| {
                if (p.getShader(s)) |sid| {
                    const sh = self.shaderDefs.getConstPtrByKeySave(sid);
                    if (sh == null or sh.?.stage != s) {
                        _ = p.bindShader(s, null);
                        stats.clearedPassSlots += 1;
                    }
                }
            }
            if (p.exec == .compute and p.exec.compute.mode == .direct) {
                if (p.exec.compute.mode.direct.dispatchTargetTex) |tid| {
                    const compId = p.exec.compute.comp;
                    const compSh = if (compId) |cid| self.shaderDefs.getConstPtrByKeySave(cid) else null;
                    const inp = self.shaderInputs.getConstPtrByKeySave(tid);
                    const ok = compSh != null and inp != null and inp.?.spec == .tex and shaderHasInput(compSh.?, tid);
                    if (!ok) {
                        p.exec.compute.mode.direct.dispatchTargetTex = null;
                        stats.clearedTargetTex += 1;
                    }
                }
            }
            if (p.graphics()) |gfx| if (gfx.depthStencilAtt) |*ds| {
                if (ds.access == .ReadOnly and ds.clear != null) {
                    ds.clear = null;
                    stats.clearedDepthClear += 1;
                }
            };
        }

        return stats;
    }

    fn applyUpdateInput(self: *ShaderPassEditorData, id: ShaderInputId, item: ShaderInput) void {
        if (!self.shaderInputs.isKeyUsed(id)) return;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty input name", .{});
        if (isDuplicateName(self, .input, name, id.val())) return setStatus(self, true, "Rejected: duplicate input '{s}'", .{name});

        const oldTag = std.meta.activeTag(self.shaderInputs.getConstPtrByKey(id).spec);
        const newTag = std.meta.activeTag(item.spec);
        self.shaderInputs.upsert(id, item);
        self.updateCounter += 1;

        // Preserve buf <-> buf bindings with adapted access; normalize() strips incompatible buf <-> tex links
        var adjusted: u32 = 0;
        if (oldTag != newTag and oldTag != .tex and newTag != .tex) {
            for (self.shaderDefs.getItems()) |*sh| {
                for (sh.inputAccesses.slice()) |*acc| {
                    if (acc.inputId != id) continue;
                    acc.* = defaultAccessForInput(id, item.spec);
                    adjusted += 1;
                }
            }
        }
        const ns = normalize(self);
        const dropped = ns.droppedInputs + ns.clearedTargetTex;

        if (dropped > 0) {
            setStatus(self, true, "Updated '{s}': {d} incompatible link(s) removed", .{ name, dropped });
        } else if (adjusted > 0) {
            setStatus(self, false, "Updated '{s}' ({d} access mode(s) adapted)", .{ name, adjusted });
        } else {
            setStatus(self, false, "Updated input '{s}'", .{name});
        }
    }

    fn applyDeleteInput(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: ShaderInputId) void {
        if (!self.shaderInputs.isKeyUsed(id)) return;
        const nameCopy = self.shaderInputs.getConstPtrByKey(id).name;
        self.shaderInputs.remove(id);
        idAlloc.shaderInputPool.deferFree(id);
        self.updateCounter += 1;
        const ns = normalize(self);
        const removed = ns.droppedInputs + ns.clearedTargetTex;
        if (removed > 0) setStatus(self, true, "Deleted '{s}' ({d} link(s) removed)", .{ nameCopy.get(), removed }) else setStatus(self, false, "Deleted input '{s}'", .{nameCopy.get()});
    }

    fn validateShader(self: *const ShaderPassEditorData, sh: *const ShaderDefinition) ?[]const u8 {
        const list = sh.inputAccesses.constSlice();
        for (list, 0..) |acc, i| {
            const inp = self.shaderInputs.getConstPtrByKeySave(acc.inputId) orelse return "Unknown ShaderInput";
            if (!accessMatchesSpec(acc.access, inp.spec)) return "Access kind mismatch";
            for (list[0..i]) |prev| if (prev.inputId == acc.inputId) return "Duplicate input binding";
        }
        return null;
    }

    fn applyCreateShader(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: ShaderId, item: ShaderDefinition) void {
        const name = item.name.get();
        if (self.shaderDefs.isFull() or self.shaderDefs.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .shader, name, null) or validateShader(self, &item) != null) {
            idAlloc.shaderDefPool.deferFree(id);
            return setStatus(self, true, "Create shader rejected ('{s}')", .{name});
        }
        self.shaderDefs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created shader '{s}'", .{name});
    }

    fn applyUpdateShader(self: *ShaderPassEditorData, id: ShaderId, item: ShaderDefinition) void {
        if (!self.shaderDefs.isKeyUsed(id)) return;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty shader name", .{});
        if (isDuplicateName(self, .shader, name, id.val())) return setStatus(self, true, "Rejected: duplicate shader '{s}'", .{name});
        if (validateShader(self, &item)) |err| return setStatus(self, true, "Rejected: {s}", .{err});

        self.shaderDefs.upsert(id, item);
        self.updateCounter += 1;

        const ns = normalize(self);
        const dropped = ns.clearedPassSlots + ns.clearedTargetTex;
        if (dropped > 0) setStatus(self, true, "Updated '{s}': {d} incompatible pass link(s) cleared", .{ name, dropped }) else setStatus(self, false, "Updated shader '{s}'", .{name});
    }

    fn applyDeleteShader(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: ShaderId) void {
        if (!self.shaderDefs.isKeyUsed(id)) return;
        const nameCopy = self.shaderDefs.getConstPtrByKey(id).name;
        self.shaderDefs.remove(id);
        idAlloc.shaderDefPool.deferFree(id);
        self.updateCounter += 1;
        const ns = normalize(self);
        if (ns.clearedPassSlots > 0) setStatus(self, true, "Deleted '{s}' ({d} pass slot(s) cleared)", .{ nameCopy.get(), ns.clearedPassSlots }) else setStatus(self, false, "Deleted shader '{s}'", .{nameCopy.get()});
    }

    fn validatePass(self: *const ShaderPassEditorData, pass: *const PassDefinition) ?[]const u8 {
        for (std.enums.values(ShaderStage)) |s| {
            if (pass.getShader(s)) |sid| {
                const sh = self.shaderDefs.getConstPtrByKeySave(sid) orelse return "Pass references unknown shader";
                if (sh.stage != s) return "Shader stage mismatch";
            }
        }
        return null;
    }

    fn applyCreatePass(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: PassDefId, itemIn: PassDefinition) void {
        var item = itemIn;
        const name = item.name.get();
        if (self.passDefs.isFull() or self.passDefs.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .pass, name, null) or validatePass(self, &item) != null) {
            idAlloc.passDefPool.deferFree(id);
            return setStatus(self, true, "Create pass rejected ('{s}')", .{name});
        }
        mintPassInputIds(&item, idAlloc) catch {
            freePassInputIds(&item, idAlloc);
            idAlloc.passDefPool.deferFree(id);
            return setStatus(self, true, "Create pass rejected: passInputPool full", .{});
        };
        self.passDefs.upsert(id, item);
        self.updateCounter += 1;
        _ = normalize(self);
        setStatus(self, false, "Created pass '{s}'", .{name});
    }

    fn applyUpdatePass(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: PassDefId, itemIn: PassDefinition) void {
        if (!self.passDefs.isKeyUsed(id)) return;
        var item = itemIn;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty pass name", .{});
        if (isDuplicateName(self, .pass, name, id.val())) return setStatus(self, true, "Rejected: duplicate pass '{s}'", .{name});
        if (validatePass(self, &item)) |err| return setStatus(self, true, "Rejected: {s}", .{err});

        const oldIds = collectPassInputIds(self.passDefs.getConstPtrByKey(id));
        const preMintNewIds = collectPassInputIds(&item);
        mintPassInputIds(&item, idAlloc) catch {
            // Free only IDs freshly minted during this failed attempt
            const minted = collectPassInputIds(&item);
            for (minted.constSlice()) |mid| if (!containsId(preMintNewIds.constSlice(), mid)) idAlloc.passInputPool.deferFree(mid);
            return setStatus(self, true, "Rejected: passInputPool full", .{});
        };

        const finalNewIds = collectPassInputIds(&item);
        for (oldIds.constSlice()) |oid| if (!containsId(finalNewIds.constSlice(), oid)) idAlloc.passInputPool.deferFree(oid);
        self.passDefs.upsert(id, item);
        self.updateCounter += 1;
        _ = normalize(self);
        setStatus(self, false, "Updated pass '{s}'", .{name});
    }

    fn applyDeletePass(self: *ShaderPassEditorData, idAlloc: *IdAllocator, id: PassDefId) void {
        if (!self.passDefs.isKeyUsed(id)) return;
        const passDef = self.passDefs.getConstPtrByKey(id);
        const nameCopy = passDef.name;
        freePassInputIds(passDef, idAlloc);
        self.passDefs.remove(id);
        if (self.cachedSlots.isKeyUsed(id)) self.cachedSlots.remove(id);
        idAlloc.passDefPool.deferFree(id);
        self.updateCounter += 1;
        setStatus(self, false, "Deleted pass '{s}'", .{nameCopy.get()});
    }

    // --- PassInputId lifecycle helpers (sole allocator & deallocator) ---

    fn visitPassInputIdPtrs(pass: *PassDefinition, ctx: anytype, comptime cb: anytype) !void {
        if (pass.indirectBuf()) |ind| try cb(ctx, &ind.id);
        if (pass.exec == .vertex) {
            if (pass.exec.vertex.mode == .indexed) try cb(ctx, &pass.exec.vertex.mode.indexed.indexBuf.id);
            for (pass.exec.vertex.vtx.vertexBufs.slice()) |*vb| try cb(ctx, &vb.id);
        }
        if (pass.graphics()) |gfx| {
            for (gfx.colorAtts.slice()) |*att| try cb(ctx, &att.id);
            if (gfx.depthStencilAtt) |*ds| try cb(ctx, &ds.id);
        }
    }

    fn mintPassInputIds(pass: *PassDefinition, idAlloc: *IdAllocator) !void {
        const Fn = struct {
            fn mint(alloc: *IdAllocator, slot: *?PassInputId) !void {
                if (slot.* == null) slot.* = try alloc.passInputPool.reserve();
            }
        };
        try visitPassInputIdPtrs(pass, idAlloc, Fn.mint);
    }

    fn collectPassInputIds(pass: *const PassDefinition) FixedList(PassInputId, rc.PASS_LINK_MAX) {
        var ids: FixedList(PassInputId, rc.PASS_LINK_MAX) = .{};
        if (pass.indirectBufConst()) |ind| if (ind.id) |pid| ids.appendAssumeCapacity(pid);
        if (pass.exec == .vertex) {
            if (pass.exec.vertex.mode == .indexed) if (pass.exec.vertex.mode.indexed.indexBuf.id) |pid| ids.appendAssumeCapacity(pid);
            for (pass.exec.vertex.vtx.vertexBufs.constSlice()) |vb| if (vb.id) |pid| ids.appendAssumeCapacity(pid);
        }
        if (pass.graphicsConst()) |gfx| {
            for (gfx.colorAtts.constSlice()) |att| if (att.id) |pid| ids.appendAssumeCapacity(pid);
            if (gfx.depthStencilAtt) |ds| if (ds.id) |pid| ids.appendAssumeCapacity(pid);
        }
        return ids;
    }

    fn freePassInputIds(pass: *const PassDefinition, idAlloc: *IdAllocator) void {
        for (collectPassInputIds(pass).constSlice()) |pid| idAlloc.passInputPool.deferFree(pid);
    }

    fn containsId(ids: []const PassInputId, target: PassInputId) bool {
        for (ids) |id| if (id == target) return true;
        return false;
    }

    // --- Cached PassSlot derivation ---

    pub fn rebuildPassSlots(self: *ShaderPassEditorData) void {
        if (self.lastSlotUpdate == self.updateCounter and self.cachedSlots.getLen() == self.passDefs.getLen()) return;
        self.cachedSlots.clear();

        for (self.passDefs.getConstItems(), 0..) |*pass, idx| {
            const passId = self.passDefs.getKeyByIndex(@intCast(idx));
            var out: PassDefinitionSlots = .{};

            inline for (std.enums.values(ShaderStage)) |s| {
                if (pass.acceptsStage(s)) appendShaderSlots(self, &out, pass.getShader(s), s, s != .frag);
            }
            if (pass.exec == .compute and pass.exec.compute.mode == .direct) {
                if (pass.exec.compute.mode.direct.dispatchTargetTex) |tid| {
                    if (!hasShaderTexSlot(&out, tid)) setSlotErr(&out, "dispatchTargetTex not bound on compute shader");
                }
            }
            if (pass.indirectBufConst()) |ind| {
                appendFixedSlot(&out, .{ .key = .{ .indirectBuf = ind.id.? }, .kind = .indirectBuf, .name = NameStr.string("IndirectBuf") catch .{}, .isWrite = false });
            }
            if (pass.exec == .vertex) {
                const v = &pass.exec.vertex;
                if (v.mode == .indexed) {
                    const ib = &v.mode.indexed.indexBuf;
                    appendFixedSlot(&out, .{ .key = .{ .indexBuf = ib.id.? }, .kind = .indexBuf, .name = ib.name, .isWrite = false });
                }
                for (v.vtx.vertexBufs.constSlice()) |vb| {
                    appendFixedSlot(&out, .{ .key = .{ .vertexBuf = vb.id.? }, .kind = .vertexBuf, .name = vb.name, .isWrite = false });
                }
            }
            if (pass.graphicsConst()) |gfx| {
                for (gfx.colorAtts.constSlice()) |att| {
                    appendFixedSlot(&out, .{ .key = .{ .colorAtt = att.id.? }, .kind = .colorAtt, .name = att.name, .isWrite = true });
                }
                if (gfx.depthStencilAtt) |att| {
                    if (att.access == .ReadOnly and att.clear != null) setSlotErr(&out, "ReadOnly depthStencilAtt cannot clear");
                    appendFixedSlot(&out, .{ .key = .{ .depthStencilAtt = att.id.? }, .kind = .depthStencilAtt, .name = att.name, .isWrite = att.access != .ReadOnly });
                }
            }
            self.cachedSlots.upsert(passId, out);
        }
        self.lastSlotUpdate = self.updateCounter;
    }

    fn setSlotErr(out: *PassDefinitionSlots, msg: []const u8) void {
        if (!out.hasError) {
            out.hasError = true;
            out.errorMsg.fill(msg);
        }
    }

    fn appendFixedSlot(out: *PassDefinitionSlots, slot: PassSlot) void {
        out.slots.append(slot) catch setSlotErr(out, "Pass exceeds PASS_LINK_MAX slots");
    }

    fn hasShaderTexSlot(out: *const PassDefinitionSlots, inputId: ShaderInputId) bool {
        for (out.slots.constSlice()) |slot| {
            if (slot.key.eql(.{ .shaderInput = inputId })) return slot.kind == .texSampled or slot.kind == .texStorage;
        }
        return false;
    }

    fn appendShaderSlots(self: *const ShaderPassEditorData, out: *PassDefinitionSlots, optId: ?ShaderId, expected: ShaderStage, required: bool) void {
        const sid = optId orelse {
            if (required) setSlotErr(out, "Missing required shader stage");
            return;
        };
        const sh = self.shaderDefs.getConstPtrByKeySave(sid) orelse return setSlotErr(out, "Bound shader ID does not exist");
        if (sh.stage != expected) return setSlotErr(out, "Bound shader stage mismatch");

        for (sh.inputAccesses.constSlice()) |acc| {
            const inp = self.shaderInputs.getConstPtrByKeySave(acc.inputId) orelse {
                setSlotErr(out, "Shader references deleted ShaderInput");
                continue;
            };
            if (!accessMatchesSpec(acc.access, inp.spec)) {
                setSlotErr(out, "Shader access kind mismatch");
                continue;
            }
            const kind: SlotKind = switch (acc.access) {
                .uniformRead => .uniformBuf,
                .storage => .storageBuf,
                .tex => |t| if (t == .SampledRead) .texSampled else .texStorage,
            };
            const isWrite = acc.isWrite();
            const key: PassSlotKey = .{ .shaderInput = acc.inputId };

            var merged = false;
            for (out.slots.slice()) |*existing| {
                if (existing.key.eql(key)) {
                    if (existing.kind != kind) setSlotErr(out, "Conflicting access kind on shared ShaderInput") else existing.isWrite = existing.isWrite or isWrite;
                    merged = true;
                    break;
                }
            }
            if (!merged) appendFixedSlot(out, .{ .key = key, .kind = kind, .name = inp.name, .isWrite = isWrite });
        }
    }
};
