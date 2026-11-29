const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const ResourceVersion = @import("../renderGraph/components.zig").ResourceVersion;
const SimpleIdMap = @import("../.structures/SimpleIdMap.zig").SimpleIdMap;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const Dependancy = @import("../renderGraph/components.zig").Dependency;
const GraphNode = @import("../renderGraph/components.zig").GraphNode;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const OutputLoadData = @import("2_OutputLoad.zig").OutputLoadData;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const GraphData = struct {
    dependencies: FixedList(Dependancy, rc.PASS_MAX * rc.RESOURCE_MAX) = .{},
    depDedupMap: SimpleIdMap(Dependancy, rc.PASS_MAX, PassId, rc.PASS_MAX, 0) = .{},

    passDepCounters: LinkedIdMap(u16, rc.PASS_MAX, PassId, rc.PASS_MAX, 0) = .{},
    graph: SimpleIdMap(GraphNode, rc.PASS_MAX, PassId, rc.PASS_MAX, 0) = .{},
};

pub const GraphSys = struct {
    pub fn build(self: *GraphData, passLoad: *const PassLoadData, outputLoad: *const OutputLoadData, registry: *const RenderRegistryData, debug: bool) !void {
        self.dependencies.clear();
        self.depDedupMap.clear();

        self.passDepCounters.clear();
        self.graph.clear();

        // Extract Dependencies
        for (outputLoad.activePasses.getConstItems()) |activePass| {
            self.depDedupMap.clear();
            // All Dependency Orderings
            const depRange = passLoad.dependencyRanges.getByKey(activePass);
            const dependencys = passLoad.dependencys.constSlice()[depRange.first..depRange.last];
            for (dependencys) |dep| {
                if (outputLoad.activePasses.isKeyUsed(dep.predecessor) == false) continue; // optional passes filtered
                if (self.depDedupMap.isKeyUsed(dep.predecessor) == false) self.depDedupMap.insert(dep.predecessor, dep);
            }
            // Buffers
            const bufRange = passLoad.bufRanges.getByKey(activePass);
            const bufRefs = passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last];
            for (bufRefs) |bufRef| {
                if (bufRef.rootPassId) |rootPassId| {
                    if (outputLoad.activePasses.isKeyUsed(rootPassId) == false) continue;
                    if (self.depDedupMap.isKeyUsed(rootPassId) == false) self.depDedupMap.insert(rootPassId, .{ .predecessor = rootPassId, .successor = bufRef.passId });
                }
            }
            // Textures
            const texRange = passLoad.texRanges.getByKey(activePass);
            const texRefs = passLoad.texRefs.constSlice()[texRange.first..texRange.last];
            for (texRefs) |texRef| {
                if (texRef.rootPassId) |rootPassId| {
                    if (outputLoad.activePasses.isKeyUsed(rootPassId) == false) continue;
                    if (self.depDedupMap.isKeyUsed(rootPassId) == false) self.depDedupMap.insert(rootPassId, .{ .predecessor = rootPassId, .successor = texRef.passId });
                }
            }
            try self.dependencies.appendSlice(self.depDedupMap.getConstItems());
        }

        // Fill Passes with Buffer Dependancy Count
        for (self.dependencies.constSlice()) |dep| {
            const curDepCount = if (self.passDepCounters.isKeyUsed(dep.successor)) self.passDepCounters.getByKey(dep.successor) else 0;
            self.passDepCounters.upsert(dep.successor, curDepCount + 1);
        }

        // Debug Output
        if (rc.FRAME_GRAPH_DEBUG) {
            std.debug.print("5.GraphExtractor: \n", .{});
            for (self.dependencies.constSlice(), 0..) |dep, index| {
                const predName = try registry.getPassName(dep.predecessor);
                const succName = try registry.getPassName(dep.successor);
                std.debug.print("    {}. {s} -> {s}\n", .{ index, predName, succName });
            }
            std.debug.print("\n", .{});
            for (0..self.passDepCounters.getLength()) |i| {
                const passDepCount = self.passDepCounters.getByIndex(@intCast(i));
                const passId = self.passDepCounters.getKeyByIndex(@intCast(i));
                const passName = try registry.getPassName(passId);
                std.debug.print("- Pass {s}: Dependancies {}\n", .{ passName, passDepCount });
            }
            std.debug.print("\n", .{});
        }

        for (outputLoad.activePasses.getConstItems()) |pass| {
            if (self.passDepCounters.isKeyUsed(pass) == false) {
                self.graph.insert(pass, .{ .passId = pass, .level = 0 });
            }
        }

        var readIndex: u32 = 0;
        while (readIndex < self.graph.getLength()) {
            const pass = self.graph.getByIndex(readIndex);
            readIndex += 1;
            const nextLevel = pass.level + 2;

            for (self.dependencies.constSlice()) |dep| {
                if (dep.predecessor == pass.passId) {
                    const ptr = self.passDepCounters.getPtrByKey(dep.successor);
                    ptr.* -= 1;
                    if (ptr.* == 0) self.graph.insert(dep.successor, .{ .passId = dep.successor, .level = nextLevel });
                }
            }
        }

        // Graph Validation Check
        const orderedCount = self.graph.getLength();
        const totalCount = outputLoad.activePasses.getLength();

        if (orderedCount != totalCount) {
            std.debug.print("ERROR: 4.0.GraphExtractor: {} of {} passes scheduled! Graph has a cycle\n", .{ orderedCount, totalCount });
            // Passes in unorderedPasses but not in orderedPasses
            for (outputLoad.activePasses.getConstItems()) |passId| {
                if (self.graph.isKeyUsed(passId) == false) {
                    const openDeps = if (self.passDepCounters.isKeyUsed(passId)) self.passDepCounters.getByKey(passId) else 0;
                    const passString = try registry.getPassName(passId);
                    std.debug.print("  stuck: {s} (still waiting on {} deps)\n", .{ passString, openDeps });
                }
            }
            for (self.dependencies.constSlice()) |dep| {
                const predStuck = !self.graph.isKeyUsed(dep.predecessor);
                const succStuck = !self.graph.isKeyUsed(dep.successor);

                if (predStuck and succStuck) {
                    const predName = try registry.getPassName(dep.predecessor);
                    const succName = try registry.getPassName(dep.successor);
                    std.debug.print("    {s} --> {s}\n", .{ predName, succName });
                }
            }
            return error.GraphHasCycle;
        }

        // Debug
        if (debug) {
            std.debug.print("5.GraphSys:\n", .{});
            for (self.graph.getConstItems(), 0..) |pass, i| {
                const passName = try registry.getPassName(pass.passId);
                std.debug.print("- Nr. {}: .( .level = {}, .pass = {s})\n", .{ i, pass.level, passName });
            }
            std.debug.print("\n", .{});
        }
    }
};
