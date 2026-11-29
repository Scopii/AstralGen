const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const SharedTexture = @import("../renderGraph/components.zig").SharedTexture;
const SharedBuffer = @import("../renderGraph/components.zig").SharedBuffer;
const PassRefRange = @import("../renderGraph/components.zig").PassRefRange;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const SimpleIdMap = @import("../.structures/SimpleIdMap.zig").SimpleIdMap;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const OptimizerData = @import("6_Optimizer.zig").OptimizerData;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const ResourceData = @import("5.5_Resource.zig").ResourceData;
const LifetimeData = @import("7_Lifetime.zig").LifetimeData;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const ShareData = struct {
    sharedBuffers: SimpleIdMap(SharedBuffer, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},
    sharedTextures: SimpleIdMap(SharedTexture, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},

    bufClears: FixedList(struct { bufPassId: BufPassId, passPosition: u16 }, rc.BUF_MAX) = .{},
    bufClearIndices: LinkedMap(PassRefRange, rc.PASS_MAX + (rc.MAX_WINDOWS * 4), u16, rc.PASS_MAX + (rc.MAX_WINDOWS * 4), 0) = .{},

    texAttClears: LinkedIdMap(PassId, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},
    texClears: FixedList(struct { texPassId: TexPassId, passPosition: u16 }, rc.TEX_MAX) = .{},
    texClearIndices: LinkedMap(PassRefRange, rc.PASS_MAX + (rc.MAX_WINDOWS * 4), u16, rc.PASS_MAX + (rc.MAX_WINDOWS * 4), 0) = .{},
};

