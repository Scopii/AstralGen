const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const BufLifetime = @import("../renderGraph/components.zig").BufLifetime;
const TexLifetime = @import("../renderGraph/components.zig").TexLifetime;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const OptimizerData = @import("6_Optimizer.zig").OptimizerData;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const TimelineData = @import("5.7_Timeline.zig").TimelineData;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const ResourceData = @import("5.5_Resource.zig").ResourceData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const LifetimeData = struct {
    bufLifetimeMap: LinkedIdMap(BufLifetime, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},
    texLifetimeMap: LinkedIdMap(TexLifetime, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},

    bufLifetimes: FixedList(BufLifetime, rc.BUF_MAX) = .{},
    texLifetimes: FixedList(TexLifetime, rc.TEX_MAX) = .{},
};

pub const LifetimeSys = struct {
    pub fn build(
        self: *LifetimeData,
        passLoad: *const PassLoadData,
        composite: *const CompositeData,
        resource: *const ResourceData,
        optimizer: *const OptimizerData,
        registry: *const RenderRegistryData,
        debug: bool,
    ) !void {
        self.bufLifetimeMap.clear();
        self.texLifetimeMap.clear();
        self.bufLifetimes.clear();
        self.texLifetimes.clear();

        for (optimizer.graphMemNodes.constSlice(), 0..) |graphMemNode, graphMemIndex| {
            const position: u16 = @intCast(graphMemIndex);

            switch (graphMemNode.element) {
                .passId => |passId| {
                    // Buf Refs of Pass
                    const bufRange = passLoad.bufRanges.getByKey(passId);
                    const bufRefs = passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last];

                    for (bufRefs) |bufRef| {
                        const bufPassId = bufRef.bufPassId;
                        if (resource.transientBufDescs.isKeyUsed(bufPassId) == false) continue; // ONLY TRANSIENT

                        if (self.bufLifetimeMap.isKeyUsed(bufPassId) == false) {
                            self.bufLifetimeMap.upsert(bufPassId, BufLifetime{ .bufPassId = bufPassId, .earliest = position, .latest = position });
                        } else {
                            var lifetime = self.bufLifetimeMap.getPtrByKey(bufPassId);
                            if (position < lifetime.earliest) lifetime.earliest = position;
                            if (position > lifetime.latest) lifetime.latest = position;
                        }
                    }

                    const texRange = passLoad.texRanges.getByKey(passId);
                    const texRefs = passLoad.texRefs.constSlice()[texRange.first..texRange.last];

                    for (texRefs) |texRef| {
                        const texPassId = texRef.texPassId;
                        if (resource.transientTexDescs.isKeyUsed(texPassId) == false) continue; // ONLY TRANSIENT

                        if (self.texLifetimeMap.isKeyUsed(texPassId) == false) {
                            const lifetime = TexLifetime{ .texPassId = texPassId, .earliest = position, .latest = position, .firstUseIsAttachment = texRef.usage.colorAtt or texRef.usage.depthAtt };
                            self.texLifetimeMap.upsert(texPassId, lifetime);
                        } else {
                            var lifetime = self.texLifetimeMap.getPtrByKey(texPassId);
                            if (position < lifetime.earliest) {
                                lifetime.earliest = position;
                                lifetime.firstUseIsAttachment = texRef.usage.colorAtt or texRef.usage.depthAtt; // follows the earliest pass
                            }
                            if (position > lifetime.latest) lifetime.latest = position;
                        }
                    }
                },
                .compositeIndex => |compIndex| {
                    const comp = composite.composites.constSlice()[compIndex];
                    const texPassId = comp.srcTexPassId;

                    if (self.texLifetimeMap.isKeyUsed(texPassId) == false) {
                        const lifetime = TexLifetime{ .texPassId = texPassId, .earliest = position, .latest = position };
                        self.texLifetimeMap.upsert(texPassId, lifetime);
                    } else {
                        var lifetime = self.texLifetimeMap.getPtrByKey(texPassId);
                        if (position < lifetime.earliest) lifetime.earliest = position;
                        if (position > lifetime.latest) lifetime.latest = position;
                    }
                },
            }
        }

        try self.bufLifetimes.appendSlice(self.bufLifetimeMap.getConstItems());

        self.bufLifetimes.selectionSort(greaterGroup);
        // self.bufLifetimes.defeatingQuicksort(lessThanGroup);

        try self.texLifetimes.appendSlice(self.texLifetimeMap.getConstItems());

        self.texLifetimes.selectionSort(greaterGroup);
        // self.texLifetimes.defeatingQuicksort(lessThanGroup);

        // Debug
        if (debug) {
            std.debug.print("7.Lifetime: \n", .{});

            for (self.bufLifetimes.constSlice()) |bufLifetime| {
                const bufName = try registry.getBufferName(bufLifetime.bufPassId);

                const firstNode = optimizer.graphMemNodes.constSlice()[bufLifetime.earliest];
                const firstName = switch (firstNode.element) {
                    .passId => |passId| try registry.getPassName(passId),
                    .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                };
                const firstTag = switch (firstNode.element) {
                    .passId => "Pass",
                    .compositeIndex => "Comp",
                };

                const lastNode = optimizer.graphMemNodes.constSlice()[bufLifetime.latest];

                const lastName = switch (lastNode.element) {
                    .passId => |passId| try registry.getPassName(passId),
                    .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                };
                const lastTag = switch (lastNode.element) {
                    .passId => "Pass",
                    .compositeIndex => "Comp",
                };
                std.debug.print("- Transient Buf ({s}): ({} -> {}) ({s}: '{s}') -> ({s}: '{s}')\n", .{ bufName, bufLifetime.earliest, bufLifetime.latest, firstTag, firstName, lastTag, lastName });
            }

            for (self.texLifetimes.constSlice()) |texLifetime| {
                const texName = try registry.getTextureName(texLifetime.texPassId);

                const firstNode = optimizer.graphMemNodes.constSlice()[texLifetime.earliest];
                const firstName = switch (firstNode.element) {
                    .passId => |passId| try registry.getPassName(passId),
                    .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                };
                const firstTag = switch (firstNode.element) {
                    .passId => "Pass",
                    .compositeIndex => "Comp",
                };

                const lastNode = optimizer.graphMemNodes.constSlice()[texLifetime.latest];

                const lastName = switch (lastNode.element) {
                    .passId => |passId| try registry.getPassName(passId),
                    .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                };
                const lastTag = switch (lastNode.element) {
                    .passId => "Pass",
                    .compositeIndex => "Comp",
                };
                std.debug.print("- Transient Tex ({s}): ({} -> {}) ({s}: '{s}') -> ({s}: '{s}')\n", .{ texName, texLifetime.earliest, texLifetime.latest, firstTag, firstName, lastTag, lastName });
            }
            std.debug.print("\n", .{});
        }
    }
};

fn lessThanGroup(group1: anytype, group2: anytype) bool {
    if (group1.earliest != group2.earliest) return group1.earliest < group2.earliest;
    return group1.last < group2.last;
}

fn greaterGroup(group1: anytype, group2: anytype) bool {
    if (group1.earliest != group2.earliest) return group1.earliest > group2.earliest;
    return group1.latest > group2.latest;
}
