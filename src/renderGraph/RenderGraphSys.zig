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
const GraphSys = @import("5_Graph.zig").GraphSys;
const ResourceSys = @import("5.5_Resource.zig").ResourceSys;
const TimelineSys = @import("5.7_Timeline.zig").TimelineSys;
const OptimizerSys = @import("6_Optimizer.zig").OptimizerSys;
const LifetimeSys = @import("7_Lifetime.zig").LifetimeSys;
const ShareSys = @import("8_Share.zig").ShareSys;
const SorterSys = @import("9_Sorter.zig").SorterSys;

pub const RenderGraphSys = struct {
    pub fn activateManualPass(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, name: []const u8) !void {
        const passId = try renderRegistry.getPassId(name);
        if (self.manualPasses.isKeyUsed(passId) == false) self.manualPasses.insert(passId, passId);
    }

    pub fn disableManualPass(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, name: []const u8) !void {
        const passId = try renderRegistry.getPassId(name);
        if (self.manualPasses.isKeyUsed(passId) == true) self.manualPasses.remove(passId);
    }

    pub fn build(self: *RenderGraphData, renderRegistry: *const RenderRegistryData, viewportData: *const ViewportData, windowData: *const WindowData, inputData: *const InputData, io: std.Io) !void {
        const debug = inputData.renderGraphDebug;

        const registryUpdate = self.registryUpdateTracker != renderRegistry.updateCounter;
        const viewportUpdate = self.viewportUpdateTracker != viewportData.updateCounter;
        const windowUpdate = self.windowUpdateTracker != windowData.updateCounter;

        if (registryUpdate or debug) {
            self.registryUpdateTracker = renderRegistry.updateCounter;

            const start0 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try PassLoadSys.build(&self.passLoad, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: PassLoadSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start0)) / 1_000.0});
        }

        if (registryUpdate or viewportUpdate or windowUpdate or debug) {
            self.viewportUpdateTracker = viewportData.updateCounter;
            self.windowUpdateTracker = windowData.updateCounter;

            const start1 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try OutputLoadSys.build(&self.outputLoad, &self.passLoad, renderRegistry, viewportData, self.manualPasses.getConstItems(), debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: OutputLoadSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start1)) / 1_000.0});

            const start4 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try GraphSys.build(&self.graph, &self.passLoad, &self.outputLoad, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: GraphSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start4)) / 1_000.0});

            const start2 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try CompositeSys.build(&self.composite, &self.passLoad, &self.outputLoad, &self.graph, renderRegistry, viewportData, windowData, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: CompositeSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start2)) / 1_000.0});

            const start3 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try ResourceSys.build(&self.resource, &self.passLoad, &self.composite, &self.outputLoad, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: ResourceSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start3)) / 1_000.0});

            const start31 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try TimelineSys.build(&self.timeline, &self.passLoad, &self.resource, &self.composite, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: TimelineSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start31)) / 1_000.0});

            const start5 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try OptimizerSys.build(&self.optimizer, &self.passLoad, &self.graph, &self.composite, &self.resource, renderRegistry, &self.timeline, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: OptimizerSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start5)) / 1_000.0});

            const start6 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try LifetimeSys.build(&self.lifetime, &self.passLoad, &self.composite, &self.resource, &self.optimizer, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: LifetimeSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start6)) / 1_000.0});

            const start7 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try ShareSys.build(&self.share, &self.resource, &self.composite, &self.optimizer, &self.lifetime, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: ShareSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start7)) / 1_000.0});

            const start8 = std.Io.Timestamp.now(io, .awake).nanoseconds;
            try SorterSys.build(&self.sorter, &self.composite, &self.optimizer, &self.share, renderRegistry, debug);
            if (rc.FRAME_GRAPH_TIMERS) std.debug.print("{d:.3} us: SorterSys\n", .{@as(f64, @floatFromInt(std.Io.Timestamp.now(io, .awake).nanoseconds - start8)) / 1_000.0});
        }
    }
};
