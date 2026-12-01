const PassTextureUpdate = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerEvent.PassTextureUpdate;
const PassBufferUpdate = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerEvent.PassBufferUpdate;
const TransientTexture = @import("../renderGraph/components.zig").TransientTexture;
const TransientBuffer = @import("../renderGraph/components.zig").TransientBuffer;
const SubResTexture = @import("../renderGraph/components.zig").SubResTexture;
const SubResBuffer = @import("../renderGraph/components.zig").SubResBuffer;
const ResRequest = @import("../renderGraph/components.zig").ResRequest;
const ManualBuf = @import("../renderGraph/components.zig").ManualBuf;
const ManualTex = @import("../renderGraph/components.zig").ManualTex;
const UnionList = @import("../.structures/UnionList.zig").UnionList;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const RingList = @import("../.structures/RingList.zig").RingList;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const TexId = @import("../.configs/idConfig.zig").TexId;
const BufId = @import("../.configs/idConfig.zig").BufId;
const rc = @import("../.configs/renderConfig.zig");

pub const RenderAssignerData = struct {
    assignedFrames: u64 = 0,

    // Hardware Key Pools
    bufIdPool: KeyPool(u16, rc.BUF_MAX * rc.MAX_IN_FLIGHT) = .{},
    texIdPool: KeyPool(u16, rc.TEX_MAX * rc.MAX_IN_FLIGHT) = .{},

    // Transient Storage
    unusedTransientBufs: FixedList(TransientBuffer, rc.BUF_MAX * rc.MAX_IN_FLIGHT) = .{},
    unusedTransientTexes: FixedList(TransientTexture, rc.TEX_MAX * rc.MAX_IN_FLIGHT) = .{},

    usedTransientBufs: FixedList(TransientBuffer, rc.BUF_MAX) = .{},
    usedTransientTexes: FixedList(TransientTexture, rc.TEX_MAX) = .{},

    // Manuel Storage
    manualBufs: LinkedMap(ManualBuf, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},
    manualTexes: LinkedMap(ManualTex, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    manualSubBufs: LinkedMap(SubResBuffer, rc.BUF_MAX * rc.MAX_IN_FLIGHT, BufId, rc.BUF_MAX * rc.MAX_IN_FLIGHT) = .{},
    manualSubTexes: LinkedMap(SubResTexture, rc.TEX_MAX * rc.MAX_IN_FLIGHT, TexId, rc.TEX_MAX * rc.MAX_IN_FLIGHT) = .{},

    subBufDeletions: FixedList(struct { subBuf: BufId, deletionFrame: u64 }, rc.BUF_MAX * rc.MAX_IN_FLIGHT) = .{},
    subTexDeletions: FixedList(struct { subTex: TexId, deletionFrame: u64 }, rc.TEX_MAX * rc.MAX_IN_FLIGHT) = .{},

    bufUpdates: LinkedMap(PassBufferUpdate, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},
    texUpdates: LinkedMap(PassTextureUpdate, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    // Collective Storage Assignments
    bufAssigns: LinkedMap(BufId, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},
    texAssigns: LinkedMap(TexId, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    // Requests for Render Resource System
    requests: UnionList(ResRequest, rc.RESOURCE_MAX * rc.MAX_IN_FLIGHT) = .{},
};
