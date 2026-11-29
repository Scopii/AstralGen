const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const GraphMemoryNode = @import("../renderGraph/components.zig").GraphMemoryNode;
const TexReference = @import("../renderGraph/components.zig").TexReference;
const BufReference = @import("../renderGraph/components.zig").BufReference;
const SimpleIdMap = @import("../.structures/SimpleIdMap.zig").SimpleIdMap;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const NodeAccess = @import("../renderGraph/components.zig").NodeAccess;
const PassRange = @import("../renderGraph/components.zig").PassRange;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const ResourceData = @import("5.5_Resource.zig").ResourceData;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const PassId = @import("../.configs/idConfig.zig").PassId;
const GraphData = @import("5_Graph.zig").GraphData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const TimelineData = struct {
    bufTimeline: LinkedIdMap(PassRange, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},
    bufRefs: FixedList(NodeAccess, rc.BUF_MAX * rc.PASS_MAX) = .{},

    texTimeline: LinkedIdMap(PassRange, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},
    texRefs: FixedList(NodeAccess, (rc.TEX_MAX * rc.PASS_MAX) + rc.MAX_WINDOWS * 4) = .{},
};

pub const TimelineSys = struct {
    pub fn build(
        self: *TimelineData,
        passLoad: *const PassLoadData,
        _: *const GraphData,
        resource: *const ResourceData,
        composite: *const CompositeData,
        registry: *const RenderRegistryData,
        debug: bool,
    ) !void {
        self.bufTimeline.clear();
        self.bufRefs.clear();
        self.texTimeline.clear();
        self.texRefs.clear();

        for (composite.compositeGraph.constSlice()) |graphNode| {
            switch (graphNode.element) {
                .passId => |passId| {
                    const bufRange = passLoad.bufRanges.getByKey(passId);
                    const bufRefs = passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last];

                    // Count all BufPassId References
                    for (bufRefs) |bufRef| {
                        if (self.bufTimeline.isKeyUsed(bufRef.bufPassId) == false) {
                            self.bufTimeline.insert(bufRef.bufPassId, .{ .start = 0, .length = 1 });
                        } else self.bufTimeline.getPtrByKey(bufRef.bufPassId).length += 1;
                    }

                    const texRange = passLoad.texRanges.getByKey(passId);
                    const texRefs = passLoad.texRefs.constSlice()[texRange.first..texRange.last];

                    // Count all TexPassId References
                    for (texRefs) |texRef| {
                        if (self.texTimeline.isKeyUsed(texRef.texPassId) == false) {
                            self.texTimeline.insert(texRef.texPassId, .{ .start = 0, .length = 1 });
                        } else self.texTimeline.getPtrByKey(texRef.texPassId).length += 1;
                    }
                },
                .compositeIndex => |compIndex| {
                    const comp = composite.composites.constSlice()[compIndex];
                    const texPassId = comp.srcTexPassId;

                    if (self.texTimeline.isKeyUsed(texPassId) == false) {
                        self.texTimeline.insert(texPassId, .{ .start = 0, .length = 1 });
                    } else self.texTimeline.getPtrByKey(texPassId).length += 1;
                },
            }
        }

        // Assigning all BufPassId Reference Ranges
        var lastTexEnd: u16 = 0;
        for (self.texTimeline.getItems()) |*texRefRange| {
            texRefRange.start = lastTexEnd;
            lastTexEnd += texRefRange.length;
            texRefRange.length = 0;
        }

        var lastBufEnd: u16 = 0;
        for (self.bufTimeline.getItems()) |*bufRefRange| {
            bufRefRange.start = lastBufEnd;
            lastBufEnd += bufRefRange.length;
            bufRefRange.length = 0;
        }

        // Filling Buffer References into Ranges
        for (composite.compositeGraph.constSlice(), 0..) |graphNode, nodeIndex| {
            switch (graphNode.element) {
                .passId => |passId| {
                    // Buf Refs of Pass
                    const bufRange = passLoad.bufRanges.getByKey(passId);
                    const bufRefs = passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last];

                    for (bufRefs) |bufRef| {
                        const timelineRange = self.bufTimeline.getPtrByKey(bufRef.bufPassId);

                        const nodeAccess = NodeAccess{ .nodeIndex = @intCast(nodeIndex), .isWrite = bufRef.isWrite, .nodeTyp = .Pass, .rootPassId = bufRef.rootPassId };

                        self.bufRefs.buffer[timelineRange.start + timelineRange.length] = nodeAccess;
                        timelineRange.length += 1;
                        self.bufRefs.len += 1;
                    }

                    const texRange = passLoad.texRanges.getByKey(passId);
                    const texRefs = passLoad.texRefs.constSlice()[texRange.first..texRange.last];

                    for (texRefs) |texRef| {
                        const timelineRange = self.texTimeline.getPtrByKey(texRef.texPassId);

                        const nodeAccess = NodeAccess{ .nodeIndex = @intCast(nodeIndex), .isWrite = texRef.isWrite, .nodeTyp = .Pass, .rootPassId = texRef.rootPassId };

                        self.texRefs.buffer[timelineRange.start + timelineRange.length] = nodeAccess;
                        timelineRange.length += 1;
                        self.texRefs.len += 1;
                    }
                },
                .compositeIndex => |compIndex| {
                    const comp = composite.composites.constSlice()[compIndex];
                    const texPassId = comp.srcTexPassId;

                    const timelineRange = self.texTimeline.getPtrByKey(texPassId);

                    const nodeAccess = NodeAccess{ .nodeIndex = @intCast(nodeIndex), .isWrite = false, .nodeTyp = .Composite, .rootPassId = null };

                    self.texRefs.buffer[timelineRange.start + timelineRange.length] = nodeAccess;
                    timelineRange.length += 1;
                    self.texRefs.len += 1;
                },
            }
        }

        // Buffer Timeline Validation
        for (self.bufTimeline.getConstItems(), 0..) |bufTimeline, i| {
            const bufPassId = self.bufTimeline.getKeyByIndex(@intCast(i));
            const refs = self.bufRefs.constSlice()[bufTimeline.start .. bufTimeline.start + bufTimeline.length];

            if (resource.transientBufDescs.isKeyUsed(bufPassId) and refs[0].isWrite == false) {
                const bufName = try registry.getBufferName(bufPassId);
                const firstNode = composite.compositeGraph.constSlice()[refs[0].nodeIndex];
                const passName = try registry.getPassName(firstNode.element.passId);
                std.debug.print("ERROR: 5.7.Timeline: {s} reads transient Buffer {s} before any pass wrote it\n", .{ passName, bufName });
                return error.TransientReadBeforeWrite;
            }

            var lastWriter: ?PassId = null;
            var prevLevel: u16 = 0;
            var prevWasWrite = false;

            for (refs, 0..) |ref, index| {
                const node = composite.compositeGraph.constSlice()[ref.nodeIndex];

                if (index > 0 and node.level == prevLevel and (prevWasWrite or ref.isWrite)) {
                    const bufName = try registry.getBufferName(bufPassId);
                    const passName = try registry.getPassName(node.element.passId);
                    std.debug.print("ERROR: 5.7.Timeline: {s} has same-level hazard on Buf ({s}) at level {}\n", .{ passName, bufName, node.level });
                    return error.BufferVersionConflict;
                }

                if (ref.rootPassId != lastWriter) {
                    const bufName = try registry.getBufferName(bufPassId);
                    const passName = try registry.getPassName(node.element.passId);
                    std.debug.print("ERROR: 5.7.Timeline: {s} uses Buf ({s}) with stale or missing .from\n", .{ passName, bufName });
                    return error.BufferVersionConflict;
                }

                if (ref.isWrite) lastWriter = node.element.passId;
                prevLevel = node.level;
                prevWasWrite = ref.isWrite;
            }
        }

        // Texture Timeline Validation
        for (self.texTimeline.getConstItems(), 0..) |texTimeline, i| {
            const texPassId = self.texTimeline.getKeyByIndex(@intCast(i));
            const refs = self.texRefs.constSlice()[texTimeline.start .. texTimeline.start + texTimeline.length];

            if (resource.transientTexDescs.isKeyUsed(texPassId) and refs[0].isWrite == false) {
                const texName = try registry.getTextureName(texPassId);
                std.debug.print("ERROR: 5.7.Timeline: Transient Texture {s} is read before any pass wrote it\n", .{texName});
                return error.TransientReadBeforeWrite;
            }

            var lastWriter: ?PassId = null;
            var prevLevel: u16 = 0;
            var prevWasWrite = false;

            for (refs, 0..) |ref, index| {
                const node = composite.compositeGraph.constSlice()[ref.nodeIndex];

                if (index > 0 and node.level == prevLevel and (prevWasWrite or ref.isWrite)) {
                    const texName = try registry.getTextureName(texPassId);
                    std.debug.print("ERROR: 5.7.Timeline: Same-level hazard on Tex ({s}) at level {}\n", .{ texName, node.level });
                    return error.TextureVersionConflict;
                }

                switch (node.element) {
                    .passId => |passId| {
                        if (ref.rootPassId != lastWriter) {
                            const texName = try registry.getTextureName(texPassId);
                            const passName = try registry.getPassName(passId);
                            std.debug.print("ERROR: 5.7.Timeline: {s} uses Tex ({s}) with stale or missing .from\n", .{ passName, texName });
                            return error.TextureVersionConflict;
                        }
                        if (ref.isWrite) lastWriter = passId;
                    },
                    .compositeIndex => {},
                }

                prevLevel = node.level;
                prevWasWrite = ref.isWrite;
            }
        }

        // Debug Output
        if (debug) {
            std.debug.print("5.7.TimelineSys: \n", .{});
            // Buffers
            for (self.bufTimeline.getConstItems(), 0..) |bufTimeline, index| {
                const bufPassId = self.bufTimeline.getKeyByIndex(@intCast(index));
                const bufName = try registry.getBufferName(bufPassId);
                std.debug.print("  - Buf Timeline ({s}) (Index {} -> {}):\n", .{ bufName, bufTimeline.start, bufTimeline.length + bufTimeline.start });

                std.debug.print("       ", .{});
                for (self.bufRefs.constSlice()[bufTimeline.start .. bufTimeline.start + bufTimeline.length]) |bufRef| {
                    const graphNode = composite.compositeGraph.constSlice()[bufRef.nodeIndex];

                    const name = switch (graphNode.element) {
                        .passId => |passId| try registry.getPassName(passId),
                        .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                    };

                    const accessTyp = if (bufRef.isWrite) "W" else "R";
                    std.debug.print("[{s}: '{s}' ({s}) (L:{})] ", .{ @tagName(bufRef.nodeTyp), name, accessTyp, graphNode.level });
                }
                std.debug.print("\n\n", .{});
            }
            // Textures
            for (self.texTimeline.getConstItems(), 0..) |texTimeline, index| {
                const texPassId = self.texTimeline.getKeyByIndex(@intCast(index));
                const texName = try registry.getTextureName(texPassId);
                std.debug.print("  - Tex Timeline ({s}) (Index {} -> {}):\n", .{ texName, texTimeline.start, texTimeline.length + texTimeline.start });

                std.debug.print("       ", .{});
                for (self.texRefs.constSlice()[texTimeline.start .. texTimeline.start + texTimeline.length]) |texRef| {
                    const graphNode = composite.compositeGraph.constSlice()[texRef.nodeIndex];

                    const name = switch (graphNode.element) {
                        .passId => |passId| try registry.getPassName(passId),
                        .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                    };

                    const accessTyp = if (texRef.isWrite) "W" else "R";
                    std.debug.print("[{s}: '{s}' ({s}) (L:{})] ", .{ @tagName(texRef.nodeTyp), name, accessTyp, graphNode.level });
                }
                std.debug.print("\n\n", .{});
            }

            std.debug.print("\n", .{});
        }
    }
};
