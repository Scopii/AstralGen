const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const TexReference = @import("../renderGraph/components.zig").TexReference;
const BufReference = @import("../renderGraph/components.zig").BufReference;
const SimpleIdMap = @import("../.structures/SimpleIdMap.zig").SimpleIdMap;
const LinkedIdMap = @import("../.structures/LinkedIdMap.zig").LinkedIdMap;
const Dependancy = @import("../renderGraph/components.zig").Dependency;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const OutputLoadData = @import("2_OutputLoad.zig").OutputLoadData;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const CompositeData = @import("5.2_Composite.zig").CompositeData;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const PassLoadData = @import("1_PassLoad.zig").PassLoadData;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const ResourceData = struct {
    transientBufDescs: LinkedIdMap(BufDesc, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},
    bufDedupMap: SimpleIdMap(void, rc.BUF_MAX, BufPassId, rc.BUF_MAX, 0) = .{},

    transientTexDescs: LinkedIdMap(TexDesc, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},
    texDedupMap: SimpleIdMap(void, rc.TEX_MAX, TexPassId, rc.TEX_MAX, 0) = .{},
};

pub const ResourceSys = struct {
    pub fn build(self: *ResourceData, passLoad: *const PassLoadData, composite: *const CompositeData, outputLoad: *const OutputLoadData, registry: *const RenderRegistryData, debug: bool) !void {
        self.bufDedupMap.clear();
        self.texDedupMap.clear();

        self.transientBufDescs.clear();
        self.transientTexDescs.clear();

        for (outputLoad.activePasses.getConstItems()) |activePass| {
            // Buffers
            const bufRange = passLoad.bufRanges.getByKey(activePass);
            const bufRefs = passLoad.bufRefs.constSlice()[bufRange.first..bufRange.last];

            for (bufRefs) |bufRef| {
                if (self.bufDedupMap.isKeyUsed(bufRef.bufPassId) == false) {
                    const bufDesc = try registry.getBufferDefinition(bufRef.bufPassId);

                    switch (bufDesc.share) {
                        .transient => self.transientBufDescs.insert(bufRef.bufPassId, bufDesc),
                        .persistent => {},
                    }

                    self.bufDedupMap.insert(bufRef.bufPassId, {});
                }
            }

            // Textures including resize
            const texRange = passLoad.texRanges.getByKey(activePass);
            const texRefs = passLoad.texRefs.constSlice()[texRange.first..texRange.last];

            for (texRefs) |texRef| {
                if (self.texDedupMap.isKeyUsed(texRef.texPassId) == false) {
                    self.texDedupMap.insert(texRef.texPassId, {});

                    var texDef = try registry.getTextureDefinition(texRef.texPassId);
                    const neededUsage = texRef.usage;
                    texDef.texUse = neededUsage;

                    switch (texDef.share) {
                        .transient => {
                            self.transientTexDescs.insert(texRef.texPassId, texDef);
                        },
                        .persistent => continue,
                    }
                } else {
                    if (self.transientTexDescs.isKeyUsed(texRef.texPassId) == false) continue;
                    self.transientTexDescs.getPtrByKey(texRef.texPassId).texUse.merge(texRef.usage);
                }

                if (texRef.isWrite == false) continue;
                if (composite.passExtents.isKeyUsed(texRef.passId) == false) continue;

                const texDesc = self.transientTexDescs.getPtrByKey(texRef.texPassId);
                if (texDesc.fitPass == false) continue;

                const passExtent = composite.passExtents.getByKey(texRef.passId);
                texDesc.width = @max(texDesc.width, passExtent.width);
                texDesc.height = @max(texDesc.height, passExtent.height);
            }
        }

        // Mark composited transient textures as sampled
        for (composite.composites.constSlice()) |comp| {
            if (self.transientTexDescs.isKeyUsed(comp.srcTexPassId)) {
                self.transientTexDescs.getPtrByKey(comp.srcTexPassId).texUse.sampled = true;
            }
        }

        // Define Needed Descriptors
        for (self.transientTexDescs.getItems()) |*texDef| {
            texDef.descriptors = texDef.texUse.getDescriptorUsage();
        }

        // Debug Output
        if (debug) {
            std.debug.print("5.5.Resource: \n", .{});
            for (self.transientBufDescs.getConstItems(), 0..) |_, index| {
                const bufPassId = self.transientBufDescs.getKeyByIndex(@intCast(index));
                const bufName = try registry.getBufferName(bufPassId);
                std.debug.print("    -> Buffer {}: {s}\n", .{ index, bufName });
            }

            for (self.transientTexDescs.getConstItems(), 0..) |_, index| {
                const texPassId = self.transientTexDescs.getKeyByIndex(@intCast(index));
                const texName = try registry.getTextureName(texPassId);
                std.debug.print("    -> Texture {}: {s}\n", .{ index, texName });
            }
            std.debug.print("\n", .{});
        }
    }
};
