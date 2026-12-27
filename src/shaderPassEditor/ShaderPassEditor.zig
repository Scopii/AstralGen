const RenderState = @import("../render/types/pass/RenderState.zig").RenderState;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const vk = @import("../.modules/vk.zig").c;
const ic = @import("../.configs/idConfig.zig");

const ShaderPassTypes = @import("ShaderPassTypes.zig");
const PipeStage = ShaderPassTypes.PipeStage;
const PipeAccess = ShaderPassTypes.PipeAccess;
const ImageLayout = ShaderPassTypes.ImageLayout;
const TexDescriptor = ShaderPassTypes.TexDescriptor;
const ShaderTexAccess = ShaderPassTypes.ShaderTexAccess;
const TexDim = ShaderPassTypes.TexDim;
const TexElemType = ShaderPassTypes.TexElemType;
const ShaderBufAccess = ShaderPassTypes.ShaderBufAccess;
const ColorAttAccess = ShaderPassTypes.ColorAttAccess;
const DepthStencilAttAccess = ShaderPassTypes.DepthStencilAttAccess;
const ShaderStage = ShaderPassTypes.ShaderStage;
const TexFormat = ShaderPassTypes.TexFormat;
const VertexInputRate = ShaderPassTypes.VertexInputRate;
const VertexFormat = ShaderPassTypes.VertexFormat;
const IndexType = ShaderPassTypes.IndexType;

const ShaderId = ic.ShaderId;
const PassDefId = ic.PassDefId;
const ShaderInputId = ic.ShaderInputId;
const ShaderLayoutId = ic.ShaderLayoutId;
const PassInputId = ic.PassInputId;
const BufVirtualId = ic.BufVirtualId;
const TexVirtualId = ic.TexVirtualId;
const PassId = ic.PassId;

const NAME_CAP = 30;
pub const NameStr = String(NAME_CAP, "EMPTY_NAME");

pub const ClearDepthStencil = struct { depth: ?f32 = null, stencil: ?u32 = null };
pub const ClearColor = struct { R: f32, G: f32, B: f32, A: f32 };

pub const IndexBufDef = struct {
    name: NameStr = .{},

    access: PipeAccess = .IndexRead,
    stage: PipeStage = .IndexInput,
    indexType: IndexType = .U32,
};

pub const GraphicsPackage = struct {
    colorAtts: FixedList(ColorAttDef, rc.MAX_COLOR_ATTS) = .{},
    depthStencilAtt: ?DepthStencilAttDef = null,
    renderState: RenderState = .{},

    pub const ColorAttDef = struct {
        name: NameStr = .{},
        access: ColorAttAccess = .ReadWrite,
        clear: ?ClearColor = null,
    };

    pub const DepthStencilAttDef = struct {
        name: NameStr = .{},
        access: DepthStencilAttAccess = .ReadWrite,
        clear: ?ClearDepthStencil = null, // must be null when access == .ReadOnly
    };

    pub fn appendColorAtt(self: *GraphicsPackage, name: []const u8, access: ColorAttAccess, clearColor: ?ClearColor) !void {
        try self.colorAtts.append(.{ .name = .string(name), .access = access, .clearColor = clearColor });
    }

    pub fn setDepthStencilAtt(self: *GraphicsPackage, name: []const u8, access: DepthStencilAttAccess, clear: ?ClearDepthStencil) !void {
        self.depthStencilAtt = .{ .name = .string(name), .access = access, .clear = clear };
    }
};

pub const VertexPackage = struct {
    vertexBufs: FixedList(VertexBufDef, rc.MAX_VERTEX_BUFS) = .{},
    vertexAttribs: FixedList(VertexAttrib, rc.MAX_VERTEX_ATTRIBS) = .{},

    pub const VertexBufDef = struct {
        name: NameStr = .{},
        binding: u32,
        stride: u32,
        access: PipeAccess = .VertexAttributeRead,
        stage: PipeStage = .VertexAttributeInput,
        inputRate: VertexInputRate = .Vertex,
    };

    pub const VertexAttrib = struct {
        location: u32,
        binding: u32, // which VertexBufferUse this reads from
        format: VertexFormat,
        offset: u32,
    };
};

