const BarrierState = @import("../render/types/pass/RenderNode.zig").BarrierState;
const BarrierMask = @import("../render/types/pass/RenderNode.zig").BarrierMask;
const RenderNode = @import("../render/types/pass/RenderNode.zig").RenderNode;
const TextureState = @import("../render/types/res/Texture.zig").TextureState;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const UnionList = @import("../.structures/UnionList.zig").UnionList;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const TexId = @import("../.configs/idConfig.zig").TexId;
const BufId = @import("../.configs/idConfig.zig").BufId;
const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");

const UI_ESTIMATE = 1024;
const renderNodeCount = rc.PASS_MAX + rc.MAX_PASS_ATTRIBUTES + UI_ESTIMATE;

pub const RenderCompilerData = struct {
    pub const RenderNodeRing = UnionList(RenderNode, renderNodeCount);
    renderNodes: RenderNodeRing = .{},
    tempNodes: RenderNodeRing = .{},
    pushData: FixedList(u8, rc.PASS_MAX * 128) = .{}, // Still too small ??
    usedQueries: u8 = 0,

    bufStates: LinkedMap(BarrierState, rc.BUF_MAX * rc.MAX_IN_FLIGHT, BufId, rc.BUF_MAX * rc.MAX_IN_FLIGHT) = .{},
    texStates: LinkedMap(TextureState, rc.TEX_MAX * rc.MAX_IN_FLIGHT, TexId, rc.TEX_MAX * rc.MAX_IN_FLIGHT) = .{},

    swapchainStates: LinkedMap(TextureState, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},
    renderedSwapchains: FixedList(WindowId, rc.MAX_WINDOWS) = .{},

    mask: BarrierMask = .{},
    memBarrierUse: bool = false,

    usedShaders: SimpleMap(ShaderId, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},
};
