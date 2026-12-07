const PassDefinition = @import("../render/types/pass/PassDefinition.zig").PassDefinition;
const Pass = @import("../render/types/pass/PassDefinition.zig").Pass;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const PassId = @import("../.configs/idConfig.zig").PassId;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const std = @import("std");
const TexPassId = ic.TexPassId;
const BufPassId = ic.BufPassId;
const ShaderId = ic.ShaderId;

pub const RenderRegistryData = struct {
    updateCounter: u64 = 0,
    lastPassUpdate: u64 = 0,

    shaderPool: KeyPool(u8, sc.SHADER_MAX) = .{},
    shaderIdMap: std.StringHashMapUnmanaged(ShaderId) = .empty,
    shaderNames: [sc.SHADER_MAX]String(30, "SHADER_NAME_EMPTY") = @splat(.{}),
    shaderDefs: LinkedMap(ShaderDef, sc.SHADER_MAX, ShaderId, sc.SHADER_MAX) = .{},

    bufPool: KeyPool(u16, rc.BUF_MAX) = .{},
    bufPassIdMap: std.StringHashMapUnmanaged(BufPassId) = .empty,
    bufNames: [rc.BUF_MAX]String(30, "BUFFER_NAME_EMPTY") = @splat(.{}),
    bufDefs: LinkedMap(BufDesc, rc.BUF_MAX, BufPassId, rc.BUF_MAX) = .{},

    texPool: KeyPool(u16, rc.TEX_MAX) = .{},
    texPassIdMap: std.StringHashMapUnmanaged(TexPassId) = .empty,
    texNames: [rc.TEX_MAX]String(30, "TEXTURE_NAME_EMPTY") = @splat(.{}),
    texDefs: LinkedMap(TexDesc, rc.TEX_MAX, TexPassId, rc.TEX_MAX) = .{},

    passPool: KeyPool(u16, rc.PASS_MAX) = .{},
    passIdMap: std.StringHashMapUnmanaged(PassId) = .empty,
    passNames: [rc.PASS_MAX]String(30, "PASS_NAME_EMPTY") = @splat(.{}),
    passes: LinkedMap(Pass, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},
    passDefs: LinkedMap(PassDefinition, rc.PASS_MAX, PassId, rc.PASS_MAX) = .{},

    pub fn getShaderName(self: *const RenderRegistryData, shaderId: ShaderId) ![]const u8 {
        if (self.shaderDefs.isKeyUsed(shaderId) == false) return error.ShaderIdIsEmpty;
        return self.shaderNames[shaderId.val()].get();
    }

    pub fn getShaderId(self: *const RenderRegistryData, shaderName: []const u8) !ShaderId {
        return self.shaderIdMap.get(shaderName) orelse {
            std.debug.print("ERROR in RenderRegistry: {s} has no ShaderId\n", .{shaderName});
            return error.PassStringHasNoShaderId;
        };
    }

    pub fn getShaderDefinition(self: *const RenderRegistryData, shaderId: ShaderId) !ShaderDef {
        return if (self.shaderDefs.isKeyUsed(shaderId) == true) self.shaderDefs.getByKey(shaderId) else error.ShaderIdHasNoDefinition;
    }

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

    pub fn getPass(self: *const RenderRegistryData, passName: []const u8) !?*const Pass {
        const passId = self.passIdMap.get(passName) orelse return error.PassStringHasNoPassId;
        if (self.passes.isKeyUsed(passId) == true) return self.passes.getConstPtrByKey(passId) else return null;
    }

    pub fn getPassById(self: *const RenderRegistryData, passId: PassId) ?*const Pass {
        if (self.passes.isKeyUsed(passId) == true) return self.passes.getConstPtrByKey(passId) else return null;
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
        if (self.bufDefs.isKeyUsed(bufPassId) == false) return error.BufPassIdIsEmpty;
        return self.bufNames[bufPassId.val()].get();
    }

    pub fn getTextureName(self: *const RenderRegistryData, texPassId: TexPassId) ![]const u8 {
        if (self.texDefs.isKeyUsed(texPassId) == false) return error.TexPassIdIsEmpty;
        return self.texNames[texPassId.val()].get();
    }

    pub fn getBufferDefinition(self: *const RenderRegistryData, bufPassId: BufPassId) !BufDesc {
        return if (self.bufDefs.isKeyUsed(bufPassId) == true) self.bufDefs.getByKey(bufPassId) else error.BufPassIdHasNoDefinition;
    }

    pub fn getTextureDefinition(self: *const RenderRegistryData, texPassId: TexPassId) !TexDesc {
        return if (self.texDefs.isKeyUsed(texPassId) == true) self.texDefs.getByKey(texPassId) else error.TexPassIdHasNoDefinition;
    }
};