/////////////////////////////////

pub const DispatchMode = union(enum) {
    direct: struct { x: u32 = 1, y: u32 = 1, z: u32 = 1, dispatchTargetTex: ?ShaderInputId = null },
    indirect: struct { bufOffset: u64 = 0 },
};

pub const MeshDrawMode = union(enum) {
    direct: struct { x: u32 = 1, y: u32 = 1, z: u32 = 1 },
    indirect: struct { bufOffset: u64 = 0 },
};

pub const VertexDrawMode = union(enum) {
    direct: struct { vertexCount: u32 = 3, instanceCount: u32 = 1, firstVertex: u32 = 0, firstInstance: u32 = 0 },
    indexed: struct { indexCount: u32 = 3, instanceCount: u32 = 1, firstIndex: u32 = 0, vertexOffset: i32 = 0, firstInstance: u32 = 0, indexBuf: IndexBufDef = .{} },
};

pub const PassDefinition = struct {
    name: NameStr = .{},
    exec: union(enum) {
        compute: struct { comp: ?ShaderId = null, mode: DispatchMode = .{ .direct = .{} } },
        mesh: struct { mesh: ?ShaderId = null, frag: ?ShaderId = null, mode: MeshDrawMode = .{ .direct = .{} }, gfx: GraphicsPackage = .{} },
        taskMesh: struct { task: ?ShaderId = null, mesh: ?ShaderId = null, frag: ?ShaderId = null, mode: MeshDrawMode = .{ .direct = .{} }, gfx: GraphicsPackage = .{} },
        vertex: struct { vert: ?ShaderId = null, frag: ?ShaderId = null, mode: VertexDrawMode = .{ .direct = .{} }, gfx: GraphicsPackage = .{}, vtx: VertexPackage = .{} },
    },
};

pub const PassDefinitionSlots = struct {
    slots: FixedList(PassSlot, rc.PASS_LINK_MAX) = .{},
};

pub const PassSlot = union(enum) {
    shaderInput: ShaderInputId,
    colorAtt: PassInputId,
    depthStencilAtt: PassInputId,
    vertexBuf: PassInputId,
    indexBuf: PassInputId,
    indirectBuf: PassInputId,
};

//

pub const SHADER_INPUT_MAX = 100;
pub const SHADER_MAX = 32;
pub const PASS_DEF_MAX = 32;
pub const SHADER_INPUTS_PER_SHADER = 10;

pub const ShaderInput = union(enum) {
    uniformBuf: struct { name: NameStr = .{}, slangType: String(48, "uint") = .{} },
    storageBuf: struct { name: NameStr = .{}, slangType: String(48, "uint") = .{} },
    tex: struct { name: NameStr = .{}, dim: TexDim = .Tex2D, elem: TexElemType = .Float4 },
};

pub const ShaderDefinition = struct {
    name: NameStr = .{},
    stage: ShaderStage,
    shaderFilePath: String(100, "") = .{}, // RELATIVE TO SHADER CONFIG ROOT FOLDER

    inputAccesses: FixedList(ShaderAccess, SHADER_INPUTS_PER_SHADER) = .{},

    pub const ShaderAccess = union(enum) {
        tex: struct { inputId: ShaderInputId, shaderTexAccess: ShaderTexAccess },
        buf: struct { inputId: ShaderInputId, shaderBufAccess: ShaderBufAccess },
    };

    pub fn init(typ: ShaderStage, shaderFilePath: []const u8, spvFile: []const u8) ShaderDefinition {
        return ShaderDefinition{ .typ = typ, .shaderFilePath = shaderFilePath, .spvFile = spvFile };
    }

    pub fn addTexAccess(self: *ShaderDefinition, inputId: ShaderInputId, access: ShaderTexAccess) !void {
        try self.inputAccesses.append(.{ .tex = .{ .inputId = inputId, .shaderTexAccess = access } });
    }

    pub fn addBufAccess(self: *ShaderDefinition, inputId: ShaderInputId, access: ShaderBufAccess) !void {
        try self.inputAccesses.append(.{ .buf = .{ .inputId = inputId, .shaderBufAccess = access } });
    }
};

