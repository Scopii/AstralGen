const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");

pub const RenderGraphData = struct {
    registryUpdateTracker: u64 = 0,
    viewportUpdateTracker: u64 = 0,
    windowUpdateTracker: u64 = 0,

    manualPasses: LinkedMap(PassId, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},

    passLoad: @import("1_PassLoad.zig").PassLoadData = .{},
    outputLoad: @import("2_OutputLoad.zig").OutputLoadData = .{},
    graph: @import("5_Graph.zig").GraphData = .{},
    composite: @import("5.2_Composite.zig").CompositeData = .{},
    resource: @import("5.5_Resource.zig").ResourceData = .{},
    timeline: @import("5.7_Timeline.zig").TimelineData = .{},
    optimizer: @import("6_Optimizer.zig").OptimizerData = .{},
    lifetime: @import("7_Lifetime.zig").LifetimeData = .{},
    share: @import("8_Share.zig").ShareData = .{},
    sorter: @import("9_Sorter.zig").SorterData = .{},
};
