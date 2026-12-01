const Pass = @import("../render/types/pass/PassDefinition.zig").Pass;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const PassId = @import("../.configs/idConfig.zig").PassId;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const pe = @import("../.configs/idConfig.zig");
const std = @import("std");
const TexPassId = pe.TexPassId;
const BufPassId = pe.BufPassId;

pub const RenderRegistryData = struct {
    updateCounter: u64 = 0,

    bufPool: KeyPool(u16, rc.BUF_MAX) = .{},
    texPool: KeyPool(u16, rc.TEX_MAX) = .{},
    passPool: KeyPool(u16, rc.PASS_MAX) = .{},

    bufPassIdMap: std.StringHashMap(BufPassId) = undefined,
    texPassIdMap: std.StringHashMap(TexPassId) = undefined,

    bufNames: [rc.BUF_MAX]String(30, "BUFFER_NAME_EMPTY") = @splat(.{}),
    texNames: [rc.TEX_MAX]String(30, "TEXTURE_NAME_EMPTY") = @splat(.{}),

    bufDefinitions: LinkedMap(BufDesc, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},
    texDefinitions: LinkedMap(TexDesc, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    passIdMap: std.StringHashMap(PassId) = undefined, // How should do it correctly ??
    passes: LinkedMap(Pass, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    passNames: [rc.PASS_MAX]String(30, "PASS_NAME_EMPTY") = @splat(.{}),

    pub fn getPassName(self: *const RenderRegistryData, passId: PassId) ![]const u8 {
        if (self.passes.isKeyUsed(passId) == false) return error.PassIdIsEmpty;
        return self.passNames[passId.val()].get();
    }

    pub fn getPassId(self: *const RenderRegistryData, passName: []const u8) !PassId {
        return self.passIdMap.get(passName) orelse {
            std.debug.print("ERROR in RenderRegistry: {s} has no PassId\n", .{passName});
            return error.PassStringHasNoPassId;
        };
    }

    pub fn getPass(self: *const RenderRegistryData, passName: []const u8) !*const Pass {
        const passId = self.passIdMap.get(passName) orelse return error.PassStringHasNoPassId;
        return self.passes.getConstPtrByKey(passId);
    }

    pub fn getPassById(self: *const RenderRegistryData, passId: PassId) !*const Pass {
        if (self.passes.isKeyUsed(passId) == true) return self.passes.getConstPtrByKey(passId) else return error.PassIdHasNoDefinition;
    }

    pub fn getBufferPassId(self: *const RenderRegistryData, name: []const u8) !BufPassId {
        return self.bufPassIdMap.get(name) orelse {
            std.debug.print("ERROR in RenderRegistry: {s} has no BufPassId\n", .{name});
            return error.BufStringHasNoBufPassId;
        };
    }

    pub fn getTexturePassId(self: *const RenderRegistryData, name: []const u8) !TexPassId {
        return self.texPassIdMap.get(name) orelse {
            std.debug.print("ERROR in RenderRegistry: {s} has no TexPassId\n", .{name});
            return error.TexStringHasNoTexPassId;
        };
    }

    pub fn getBufferName(self: *const RenderRegistryData, bufPassId: BufPassId) ![]const u8 {
        if (self.bufDefinitions.isKeyUsed(bufPassId) == false) return error.BufPassIdIsEmpty;
        return self.bufNames[bufPassId.val()].get();
    }

    pub fn getTextureName(self: *const RenderRegistryData, texPassId: TexPassId) ![]const u8 {
        if (self.texDefinitions.isKeyUsed(texPassId) == false) return error.TexPassIdIsEmpty;
        return self.texNames[texPassId.val()].get();
    }

    pub fn getBufferDefinition(self: *const RenderRegistryData, bufPassId: BufPassId) !BufDesc {
        if (self.bufDefinitions.isKeyUsed(bufPassId) == true) return self.bufDefinitions.getByKey(bufPassId) else return error.BufPassIdHasNoDefinition;
    }

    pub fn getTextureDefinition(self: *const RenderRegistryData, texPassId: TexPassId) !TexDesc {
        if (self.texDefinitions.isKeyUsed(texPassId) == true) return self.texDefinitions.getByKey(texPassId) else return error.TexPassIdHasNoDefinition;
    }
};
