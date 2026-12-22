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

const NAME_CAP = 30;
pub const NameStr = String(NAME_CAP, "EMPTY_NAME");

pub const ClearDepthStencil = struct { depth: ?f32 = null, stencil: ?u32 = null };
pub const ClearColor = struct { R: f32, G: f32, B: f32, A: f32 };

pub const TaskMeshPass = struct {
    name: NameStr = .{},

    taskShaderId: ?ShaderId = null,
    meshShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    groupX: u32 = 1,
    groupY: u32 = 1,
    groupZ: u32 = 1,

    graphicsPackage: GraphicsPackage = .{},
};

pub const MeshPass = struct {
    name: NameStr = .{},
    meshShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    groupX: u32 = 1,
    groupY: u32 = 1,
    groupZ: u32 = 1,

    graphicsPackage: GraphicsPackage = .{},
};

pub const ComputePass = struct {
    name: NameStr = .{},

    compShaderId: ?ShaderId = null,

    groupX: u32 = 1,
    groupY: u32 = 1,
    groupZ: u32 = 1,
    outputTexDispatch: bool = false,
};

pub const VertexPass = struct {
    name: NameStr = .{},

    vertexShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    vertexCount: u32 = 3,
    instanceCount: u32 = 1,
    firstVertex: u32 = 0,
    firstInstance: u32 = 0,

    graphicsPackage: GraphicsPackage = .{},

    vertexPackage: VertexPackage = .{},
};

pub const VertexIndexedPass = struct {
    name: NameStr = .{},

    vertexShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    indexCount: u32 = 3,
    instanceCount: u32 = 1,
    firstIndex: u32 = 0,
    vertexOffset: i32 = 0,
    firstInstance: u32 = 0,

    graphicsPackage: GraphicsPackage = .{},

    indexBuf: IndexBufDef = .{},
    vertexPackage: VertexPackage = .{},
};

pub const ComputeIndirectPass = struct {
    name: NameStr = .{},

    compShaderId: ?ShaderId = null,
    indirectBufOffset: u64 = 0,
};

pub const MeshIndirectPass = struct {
    name: NameStr = .{},

    meshShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    indirectBufOffset: u64 = 0,

    graphicsPackage: GraphicsPackage = .{},
};

pub const TaskMeshIndirectPass = struct {
    name: NameStr = .{},

    taskShaderId: ?ShaderId = null,
    meshShaderId: ?ShaderId = null,
    fragShaderId: ?ShaderId = null,

    indirectBufOffset: u64 = 0,

    graphicsPackage: GraphicsPackage = .{},
};

pub const PassDefinition = union(enum) {
    taskMesh: TaskMeshPass,
    mesh: MeshPass,
    compute: ComputePass,
    vertex: VertexPass,
    vertexIndexed: VertexIndexedPass,
    computeIndirect: ComputeIndirectPass,
    meshIndirect: MeshIndirectPass,
    taskMeshIndirect: TaskMeshIndirectPass,
};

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

// pub const ShaderPassEditorData = struct {
//     updateCounter: u64 = 0,

//     shaderInputPool: KeyPool(u16, rc.SHADER_LAYOUT_MAX * rc.MAX_INPUTS_PER_SHADER_LAYOUT) = .{},
//     shaderInputs: LinkedMap(ShaderInput, rc.SHADER_LAYOUT_MAX * rc.MAX_INPUTS_PER_SHADER_LAYOUT, ShaderInputId, rc.SHADER_LAYOUT_MAX * rc.MAX_INPUTS_PER_SHADER_LAYOUT) = .{},

//     shaderLayoutPool: KeyPool(u8, rc.SHADER_LAYOUT_MAX) = .{},
//     shaderLayouts: LinkedMap(ShaderLayout, rc.SHADER_LAYOUT_MAX, ShaderLayoutId, rc.SHADER_LAYOUT_MAX) = .{},

//     shaderPool: KeyPool(u8, rc.SHADER_MAX) = .{},
//     shaderDefs: LinkedMap(ShaderDefinition, rc.SHADER_MAX, ShaderId, rc.SHADER_MAX) = .{},

//     passPool: KeyPool(u8, rc.MAX_PASSES) = .{},
//     passDefs: LinkedMap(PassDefinition, rc.MAX_PASSES, PassDefId, rc.MAX_PASSES) = .{},
// };

pub const SHADER_INPUT_MAX = 100;
pub const SHADER_MAX = 32;
pub const PASS_DEF_MAX = 32;
pub const SHADER_INPUTS_PER_SHADER = 10;

pub const ShaderInput = struct {
    name: NameStr = .{},
    slangType: NameStr = .{},
    inputTyp: enum { uniformBuf, storageBuf, tex },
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
};

pub const ShaderPassEditorData = struct {
    updateCounter: u64 = 0,

    shaderInputPool: KeyPool(u8, SHADER_INPUT_MAX) = .{},
    shaderInputs: LinkedMap(ShaderInput, SHADER_INPUT_MAX, ShaderInputId, SHADER_INPUT_MAX) = .{},

    shaderDefPool: KeyPool(u8, SHADER_MAX) = .{},
    shaderDefs: LinkedMap(ShaderDefinition, SHADER_MAX, ShaderId, SHADER_MAX) = .{},

    passDefPool: KeyPool(u8, PASS_DEF_MAX) = .{},
    passDefs: LinkedMap(PassDefinition, PASS_DEF_MAX, PassDefId, PASS_DEF_MAX) = .{},
};

pub const ShaderPassEditorSys = struct {
};
