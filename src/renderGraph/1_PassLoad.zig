const RenderRegistryData = @import("../renderRegistry/RenderRegistryData.zig").RenderRegistryData;
const PassRefRange = @import("../renderGraph/components.zig").PassRefRange;
const TexReference = @import("../renderGraph/components.zig").TexReference;
const BufReference = @import("../renderGraph/components.zig").BufReference;
const Dependency = @import("../renderGraph/components.zig").Dependency;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const SimpleMap = @import("../.structures/SimpleMap.zig").SimpleMap;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const TexUsage = @import("../render/help/Enums.zig").TexUsage;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");
const std = @import("std");

pub const PassLoadData = struct {
    shaderRanges: LinkedMap(PassRefRange, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    shaderIds: FixedList(ShaderId, sc.SHADER_MAX * rc.PASS_MAX) = .{},

    bufRanges: LinkedMap(PassRefRange, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    bufRefs: FixedList(BufReference, rc.PASS_MAX * rc.BUF_MAX) = .{},
    bufDedupMap: SimpleMap(BufReference, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},

    texRanges: LinkedMap(PassRefRange, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    texRefs: FixedList(TexReference, rc.PASS_MAX * rc.TEX_MAX) = .{},
    texDedupMap: SimpleMap(TexReference, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    dependencyRanges: LinkedMap(PassRefRange, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    dependencies: FixedList(Dependency, rc.PASS_MAX * rc.FRAME_GRAPH_PASS_DEPENDENCY_MAX) = .{},
};

pub const PassLoadSys = struct {
    pub fn build(self: *PassLoadData, registry: *const RenderRegistryData, debug: bool) !void {
        self.shaderRanges.clear();
        self.shaderIds.clear();

        self.bufRanges.clear();
        self.bufRefs.clear();

        self.texRanges.clear();
        self.texRefs.clear();

        self.dependencyRanges.clear();
        self.dependencies.clear();

        for (registry.passes.getConstItems(), 0..) |passDef, i| {
            const passId = registry.passes.getKeyByIndex(@intCast(i));
            const shaderStart = self.shaderIds.len;
            const texStart = self.texRefs.len;
            const bufStart = self.bufRefs.len;
            const depStart = self.dependencies.len;

            self.bufDedupMap.clear();
            self.texDedupMap.clear();

            for (passDef.passProperties.constSlice()) |attribute| {
                switch (attribute) {
                    .vertexAttribute, .renderState => {},

                    .shaderInf => |shaderInf| {
                        const shaderId = try registry.getShaderId(shaderInf.spvFile);
                        try self.shaderIds.append(shaderId);
                    },

                    .passLink => |passDep| {
                        try self.dependencies.append(Dependency{ .predecessor = passDep, .successor = passId });
                    },

                    inline .texLink, .bufLink => |texLink| {
                        if (texLink.from) |rootPass| try self.dependencies.append(Dependency{ .predecessor = rootPass, .successor = passId });
                    },

                    inline .vertexBuffer, .indexBuffer, .bufSlot => |bufSlot| {
                        if (self.bufDedupMap.isKeyUsed(bufSlot.buf.in) == true) {
                            const existingRef = self.bufDedupMap.getPtrByKey(bufSlot.buf.in);

                            existingRef.isWrite |= bufSlot.access.isWrite();

                            if (bufSlot.buf.from) |from| {
                                if (existingRef.rootPassId) |rootPassId| {
                                    if (rootPassId != from) return error.ConflictingResourceFrom;
                                } else existingRef.rootPassId = from;
                            }
                        } else {
                            const bufRef = BufReference{
                                .bufPassId = bufSlot.buf.in,
                                .passId = passId,
                                .rootPassId = bufSlot.buf.from,
                                .isWrite = bufSlot.access.isWrite(),
                            };
                            self.bufDedupMap.insert(bufSlot.buf.in, bufRef);
                        }
                    },

                    inline .depthStencilAtt, .texSlot, .colorAtt => |texSlot, tag| {
                        const texPassId = texSlot.tex.in;
                        const slotUsage = switch (tag) {
                            .texSlot => switch (texSlot.descUse) {
                                .Storage => TexUsage{ .storage = true },
                                .Sampled => TexUsage{ .sampled = true },
                            },
                            .colorAtt => TexUsage{ .colorAtt = true },
                            .depthStencilAtt => TexUsage{ .depthAtt = true },
                            else => unreachable,
                        };

                        if (self.texDedupMap.isKeyUsed(texPassId) == true) {
                            const existingRef = self.texDedupMap.getPtrByKey(texPassId);

                            existingRef.isWrite = existingRef.isWrite or texSlot.access.isWrite();
                            existingRef.usage.merge(slotUsage);

                            if (texSlot.tex.from) |from| {
                                if (existingRef.rootPassId) |rootPassId| {
                                    if (rootPassId != from) return error.ConflictingResourceFrom;
                                } else existingRef.rootPassId = from;
                            }
                        } else {
                            const texRef = TexReference{
                                .texPassId = texSlot.tex.in,
                                .passId = passId,
                                .rootPassId = texSlot.tex.from,
                                .isWrite = texSlot.access.isWrite(),
                                .usage = slotUsage,
                            };
                            self.texDedupMap.insert(texPassId, texRef);
                        }
                    },
                }
            }

            try self.texRefs.appendSlice(self.texDedupMap.getConstItems());
            try self.bufRefs.appendSlice(self.bufDedupMap.getConstItems());

            self.shaderRanges.upsert(passId, .{ .first = @intCast(shaderStart), .last = @intCast(self.shaderIds.len) });

            self.texRanges.upsert(passId, .{ .first = @intCast(texStart), .last = @intCast(self.texRefs.len) });
            self.bufRanges.upsert(passId, .{ .first = @intCast(bufStart), .last = @intCast(self.bufRefs.len) });

            self.dependencyRanges.upsert(passId, .{ .first = @intCast(depStart), .last = @intCast(self.dependencies.len) });
        }

        // Debug Output
        if (debug) {
            std.debug.print("1.PassLoad: \n", .{});
            for (self.bufRanges.getConstItems(), 0..) |bufRange, index| {
                const passId = self.bufRanges.getKeyByIndex(@intCast(index));
                const passName = try registry.getPassName(passId);
                std.debug.print(" - Pass {s}\n", .{passName});

                const texRange = self.texRanges.getByIndex(@intCast(index));
                const depRange = self.dependencyRanges.getByIndex(@intCast(index));

                for (self.bufRefs.constSlice()[bufRange.first..bufRange.last]) |bufRef| {
                    const bufName = try registry.getBufferName(bufRef.bufPassId);
                    const rootPassName = if (bufRef.rootPassId) |rootPassId| try registry.getPassName(rootPassId) else "NULL";
                    std.debug.print("    -> Buf ( .name = {s}, .from = {s} )\n", .{ bufName, rootPassName });
                }

                for (self.texRefs.constSlice()[texRange.first..texRange.last]) |texRef| {
                    const texName = try registry.getTextureName(texRef.texPassId);
                    const rootPassName = if (texRef.rootPassId) |rootPassId| try registry.getPassName(rootPassId) else "NULL";
                    std.debug.print("    -> Tex ( .name = {s}, .from = {s} )\n", .{ texName, rootPassName });
                }

                for (self.dependencies.constSlice()[depRange.first..depRange.last]) |dep| {
                    const predName = try registry.getPassName(dep.predecessor);
                    const succName = try registry.getPassName(dep.successor);
                    std.debug.print("    -> ORDER ONLY ( .predecessor = {s}, .successor = {s} )\n", .{ predName, succName });
                }
            }
            std.debug.print("\n", .{});
        }
    }
};
