const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const RenderNodeIR = @import("../render/types/pass/RenderNode.zig").RenderNodeIR;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const OptimizerData = @import("6_Optimizer.zig").OptimizerData;
const ShareData = @import("8_Share.zig").ShareData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

const MAX_GRAPH_NODES = rc.PASS_MAX + (rc.MAX_WINDOWS * 4);
const MAX_IR_NODES = (MAX_GRAPH_NODES * 2) + (rc.MAX_WINDOWS * 4) + (rc.RESOURCE_MAX * 2) + 8;

pub const SorterData = struct {
    sortedRenderIR: FixedList(RenderNodeIR, MAX_IR_NODES) = .{},
};

pub const SorterSys = struct {
    pub fn build(self: *SorterData, compositeData: *const CompositeData, optimizer: *const OptimizerData, share: *const ShareData, registry: *const RenderRegistryData, debug: bool) !void {
        self.sortedRenderIR.clear();

        try self.sortedRenderIR.append(.updateResourceStates);

        try self.sortedRenderIR.append(.syncPoint);

        try self.sortedRenderIR.append(.recordTransfers);

        const graphNodes = optimizer.graphMemNodes.constSlice();

        var batchStart: u16 = 0;

        for (graphNodes, 0..) |graphNode, index| {
            const batchEnding = if (rc.FRAME_GRAPH_USE_GRAPH_LEVEL_LIFETIMES == false or index == graphNodes.len - 1 or graphNode.level != graphNodes[index + 1].level) true else false;

            if (batchEnding) {
                const batchFirst = batchStart;
                const batch = graphNodes[batchFirst .. index + 1];
                batchStart = @intCast(index + 1);

                try self.sortedRenderIR.append(.syncPoint);

                var hasClears = false;

                for (batchFirst..index + 1) |nodePos| {
                    if (share.bufClearIndices.isKeyUsed(@intCast(nodePos)) == true) {
                        const bufClearRange = share.bufClearIndices.getByKey(@intCast(nodePos));

                        for (share.bufClears.constSlice()[bufClearRange.first..bufClearRange.last]) |bufClear| {
                            try self.sortedRenderIR.append(.{ .clearBufIR = bufClear.bufPassId });
                            hasClears = true;
                        }
                    }

                    if (share.texClearIndices.isKeyUsed(@intCast(nodePos)) == true) {
                        const texClearRange = share.texClearIndices.getByKey(@intCast(nodePos));

                        for (share.texClears.constSlice()[texClearRange.first..texClearRange.last]) |texClear| {
                            try self.sortedRenderIR.append(.{ .clearTexIR = texClear.texPassId });
                            hasClears = true;
                        }
                    }
                }

                if (hasClears) try self.sortedRenderIR.append(.syncPoint);

                // Graph Nodes
                for (batch) |batchNode| {
                    switch (batchNode.element) {
                        .passId => |passId| {
                            try self.sortedRenderIR.append(.{ .passIR = passId });
                        },
                        .compositeIndex => |compIndex| {
                            const composite = compositeData.composites.constSlice()[compIndex];
                            try self.sortedRenderIR.append(.syncPoint);
                            try self.sortedRenderIR.append(.{ .compositeIR = composite });
                        },
                    }
                }
            }
        }

        try self.sortedRenderIR.append(.syncPoint);

        try self.sortedRenderIR.append(.buildUi);

        try self.sortedRenderIR.append(.syncPoint);

        try self.sortedRenderIR.append(.present);

        try self.sortedRenderIR.append(.syncPoint);

        // Debug Prints
        if (debug or rc.FRAME_GRAPH_SORT_DEBUG) {
            std.debug.print("9.PassSorter:\n", .{});
            for (self.sortedRenderIR.constSlice(), 0..) |renderNode, index| {
                switch (renderNode) {
                    .syncPoint => std.debug.print("- {}. Sync Point\n", .{index}),
                    .passIR => |passId| std.debug.print("- {}. Pass: {s}\n", .{ index, try registry.getPassName(passId) }),
                    .clearBufIR => |bufPassId| std.debug.print("- {}. Pass Clears: {s}\n", .{ index, try registry.getBufferName(bufPassId) }),
                    .clearTexIR => |texPassId| std.debug.print("- {}. Pass Clears: {s}\n", .{ index, try registry.getTextureName(texPassId) }),
                    .compositeIR => |composite| std.debug.print("- {}. Composite: {s} (Pass {s})\n", .{ index, composite.name.get(), try registry.getPassName(composite.passId) }),
                    .present => std.debug.print("- {}. Present\n", .{index}),
                    .buildUi => std.debug.print("- {}. UiBuild\n", .{index}),
                    .updateResourceStates => std.debug.print("- {}. updateResourceStates\n", .{index}),
                    .recordTransfers => std.debug.print("- {}. recordTransfers\n", .{index}),
                }
            }
            std.debug.print("\n", .{});
        }
    }
};
