const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const ViewportData = @import("../viewport/ViewportData.zig").ViewportData;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const OutputLoadData = struct {
    activePasses: SimpleMap(PassId, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
};

pub const OutputLoadSys = struct {
    pub fn build(self: *OutputLoadData, passLoad: *const PassLoadData, registry: *const RenderRegistryData, viewportData: *const ViewportData, manuelPasses: []const PassId, debug: bool) !void {
        self.activePasses.clear();

        // Load Producing Passes of Each Viewports Output
        for (viewportData.activeViewportIds.getConstItems()) |viewportId| {
            const viewport = viewportData.viewports.getConstPtrByKey(viewportId);

            for (viewport.outputTuples.constSlice()) |outputTuple| {
                const passId = try registry.getPassId(outputTuple.passName.get());
                const texPassId = try registry.getTexturePassId(outputTuple.texName.get());

                // Check if Range Exists
                if (passLoad.texRanges.isKeyUsed(passId) == false) {
                    std.debug.print("ERROR in OutputLoadSys: Viewport Output PassId has no Range!\n", .{});
                    return error.OutputTupleNoRange;
                }

                // Check if Pass Range Contains Texture
                const texRange = passLoad.texRanges.getByKey(passId);
                const refRange = passLoad.texRefs.constSlice()[texRange.first..texRange.last];

                var foundTex = false;
                for (refRange) |texRef| {
                    if (texPassId == texRef.texPassId) {
                        self.activePasses.upsert(passId, passId);
                        foundTex = true;
                        break;
                    }
                }

                if (foundTex == false) {
                    std.debug.print("ERROR in OutputLoadSys: Viewport Output TexPassId not found in Pass!\n", .{});
                    return error.OutputTupleNotFound;
                }
            }
        }

        // Manual Passes (before traversal if their dependencies should also be pulled in)
        if (rc.FRAME_GRAPH_INSERT_MANUAL_DEPENDENCY_PASSES) {
            for (manuelPasses) |manuelPass| {
                if (self.activePasses.isKeyUsed(manuelPass) == false) self.activePasses.insert(manuelPass, manuelPass);
            }
        }

        // Backwards Traversal to activate all required Passes (activePasses is the BFS queue)
        var readIndex: u32 = 0;
        while (readIndex < self.activePasses.getLen()) {
            const passId = self.activePasses.getByIndex(readIndex);
            readIndex += 1;

            // Traverse Textures
            const texRange = passLoad.texRanges.getByKey(passId);
            for (passLoad.texRefs.constSlice()[texRange.first..texRange.last]) |texRef| {
                if (texRef.rootPassId) |rootPassId| {
                    if (self.activePasses.isKeyUsed(rootPassId) == false) self.activePasses.insert(rootPassId, rootPassId);
                }
            }

            // Traverse Buffers
            const bufRange = passLoad.bufRanges.getByKey(passId);
            for (passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last]) |bufRef| {
                if (bufRef.rootPassId) |rootPassId| {
                    if (self.activePasses.isKeyUsed(rootPassId) == false) self.activePasses.insert(rootPassId, rootPassId);
                }
            }
        }

        // Manual Passes (after traversal so they activate without pulling in dependencies)
        if (rc.FRAME_GRAPH_INSERT_MANUAL_DEPENDENCY_PASSES == false) {
            for (manuelPasses) |manuelPass| {
                if (self.activePasses.isKeyUsed(manuelPass) == false) self.activePasses.insert(manuelPass, manuelPass);
            }
        }

        // Debug Output
        if (debug) {
            std.debug.print("2.Output Load: \n", .{});
            for (self.activePasses.getConstItems()) |passId| {
                const passName = try registry.getPassName(passId);
                std.debug.print(" - Pass: {s}\n", .{passName});
            }
            std.debug.print("\n", .{});
        }
    }
};