pub const ShareSys = struct {
    pub fn build(
        self: *ShareData,
        resource: *const ResourceData,
        composite: *const CompositeData,
        optimizer: *const OptimizerData,
        lifetime: *const LifetimeData,
        registry: *const RenderRegistryData,
        debug: bool,
    ) !void {
        // Cleanup and Prep
        self.sharedBuffers.clear();
        self.sharedTextures.clear();

        self.bufClearIndices.clear();
        self.bufClears.clear();

        self.texAttClears.clear();
        self.texClearIndices.clear();
        self.texClears.clear();

        // Building Buf Clears (Based on Lifetimes being Sorted)
        for (lifetime.bufLifetimes.constSlice()) |bufLifetime| {
            try self.bufClears.append(.{ .bufPassId = bufLifetime.bufPassId, .passPosition = bufLifetime.earliest });

            const nodeIndex = bufLifetime.earliest;

            if (self.bufClearIndices.isKeyUsed(nodeIndex) == false) {
                self.bufClearIndices.insert(nodeIndex, .{ .first = @intCast(self.bufClears.len - 1), .last = @intCast(self.bufClears.len) });
            } else self.bufClearIndices.getPtrByKey(nodeIndex).last = @intCast(self.bufClears.len);
        }

        // Building Tex Clears (Based on Lifetimes being Sorted)
        for (lifetime.texLifetimes.constSlice()) |texLifetime| {
            const nodeIndex = texLifetime.earliest;

            if (rc.FRAME_GRAPH_ALLOW_LOAD_OP_CLEAR == true) {
                switch (optimizer.graphMemNodes.constSlice()[nodeIndex].element) {
                    .passId => |passId| {
                        if (texLifetime.firstUseIsAttachment) {
                            self.texAttClears.upsert(texLifetime.texPassId, passId);
                            continue;
                        }
                    },
                    .compositeIndex => {},
                }
            }

            try self.texClears.append(.{ .texPassId = texLifetime.texPassId, .passPosition = texLifetime.earliest });

            if (self.texClearIndices.isKeyUsed(nodeIndex) == false) {
                self.texClearIndices.insert(nodeIndex, .{ .first = @intCast(self.texClears.len - 1), .last = @intCast(self.texClears.len) });
            } else self.texClearIndices.getPtrByKey(nodeIndex).last = @intCast(self.texClears.len);
        }

        // Buffer Share
        for (lifetime.bufLifetimes.constSlice()) |bufLifetime| {
            var candidateIndex: ?u16 = null;
            const bufPassId = bufLifetime.bufPassId;
            const newDesc = resource.transientBufDescs.getByKey(bufPassId);

            const earliest = if (rc.FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES) optimizer.graphMemNodes.constSlice()[bufLifetime.earliest].level else bufLifetime.earliest;
            const latest = if (rc.FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES) optimizer.graphMemNodes.constSlice()[bufLifetime.latest].level else bufLifetime.latest;

            if (rc.FRAME_GRAPH_SKIP_SHARING == false) {
                for (self.sharedBuffers.getItems(), 0..) |*physLifetime, index| {
                    const candidateDesc = physLifetime.bufDesc;

                    if (physLifetime.latest < earliest) {
                        if (bufDescEqual(&newDesc, &candidateDesc)) {
                            physLifetime.latest = latest;
                            candidateIndex = @intCast(index);
                            break;
                        }
                    }
                }
            }

            if (candidateIndex) |candidate| {
                self.sharedBuffers.link(candidate, bufPassId);
            } else {
                self.sharedBuffers.upsert(bufPassId, .{ .earliest = earliest, .latest = latest, .bufDesc = newDesc });
            }
        }

        // Texture Share
        for (lifetime.texLifetimes.constSlice()) |texLifetime| {
            var candidateIndex: ?u16 = null;
            var chosenDesc: TexDesc = undefined;

            const texPassId = texLifetime.texPassId;
            const newDesc = resource.transientTexDescs.getByKey(texPassId);

            const earliest = if (rc.FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES) optimizer.graphMemNodes.constSlice()[texLifetime.earliest].level else texLifetime.earliest;
            const latest = if (rc.FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES) optimizer.graphMemNodes.constSlice()[texLifetime.latest].level else texLifetime.latest;

            if (rc.FRAME_GRAPH_SKIP_SHARING == false) {
                for (self.sharedTextures.getItems(), 0..) |*physLifetime, index| {
                    const candidateDesc = physLifetime.texDesc;

                    // Try Exact Fit
                    if ((rc.FRAME_GRAPH_PREFER_EXACT_TEXTURE_SHARE == true or rc.FRAME_GRAPH_AGGRESSIVE_TEXTURE_SHARE == false) and physLifetime.latest < earliest) {
                        if (tryExactTexDesc(&newDesc, &candidateDesc)) |compatibleTexDesc| {
                            chosenDesc = compatibleTexDesc;
                            candidateIndex = @intCast(index);
                            break;
                        }
                    }

                    // Try Compatible Fit
                    if (candidateIndex == null and rc.FRAME_GRAPH_AGGRESSIVE_TEXTURE_SHARE == true) {
                        if (physLifetime.latest < earliest) {
                            if (tryCompatibleTexDesc(&newDesc, &candidateDesc)) |compatibleTexDesc| {
                                chosenDesc = compatibleTexDesc;
                                candidateIndex = @intCast(index);
                                if (rc.FRAME_GRAPH_PREFER_EXACT_TEXTURE_SHARE == false) break;
                            }
                        }
                    }
                }
            }

            if (candidateIndex) |candidate| {
                const slot = &self.sharedTextures.getItems()[candidate];
                slot.latest = latest;
                slot.texDesc = chosenDesc;
                self.sharedTextures.link(candidate, texPassId);
            } else {
                self.sharedTextures.upsert(texPassId, .{ .earliest = earliest, .latest = latest, .texDesc = newDesc });
            }
        }

        // Debug
        if (debug) {
            std.debug.print("8.Share: \n", .{});

            var totalMemEstimate: u64 = 0;

            for (self.sharedBuffers.getConstItems(), 0..) |sharedLifetime, i| {
                const memEstimate = sharedLifetime.bufDesc.guessMemoryCost();
                totalMemEstimate += memEstimate;
                std.debug.print("- {}. Shared Buf (Lifetime {} -> {}) (Memory: {} bytes)\n", .{ i, sharedLifetime.earliest, sharedLifetime.latest, memEstimate });
            }
            for (self.sharedTextures.getConstItems(), 0..) |sharedLifetime, i| {
                const memEstimate = sharedLifetime.texDesc.guessMemoryCost();
                totalMemEstimate += memEstimate;
                std.debug.print("- {}. Shared Tex (Lifetime {} -> {}) (Memory: {} bytes)\n", .{ i, sharedLifetime.earliest, sharedLifetime.latest, memEstimate });
            }
            std.debug.print("Total Memory Estimate: {} bytes\n\n", .{totalMemEstimate});

            for (resource.transientBufDescs.getConstItems(), 0..) |_, i| {
                const bufPassId = resource.transientBufDescs.getKeyByIndex(@intCast(i));
                const sharedIndex = self.sharedBuffers.getIndexByKey(bufPassId);
                const bufName = try registry.getBufferName(bufPassId);
                std.debug.print("- {}. Buf {s} -> Shared Index {}\n", .{ i, bufName, sharedIndex });
            }
            for (resource.transientTexDescs.getConstItems(), 0..) |_, i| {
                const texPassId = resource.transientTexDescs.getKeyByIndex(@intCast(i));
                const sharedIndex = self.sharedTextures.getIndexByKey(texPassId);
                const resName = try registry.getTextureName(texPassId);
                std.debug.print("- {}. Tex {s} -> Shared Index {}\n", .{ i, resName, sharedIndex });
            }
            std.debug.print("\n", .{});

            for (self.bufClearIndices.getConstItems()) |bufClearIndices| {
                for (self.bufClears.constSlice()[bufClearIndices.first..bufClearIndices.last]) |bufClear| {
                    const bufName = try registry.getBufferName(bufClear.bufPassId);
                    const graphNode = optimizer.graphMemNodes.constSlice()[bufClear.passPosition];

                    const name = switch (graphNode.element) {
                        .passId => |passId| try registry.getPassName(passId),
                        .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                    };
                    std.debug.print("- {s} {s} clears {s} (Buf)\n", .{ @tagName(graphNode.element), name, bufName });
                }
            }

            for (self.texClearIndices.getConstItems()) |texClearIndices| {
                for (self.texClears.constSlice()[texClearIndices.first..texClearIndices.last]) |texClear| {
                    const texName = try registry.getTextureName(texClear.texPassId);
                    const graphNode = optimizer.graphMemNodes.constSlice()[texClear.passPosition];

                    const name = switch (graphNode.element) {
                        .passId => |passId| try registry.getPassName(passId),
                        .compositeIndex => |compIndex| composite.composites.constSlice()[compIndex].name.get(),
                    };
                    std.debug.print("- {s} {s} clears {s} (Tex)\n", .{ @tagName(graphNode.element), name, texName });
                }
                std.debug.print("\n", .{});
            }

            for (self.texAttClears.getConstItems(), 0..) |texClearPass, i| {
                const texPassId = self.texAttClears.getKeyByIndex(@intCast(i));
                const texName = try registry.getTextureName(texPassId);
                const passName = try registry.getPassName(texClearPass);
                std.debug.print("- Pass {s} clears {s} (Tex) with LOAD_OP\n", .{ passName, texName });
            }
            std.debug.print("\n", .{});
        }
    }
};

