const FixedList = @import("../.structures/FixedList.zig").FixedList;
const String = @import("../globalHelper.zig").String;

const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const std = @import("std");

const PassId = ic.PassId;
const BufPassId = ic.BufPassId;
const TexPassId = ic.TexPassId;
const ShaderId = ic.ShaderId;
const ViewportId = ic.ViewportId;
const PassDefId = ic.PassDefId;
const BufVirtualId = ic.BufVirtualId;
const TexVirtualId = ic.TexVirtualId;
const WindowId = ic.WindowId;

const ShareMode = @import("../shaderPassEditor/ShaderPassTypes.zig").ShareMode;
const MemUsage = @import("../shaderPassEditor/ShaderPassTypes.zig").MemUsage;
const BufferType = @import("../shaderPassEditor/ShaderPassTypes.zig").BufferType;
const UpdateType = @import("../shaderPassEditor/ShaderPassTypes.zig").UpdateType;
const ResizeType = @import("../shaderPassEditor/ShaderPassTypes.zig").ResizeType;
const TexFormat = @import("../shaderPassEditor/ShaderPassTypes.zig").TexFormat;
const TexUsage = @import("../shaderPassEditor/ShaderPassTypes.zig").TexUsage;

pub const UniformBufLink = struct { id: BufVirtualId, fromPass: ?PassId = null };
pub const StorageBufLink = struct { id: BufVirtualId, fromPass: ?PassId = null };
pub const VertexBufLink = struct { id: BufVirtualId, fromPass: ?PassId = null };
pub const IndexBufLink = struct { id: BufVirtualId, fromPass: ?PassId = null };
pub const IndirectBufLink = struct { id: BufVirtualId, fromPass: ?PassId = null };
pub const TexLink = struct { id: TexVirtualId, fromPass: ?PassId = null };
pub const ColorAttLink = struct { id: TexVirtualId, fromPass: ?PassId = null };
pub const DepthStencilAttLink = struct { id: TexVirtualId, fromPass: ?PassId = null };

const NAME_CAP = 30;

pub const NameStr = String(NAME_CAP, "");

pub const BufferDef = struct {
    name: NameStr = .{},
    posX: f32,
    posY: f32,

    share: ShareMode = .transient,
    mem: MemUsage = .Gpu,
    typ: BufferType = .Storage,
    elementSize: u32 = 4,
    len: u32 = 1,
    update: UpdateType = .Rarely,
    resize: ResizeType = .Block,
};

pub const TextureDef = struct {
    name: NameStr = .{},
    posX: f32,
    posY: f32,

    share: ShareMode = .transient,
    mem: MemUsage = .Gpu,
    format: TexFormat = .Color16,
    width: u32 = 16,
    height: u32 = 9,
    depth: u32 = 1,
    fitPass: bool = true,
    update: UpdateType = .Rarely,
    resize: ResizeType = .Block,
    usage: TexUsage = .{},
};

pub const PassNode = struct {
    name: NameStr = .{},
    posX: f32,
    posY: f32,

    passDefId: PassDefId,
    renderScaling: f32 = 1.0,
    links: FixedList(PassLink, rc.PASS_LINK_MAX) = .{},

    pub const PassLink = union(enum) {
        uniformBuf: UniformBufLink,
        storageBuf: StorageBufLink,
        vertexBuf: VertexBufLink,
        indexBuf: IndexBufLink,
        indirectBuf: IndirectBufLink,
        tex: TexLink,
        colorAtt: ColorAttLink,
        depthStencilAtt: DepthStencilAttLink,
    };
};

pub const WindowNode = struct {
    windowId: WindowId, // Is this even needed? Ids can be read from Index, no?
    posX: f32,
    posY: f32,
    links: FixedList(ViewportId, rc.WINDOW_LINK_MAX) = .{},
};

pub const ViewportNode = struct {
    viewportId: ViewportId, // Is this even needed? Ids can be read from Index, no?
    posX: f32,
    posY: f32,
    links: FixedList(TexVirtualId, rc.VIEWPORT_LINK_MAX) = .{},

    pub const ViewportLink = union(enum) {
        tex: TexLink,
        colorAtt: ColorAttLink,
    };
};