pub const ShaderPassEditorData = struct {
    shaderInputPool: KeyPool(u8, SHADER_INPUT_MAX) = .{},
    shaderInputs: LinkedMap(ShaderInput, SHADER_INPUT_MAX, ShaderInputId, SHADER_INPUT_MAX) = .{},

    shaderDefPool: KeyPool(u8, SHADER_MAX) = .{},
    shaderDefs: LinkedMap(ShaderDefinition, SHADER_MAX, ShaderId, SHADER_MAX) = .{},

    passDefPool: KeyPool(u8, PASS_DEF_MAX) = .{},
    passDefs: LinkedMap(PassDefinition, PASS_DEF_MAX, PassDefId, PASS_DEF_MAX) = .{},

    quantCompPassId: ?PassDefId = null,
    quantGridPassId: ?PassDefId = null,
    quantPlanePassId: ?PassDefId = null,
    frustumViewPassId: ?PassDefId = null,
    editorGridPassId: ?PassDefId = null,
    depthViewPassId: ?PassDefId = null,
    compRayMarchPassId: ?PassDefId = null,

    // temporaryTest IDs

};

pub const ShaderPassEditorSys = struct {
    // pub fn init(self: *ShaderPassEditorData) void {
    //     // Inputs
    //     const viewCam = try createShaderInput(self, .{ .uniformBuf = .{ .name = try .string("viewCam"), .slangType = try .string("CameraData") } });
    //     const renderCam = try createShaderInput(self, .{ .uniformBuf = .{ .name = try .string("renderCam"), .slangType = try .string("CameraData") } });
    //     const indirectCmds = try createShaderInput(self, .{ .storageBuf = .{ .name = try .string("indirectCmds"), .slangType = try .string("IndirectCommand") } });
    //     const readback = try createShaderInput(self, .{ .storageBuf = .{ .name = try .string("readback"), .slangType = try .string("ReadbackData") } });
    //     const entities = try createShaderInput(self, .{ .storageBuf = .{ .name = try .string("entities"), .slangType = try .string("Object") } });
    //     const outputTex = try createShaderInput(self, .{ .tex = .{ .name = try .string("outputTex"), .dim = .Tex2D, .elem = .Float4 } });
    //     const depthIn = try createShaderInput(self, .{ .tex = .{ .name = try .string("depthIn"), .dim = .Tex2D, .elem = .Float } });
    //     const depthOut = try createShaderInput(self, .{ .tex = .{ .name = try .string("depthOut"), .dim = .Tex2D, .elem = .Float4 } });
    //     const tileTex = try createShaderInput(self, .{ .tex = .{ .name = try .string("tileTex"), .dim = .Tex2D, .elem = .Float4 } });

    //     // Shaders
    //     var quantComp = try ShaderDefinition.init("QuantComp", .comp, "quant/comp.slang");
    //     try quantComp.addBufAccess(indirectCmds, .StorageReadWrite);
    //     try quantComp.addBufAccess(entities, .StorageRead);
    //     const quantCompId = try createShaderDef(self, quantComp);

    //     var quantGrid = try ShaderDefinition.init("QuantGrid", .meshNoTask, "quant/mesh.slang");
    //     try quantGrid.addBufAccess(viewCam, .UniformRead);
    //     try quantGrid.addBufAccess(renderCam, .UniformRead);
    //     const quantGridId = try createShaderDef(self, quantGrid);

    //     var quantPlane = try ShaderDefinition.init("QuantPlane", .meshNoTask, "quant/mesh2.slang");
    //     try quantPlane.addBufAccess(viewCam, .UniformRead);
    //     try quantPlane.addBufAccess(renderCam, .UniformRead);
    //     const quantPlaneId = try createShaderDef(self, quantPlane);

    //     var frustumMesh = try ShaderDefinition.init("FrustumMesh", .meshNoTask, "quant/frustumMesh.slang");
    //     try frustumMesh.addBufAccess(viewCam, .UniformRead);
    //     try frustumMesh.addBufAccess(renderCam, .UniformRead);
    //     const frustumMeshId = try createShaderDef(self, frustumMesh);

    //     const quantFrag = try ShaderDefinition.init("QuantFrag", .frag, "quant/frag.slang");
    //     const quantFragId = try createShaderDef(self, quantFrag);

    //     var editorGridMesh = try ShaderDefinition.init("EditorGridMesh", .meshNoTask, "editorGrid/mesh.slang");
    //     try editorGridMesh.addBufAccess(viewCam, .UniformRead);
    //     const editorGridMeshId = try createShaderDef(self, editorGridMesh);

    //     const editorGridFrag = try ShaderDefinition.init("EditorGridFrag", .frag, "editorGrid/frag.slang");
    //     const editorGridFragId = try createShaderDef(self, editorGridFrag);

    //     var compRayMarch = try ShaderDefinition.init("CompRayMarch", .comp, "compTest/comp.slang");
    //     try compRayMarch.addBufAccess(entities, .StorageRead);
    //     try compRayMarch.addBufAccess(viewCam, .UniformRead);
    //     try compRayMarch.addTexAccess(outputTex, .StorageWrite);
    //     try compRayMarch.addBufAccess(readback, .StorageWrite);
    //     try compRayMarch.addTexAccess(tileTex, .SampledRead);
    //     const compRayMarchId = try createShaderDef(self, compRayMarch);

    //     var depthViewComp = try ShaderDefinition.init("DepthViewComp", .comp, "depthView/reverseZcomp.slang");
    //     try depthViewComp.addTexAccess(depthOut, .StorageWrite);
    //     try depthViewComp.addTexAccess(depthIn, .SampledRead);
    //     try depthViewComp.addBufAccess(viewCam, .UniformRead);
    //     const depthViewCompId = try createShaderDef(self, depthViewComp);

    //     // Built-in renderer shaders (use dedicated inline push constants)
    //     const imguiVert = try ShaderDefinition.init("ImguiVert", .vert, "Imgui/vertex.slang");
    //     _ = try createShaderDef(self, imguiVert);
    //     const imguiFrag = try ShaderDefinition.init("ImguiFrag", .frag, "Imgui/frag.slang");
    //     _ = try createShaderDef(self, imguiFrag);
    //     const compositeVert = try ShaderDefinition.init("CompositeVert", .vert, "composite/vert.slang");
    //     _ = try createShaderDef(self, compositeVert);
    //     const compositeFrag = try ShaderDefinition.init("CompositeFrag", .frag, "composite/frag.slang");
    //     _ = try createShaderDef(self, compositeFrag);

    //     // Passes
    //     const quantCompPass = ComputePass{ .name = try .string("QuantComp"), .compShaderId = quantCompId };
    //     self.quantCompPassId = try createPassDef(self, .{ .compute = quantCompPass });

    //     var quantGridPass = MeshIndirectPass{ .name = try .string("QuantGrid"), .meshShaderId = quantGridId, .fragShaderId = quantFragId };
    //     try quantGridPass.graphicsPackage.appendColorAtt("Color", .ReadWrite, .{});
    //     try quantGridPass.graphicsPackage.setDepthStencilAtt("Depth", .ReadWrite, .{ .depth = 0.0 });
    //     quantGridPass.graphicsPackage.renderState.cullMode = .None;
    //     quantGridPass.graphicsPackage.renderState.depthTest = .True;
    //     quantGridPass.graphicsPackage.renderState.depthWrite = .True;
    //     self.quantGridPassId = try createPassDef(self, .{ .meshIndirect = quantGridPass });

    //     var quantPlanePass = MeshIndirectPass{ .name = try .string("QuantPlane"), .meshShaderId = quantPlaneId, .fragShaderId = quantFragId };
    //     try quantPlanePass.graphicsPackage.appendColorAtt("Color", .ReadWrite, .{});
    //     try quantPlanePass.graphicsPackage.setDepthStencilAtt("Depth", .ReadWrite, .{ .depth = 0.0 });
    //     quantPlanePass.graphicsPackage.renderState.cullMode = .None;
    //     quantPlanePass.graphicsPackage.renderState.depthTest = .True;
    //     quantPlanePass.graphicsPackage.renderState.depthWrite = .True;
    //     self.quantPlanePassId = try createPassDef(self, .{ .meshIndirect = quantPlanePass });

    //     var frustumViewPass = MeshPass{ .name = try .string("FrustumView"), .meshShaderId = frustumMeshId, .fragShaderId = quantFragId };
    //     try frustumViewPass.graphicsPackage.appendColorAtt("Color", .ReadWrite, null);
    //     try frustumViewPass.graphicsPackage.setDepthStencilAtt("Depth", .ReadWrite, null);
    //     self.frustumViewPassId = try createPassDef(self, .{ .mesh = frustumViewPass });

    //     var editorGridPass = MeshPass{ .name = try .string("EditorGrid"), .meshShaderId = editorGridMeshId, .fragShaderId = editorGridFragId };
    //     try editorGridPass.graphicsPackage.appendColorAtt("Color", .ReadWrite, null);
    //     try editorGridPass.graphicsPackage.setDepthStencilAtt("Depth", .ReadWrite, null);
    //     editorGridPass.graphicsPackage.renderState.cullMode = .None;
    //     editorGridPass.graphicsPackage.renderState.depthTest = .True;
    //     editorGridPass.graphicsPackage.renderState.depthWrite = .True;
    //     editorGridPass.graphicsPackage.renderState.colorBlend = .False;
    //     self.editorGridPassId = try createPassDef(self, .{ .mesh = editorGridPass });

    //     const depthViewPass = ComputePass{ .name = try .string("DepthView"), .compShaderId = depthViewCompId, .groupX = 8, .groupY = 8, .outputTexDispatch = true };
    //     self.depthViewPassId = try createPassDef(self, .{ .compute = depthViewPass });

    //     const compRayMarchPass = ComputePass{ .name = try .string("CompRayMarch"), .compShaderId = compRayMarchId, .groupX = 8, .groupY = 8, .outputTexDispatch = true };
    //     self.compRayMarchPassId = try createPassDef(self, .{ .compute = compRayMarchPass });
    // }

    fn createShaderInput(self: *ShaderPassEditorData, shaderInput: ShaderInput) !ShaderInputId {
        const key = self.shaderInputPool.tryReserveKey() orelse return error.noFreeShaderInputId;
        const id: ShaderInputId = .id(key);
        self.shaderInputs.upsert(id, shaderInput);
        return id;
    }

    fn deleteShaderInput(self: *ShaderPassEditorData, id: ShaderInputId) void {
        if (self.shaderInputs.isKeyUsed(id) == true) {
            self.shaderInputPool.freeKey(id.val());
            self.shaderInputs.remove(id);
        }
    }

    fn changeShaderInput(self: *ShaderPassEditorData, id: ShaderInputId, shaderInput: ShaderInput) void {
        self.shaderInputs.upsert(id, shaderInput);
    }

    fn createShaderDef(self: *ShaderPassEditorData, shaderDef: ShaderDefinition) !ShaderId {
        const key = self.shaderDefPool.tryReserveKey() orelse return error.noFreeShaderId;
        const id: ShaderId = .id(key);
        self.shaderDefs.upsert(id, shaderDef);
        return id;
    }

    fn deleteShaderDef(self: *ShaderPassEditorData, id: ShaderId) void {
        if (self.shaderDefs.isKeyUsed(id) == true) {
            self.shaderDefPool.freeKey(id.val());
            self.shaderDefs.remove(id);
        }
    }

    fn changeShaderDef(self: *ShaderPassEditorData, id: ShaderId, shaderDef: ShaderDefinition) void {
        self.shaderDefs.upsert(id, shaderDef);
    }

    fn createPassDef(self: *ShaderPassEditorData, passDef: PassDefinition) !PassDefId {
        const key = self.passDefPool.tryReserveKey() orelse return error.noFreePassDefId;
        const id: PassDefId = .id(key);
        self.passDefs.upsert(id, passDef);
        return id;
    }

    fn deletePassDef(self: *ShaderPassEditorData, id: PassDefId) void {
        if (self.passDefs.isKeyUsed(id) == true) {
            self.passDefPool.freeKey(id.val());
            self.passDefs.remove(id);
        }
    }
};
