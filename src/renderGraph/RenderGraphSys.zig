const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const ViewportData = @import("../viewport/ViewportData.zig").ViewportData;
const RenderGraphData = @import("RenderGraphData.zig").RenderGraphData;
const WindowData = @import("../window/WindowData.zig").WindowData;
const InputData = @import("../input/InputData.zig").InputData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

const PassLoadSys = @import("1_PassLoad.zig").PassLoadSys;
const OutputLoadSys = @import("2_OutputLoad.zig").OutputLoadSys;
const CompositeSys = @import("5.2_Composite.zig").CompositeSys;
const GraphSys2 = @import("5_Graph.zig").GraphSys;
const ResourceSys2 = @import("5.5_Resource.zig").ResourceSys;
const TimelineSys = @import("5.7_Timeline.zig").TimelineSys;
const OptimizerSys2 = @import("6_Optimizer.zig").OptimizerSys;
const LifetimeSys2 = @import("7_Lifetime.zig").LifetimeSys;
const ShareSys2 = @import("8_Share.zig").ShareSys;
const SorterSys2 = @import("9_Sorter.zig").SorterSys;

pub const RenderGraphSys = struct {
    pub fn activateManuelPass(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, name: []const u8) !void {
        const passId = try renderRegistry.getPassId(name);
        if (self.manuelPasses.isKeyUsed(passId) == false) self.manuelPasses.insert(passId, passId);
    }

    pub fn disableManuelPass(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, name: []const u8) !void {
        const passId = try renderRegistry.getPassId(name);
        if (self.manuelPasses.isKeyUsed(passId) == true) self.manuelPasses.remove(passId);
    }

    pub fn build(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, viewportData: *const ViewportData, windowData: *const WindowData, inputData: *const InputData) !void {
        const debug = inputData.renderGraphDebug;

        const start0 = std.time.nanoTimestamp();
        try PassLoadSys.build(&self.passLoad, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: PassLoadSys\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start0)) / 1_000.0});

        const start1 = std.time.nanoTimestamp();
        try OutputLoadSys.build(&self.outputLoad, &self.passLoad, renderRegistry, viewportData, self.manuelPasses.getConstItems(), debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: OutputLoadSys\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start1)) / 1_000.0});

        const start4 = std.time.nanoTimestamp();
        try GraphSys2.build(&self.graph, &self.passLoad, &self.outputLoad, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: GraphSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start4)) / 1_000.0});

        const start2 = std.time.nanoTimestamp();
        try CompositeSys.build(&self.composite, &self.passLoad, &self.outputLoad, &self.graph, renderRegistry, viewportData, windowData, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: CompositeSys\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start2)) / 1_000.0});

        const start3 = std.time.nanoTimestamp();
        try ResourceSys2.build(&self.resource, &self.passLoad, &self.composite, &self.outputLoad, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: ResourceSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start3)) / 1_000.0});

        const start31 = std.time.nanoTimestamp();
        try TimelineSys.build(&self.timeline, &self.passLoad, &self.graph, &self.resource, &self.composite, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: TimelineSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start31)) / 1_000.0});

        const start5 = std.time.nanoTimestamp();
        try OptimizerSys2.build(&self.optimizer, &self.passLoad, &self.graph, &self.composite, &self.resource, renderRegistry, &self.timeline, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: OptimizerSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start5)) / 1_000.0});

        const start6 = std.time.nanoTimestamp();
        try LifetimeSys2.build(&self.lifetime, &self.passLoad, &self.composite, &self.resource, &self.optimizer, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: LifetimeSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start6)) / 1_000.0});

        const start7 = std.time.nanoTimestamp();
        try ShareSys2.build(&self.share, &self.resource, &self.composite, &self.optimizer, &self.lifetime, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: ShareSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start7)) / 1_000.0});

        const start8 = std.time.nanoTimestamp();
        try SorterSys2.build(&self.sorter, &self.composite, &self.optimizer, &self.share, renderRegistry, debug);
        if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: SorterSys2\n", .{@as(f64, @floatFromInt(std.time.nanoTimestamp() - start8)) / 1_000.0});
    }
};