fn bufDescEqual(bufDesc1: *const BufDesc, bufDesc2: *const BufDesc) bool {
    return std.meta.eql(bufDesc1.*, bufDesc2.*);
}

fn tryExactTexDesc(texDesc1: *const TexDesc, texDesc2: *const TexDesc) ?TexDesc {
    return if (std.meta.eql(texDesc1.*, texDesc2.*) == true) texDesc1.* else null;
}

fn greaterPosition(clear1: anytype, clear2: anytype) bool {
    return clear1.passPosition > clear2.passPosition;
}

fn tryCompatibleTexDesc(texDesc1: *const TexDesc, texDesc2: *const TexDesc) ?TexDesc {
    var mergedUse = texDesc1.texUse;
    mergedUse.merge(texDesc2.texUse);

    const compatible =
        if (texDesc1.share == texDesc2.share and
        texDesc1.mem == texDesc2.mem and
        texDesc1.typ == texDesc2.typ and
        texDesc1.width == texDesc2.width and
        texDesc1.height == texDesc2.height and
        texDesc1.depth == texDesc2.depth and
        texDesc1.update == texDesc2.update and
        // texDesc1.fitPass == texDesc2.fitPass
        texDesc1.resize == .Block and texDesc2.resize == .Block) true else false;

    if (compatible == true) {
        return TexDesc{
            .share = texDesc1.share, // Only used by graph
            .mem = texDesc1.mem,
            .typ = texDesc1.typ,
            .width = texDesc1.width,
            .height = texDesc1.height,
            .depth = texDesc1.depth,
            .update = texDesc1.update,
            .fitPass = texDesc1.fitPass, // Only used by graph
            .resize = .Block,
            .descriptors = mergedUse.getDescriptorUsage(),
            .texUse = mergedUse,
        };
    }

    if (texDesc1.descriptors == texDesc2.descriptors and std.meta.eql(texDesc1.texUse, texDesc2.texUse) and compatible) {
        return TexDesc{
            .share = texDesc1.share, // Only used by graph
            .mem = texDesc1.mem,
            .typ = texDesc1.typ,
            .width = texDesc1.width,
            .height = texDesc1.height,
            .depth = texDesc1.depth,
            .update = texDesc1.update,
            .fitPass = texDesc1.fitPass, // Only used by graph
            .descriptors = texDesc1.descriptors,
            .resize = .Block,
            .texUse = texDesc1.texUse,
        };
    }

    return null;
}
