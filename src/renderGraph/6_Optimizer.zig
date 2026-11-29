const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const GraphMemoryNode = @import("../renderGraph/components.zig").GraphMemoryNode;
const PassRefRange = @import("../renderGraph/components.zig").PassRefRange;
const SimpleIdMap = @import("../.structures/SimpleIdMap.zig").SimpleIdMap;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const Lifetime = @import("../renderGraph/components.zig").Lifetime;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const TimelineData = @import("5.7_Timeline.zig").TimelineData;
const ResourceData = @import("5.5_Resource.zig").ResourceData;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const PassId = @import("../.configs/idConfig.zig").PassId;
const GraphData = @import("5_Graph.zig").GraphData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const OptimizerData = struct {
    bufLevelLifetimes: LinkedIdMap(Lifetime, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},
    texLevelLifetimes: LinkedIdMap(Lifetime, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},

    graphMemNodes: FixedList(GraphMemoryNode, rc.PASS_MAX + (rc.MAX_WINDOWS * 4)) = .{},
};

pub const OptimizerSys = struct {
    pub fn build(
        self: *OptimizerData,
        passLoad: *const PassLoadData,
        _: *const GraphData,
        composite: *const CompositeData,
        resource: *const ResourceData,
        registry: *const RenderRegistryData,
        timeline: *const TimelineData,
        debug: bool,
    ) !void {
        self.bufLevelLifetimes.clear();
        self.texLevelLifetimes.clear();
        self.graphMemNodes.clear();

        for (0..resource.transientBufDescs.getLength()) |index| {
            const bufPassId = resource.transientBufDescs.getKeyByIndex(@intCast(index));
            const bufTimeline = timeline.bufTimeline.getByKey(bufPassId);

            const firstRef = timeline.bufRefs.constSlice()[bufTimeline.start];
            const lastRef = timeline.bufRefs.constSlice()[bufTimeline.start + bufTimeline.length - 1];

            const firstNode = composite.compositeGraph.constSlice()[firstRef.nodeIndex];
            const lastNode = composite.compositeGraph.constSlice()[lastRef.nodeIndex];

            self.bufLevelLifetimes.insert(bufPassId, Lifetime{ .earliest = firstNode.level, .latest = lastNode.level });
        }

        for (0..resource.transientTexDescs.getLength()) |index| {
            const texPassId = resource.transientTexDescs.getKeyByIndex(@intCast(index));
            const texTimeline = timeline.texTimeline.getByKey(texPassId);

            const firstRef = timeline.texRefs.constSlice()[texTimeline.start];
            const lastRef = timeline.texRefs.constSlice()[texTimeline.start + texTimeline.length - 1];

            const firstNode = composite.compositeGraph.constSlice()[firstRef.nodeIndex];
            const lastNode = composite.compositeGraph.constSlice()[lastRef.nodeIndex];

            self.texLevelLifetimes.insert(texPassId, Lifetime{ .earliest = firstNode.level, .latest = lastNode.level });
        }

        // Debug Output
        if (debug) {
            std.debug.print("6.GraphOptimizer: \n", .{});
            for (self.bufLevelLifetimes.getConstItems(), 0..) |graphLifetime, index| {
                const bufPassId = self.bufLevelLifetimes.getKeyByIndex(@intCast(index));
                const bufName = try registry.getBufferName(bufPassId);
                std.debug.print("- Buf Graph Lifetime: (Level {} -> {}) {s} \n", .{ graphLifetime.earliest, graphLifetime.latest, bufName });
            }
            for (self.texLevelLifetimes.getConstItems(), 0..) |graphLifetime, index| {
                const texPassId = self.texLevelLifetimes.getKeyByIndex(@intCast(index));
                const texName = try registry.getTextureName(texPassId);
                std.debug.print("- Tex Graph Lifetime: (Level {} -> {}) {s} \n", .{ graphLifetime.earliest, graphLifetime.latest, texName });
            }
            std.debug.print("\n", .{});
        }

        // Extend GraphNodes to GraphMemoryNodes
        for (composite.compositeGraph.constSlice()) |graphNode| {
            var usedBytes: u64 = 0;
            var bornBytes: u64 = 0;
            var dyingBytes: u64 = 0;

            switch (graphNode.element) {
                .passId => |passId| {
                    const bufRange = passLoad.bufRanges.getByKey(passId);
                    const texRange = passLoad.texRanges.getByKey(passId);

                    for (passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last]) |bufRef| {
                        const bufPassId = bufRef.bufPassId;
                        if (self.bufLevelLifetimes.isKeyUsed(bufPassId) == true) {
                            const lifetime = self.bufLevelLifetimes.getByKey(bufPassId);
                            const bytes = resource.transientBufDescs.getByKey(bufPassId).guessMemoryCost();
                            usedBytes += bytes;

                            if (lifetime.earliest == graphNode.level and lifetime.earliest != graphNode.level) bornBytes += bytes;
                            if (lifetime.latest == graphNode.level and lifetime.latest != graphNode.level) dyingBytes += bytes;
                        }
                    }

                    for (passLoad.texRefs.constSlice()[texRange.first..texRange.last]) |texRef| {
                        const texPassId = texRef.texPassId;
                        if (self.texLevelLifetimes.isKeyUsed(texPassId) == true) {
                            const lifetime = self.texLevelLifetimes.getByKey(texPassId);
                            const bytes = resource.transientTexDescs.getByKey(texPassId).guessMemoryCost();
                            usedBytes += bytes;

                            if (lifetime.earliest == graphNode.level and lifetime.earliest != graphNode.level) bornBytes += bytes;
                            if (lifetime.latest == graphNode.level and lifetime.latest != graphNode.level) dyingBytes += bytes;
                        }
                    }
                },
                .compositeIndex => |_| {},
            }

            const castedBornBytes: i64 = @intCast(bornBytes);
            const castedDyingBytes: i64 = @intCast(dyingBytes);
            const graphMemNode = GraphMemoryNode{ .level = graphNode.level, .element = graphNode.element, .memWeight = castedBornBytes - castedDyingBytes };
            self.graphMemNodes.append(graphMemNode) catch std.debug.print("ERROR: 4.5.PassOptimizer: Append to graphMemNodes failed!", .{});
        }

        if (rc.FRAME_GRAPH_SKIP_OPTIMIZE == false) self.graphMemNodes.selectionSort(greaterGraphMemNode);

        // Debug Output 2
        if (debug) {
            for (self.graphMemNodes.constSlice(), 0..) |graphNode, i| {
                const name = switch (graphNode.element) {
                    .passId => |passId| try registry.getPassName(passId),
                    .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                };
                const tag = switch (graphNode.element) {
                    .passId => "Pass",
                    .compositeIndex => "Comp",
                };
                std.debug.print("- Nr. {}: .( .level = {}, .{s} = {s}, .memWeight = {} )\n", .{ i, graphNode.level, tag, name, graphNode.memWeight });
            }
            std.debug.print("\n", .{});
        }
    }
};

fn greaterGraphMemNode(graphMemNode1: anytype, graphMemNode2: anytype) bool {
    if (graphMemNode1.level == graphMemNode2.level) {
        if (graphMemNode1.memWeight > graphMemNode2.memWeight) return true else return false;
    }

    if (graphMemNode1.level > graphMemNode2.level) return true;
    return false;
}
