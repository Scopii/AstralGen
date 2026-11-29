const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const RingList = @import("../.structures/RingList.zig").RingList;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const TexUsage = @import("../render/help/Enums.zig").TexUsage;
const PassId = @import("../.configs/idConfig.zig").PassId;
const TexId = @import("../.configs/idConfig.zig").TexId;
const BufId = @import("../.configs/idConfig.zig").BufId;
const rc = @import("../.configs/renderConfig.zig");
const vhE = @import("../render/help/Enums.zig");

pub const TextureStringLink = struct {
    in: []const u8, // Should be String?
    from: ?[]const u8 = null, // Should be String?
};

pub const BufferStringLink = struct {
    in: []const u8, // Should be String?
    from: ?[]const u8 = null, // Should be String?
};

pub const TextureLink = struct {
    in: TexPassId,
    from: ?PassId,
};

pub const BufferLink = struct {
    in: BufPassId,
    from: ?PassId,
};

pub const PassLink = struct {
    predecessor: []const u8, // Should be String?
};

pub const Dependency = struct {
    predecessor: PassId,
    successor: PassId,
};

pub const GraphNode = struct {
    level: u16,
    passId: PassId,
};

pub const GraphElement = union(enum) {
    compositeIndex: u16,
    passId: PassId,
};

pub const GraphCompositeNode = struct {
    level: u16,
    element: GraphElement,
};

pub const NodeAccess = struct {
    nodeIndex: u16,
    isWrite: bool,
    nodeTyp: enum { Composite, Pass },
    rootPassId: ?PassId,
};

pub const PassRange = struct {
    start: u16,
    length: u16,
};

pub const Lifetime = struct {
    earliest: u16,
    latest: u16,
};

pub const ManualBuf = struct {
    updateTyp: vhE.UpdateType,
    subBufs: RingList(BufId, rc.MAX_IN_FLIGHT) = .{},
};

pub const SubResTexture = struct {
    lastUsedFrame: u64 = 0,
    texId: TexId,
    texDesc: TexDesc,
};

pub const ManualTex = struct {
    updateTyp: vhE.UpdateType,
    subTexes: RingList(TexId, rc.MAX_IN_FLIGHT) = .{},
};

pub const SubResBuffer = struct {
    lastUsedFrame: u64 = 0,
    bufId: BufId,
    bufDesc: BufDesc,
};

pub const TransientBuffer = struct {
    lastUsedFrame: u64,
    bufId: BufId,
    bufDesc: BufDesc,
};

pub const TransientTexture = struct {
    lastUsedFrame: u64,
    texId: TexId,
    texDesc: TexDesc,
};

pub const PassRefRange = struct {
    first: u16,
    last: u16,
};

pub const GraphMemoryNode = struct {
    level: u16,
    element: GraphElement,
    memWeight: i64, // bornBytes - dyingBytes,
};

pub const TexReference = struct {
    texPassId: TexPassId,
    passId: PassId,
    rootPassId: ?PassId,
    isWrite: bool,
    usage: TexUsage,
};

pub const BufReference = struct {
    bufPassId: BufPassId,
    passId: PassId,
    rootPassId: ?PassId,
    isWrite: bool,
};

pub const BufLifetime = struct {
    bufPassId: BufPassId,
    earliest: u16,
    latest: u16,
};

pub const TexLifetime = struct {
    texPassId: TexPassId,
    earliest: u16,
    latest: u16,
    firstUseIsAttachment: bool = false,
};

pub const SharedBuffer = struct {
    earliest: u16,
    latest: u16,
    bufDesc: BufDesc,
};

pub const SharedTexture = struct {
    earliest: u16,
    latest: u16,
    texDesc: TexDesc,
};

pub const ResRequest = union(enum) {
    createBuf: BufId,
    createTex: TexId,
    destroyBuf: BufId,
    destroyTex: TexId,
    updateBuf: BufId,
    updateTex: TexId,
};
