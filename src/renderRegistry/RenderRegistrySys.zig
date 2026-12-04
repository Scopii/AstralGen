const PassExecutionFill = @import("../render/types/pass/PassDefinition.zig").PassExecutionFill;
const PassDefinition = @import("../render/types/pass/PassDefinition.zig").PassDefinition;
const PassProperty = @import("../render/types/pass/PassDefinition.zig").PassProperty;
const RenderRegistryData = @import("RenderRegistryData.zig").RenderRegistryData;
const TextureLink = @import("../renderGraph/components.zig").TextureLink;
const BufferLink = @import("../renderGraph/components.zig").BufferLink;
const Pass = @import("../render/types/pass/PassDefinition.zig").Pass;
const TexDesc = @import("../render/types/res/Texture.zig").TexDesc;
const BufDesc = @import("../render/types/res/Buffer.zig").BufDesc;
const BufPassId = @import("../.configs/idConfig.zig").BufPassId;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;
const ShaderId = @import("../.configs/idConfig.zig").ShaderId;
const PassId = @import("../.configs/idConfig.zig").PassId;
const rc = @import("../.configs/renderConfig.zig");
const sc = @import("../.configs/shaderConfig.zig");
const std = @import("std");

const depthViewPass = @import("../.assets/passes/depthView/DepthView.zig").depthViewPass;
const compRayMarchPass = @import("../.assets/passes/compTest/CompRayMarch.zig").compRayMarchPass;
const editorGridGridDebugPass = @import("../.assets/passes/editorGrid/EditorGrid.zig").editorGridGridDebugPass;
const editorGridPlaneDebugPass = @import("../.assets/passes/editorGrid/EditorGrid.zig").editorGridPlaneDebugPass;
const frustumViewPass = @import("../.assets/passes/quant/FrustumView.zig").frustumViewPass;
const quantGridPass = @import("../.assets/passes/quant/Quant.zig").quantGridPass;
const quantGridDebugPass = @import("../.assets/passes/quant/Quant.zig").quantGridDebugPass;
const quantPlanePass = @import("../.assets/passes/quant/Quant.zig").quantPlanePass;
const quantPlaneDebugPass = @import("../.assets/passes/quant/Quant.zig").quantPlaneDebugPass;
const quantCompPass = @import("../.assets/passes/quant/QuantComp.zig").quantCompPass;

pub const RenderRegistrySys = struct {
    pub fn init(self: *RenderRegistryData, alloc: std.mem.Allocator) !void {
        self.passIdMap = std.StringHashMap(PassId).init(alloc);
        try self.passIdMap.ensureTotalCapacity(rc.PASS_MAX);

        self.shaderIdMap = std.StringHashMap(ShaderId).init(alloc);
        try self.shaderIdMap.ensureTotalCapacity(sc.SHADER_MAX);

        self.bufPassIdMap = std.StringHashMap(BufPassId).init(alloc);
        try self.bufPassIdMap.ensureTotalCapacity(rc.BUF_MAX);

        self.texPassIdMap = std.StringHashMap(TexPassId).init(alloc);
        try self.texPassIdMap.ensureTotalCapacity(rc.TEX_MAX);
    }

    pub fn deinit(self: *RenderRegistryData) void {
        self.passIdMap.deinit();
        self.shaderIdMap.deinit();
        self.bufPassIdMap.deinit();
        self.texPassIdMap.deinit();
    }

    pub fn addShaderDefinition(self: *RenderRegistryData, shaderName: []const u8, shaderDef: ShaderDef) !void {
        if (self.shaderIdMap.contains(shaderName) == true) {
            std.debug.print("ERROR: Shader Definition ({s}) already Exists\n", .{shaderName});
            return error.ShaderNameAlreadyExists;
        }
        const shaderId: ShaderId = .id(self.shaderPool.tryReserveKey() orelse return error.noFreeShaderId);

        self.shaderDefs.upsert(shaderId, shaderDef);

        const persistentNameSlot = &self.shaderNames[shaderId.val()];
        persistentNameSlot.* = try .string(shaderName);

        self.shaderIdMap.putAssumeCapacity(persistentNameSlot.get(), shaderId);

        self.updateCounter += 1;
    }

    pub fn changeShaderDefinition(self: *RenderRegistryData, shaderName: []const u8, shaderDef: ShaderDef) !void {
        if (self.shaderIdMap.get(shaderName)) |shaderId| {
            self.shaderDefs.update(shaderId, shaderDef);
            self.updateCounter += 1;
        } else return error.ShaderDefinitionDoesNotExist;
    }

    pub fn removeShaderDefinition(self: *RenderRegistryData, shaderName: []const u8) void {
        if (self.shaderIdMap.get(shaderName)) |shaderId| {
            self.shaderIdMap.remove(shaderName);
            self.shaderDefs.remove(shaderId);
            self.shaderPool.freeKey(shaderId.val());

            self.updateCounter += 1;
        }
    }

    pub fn addPassDefinition(self: *RenderRegistryData, passDef: PassDefinition) !void {
        try passDef.validate();
        const passName = passDef.name.get();

        if (self.passIdMap.contains(passName) == true) {
            std.debug.print("ERROR: Pass Definition ({s}) already Exists\n", .{passName});
            return error.PassNameAlreadyExists;
        }
        const passId: PassId = .id(self.passPool.tryReserveKey() orelse return error.noFreePassId);

        const pass = try resolvePassDefinition(self, passDef);

        self.passes.upsert(passId, pass);
        const persistentNameSlot = &self.passNames[passId.val()];
        persistentNameSlot.* = try .string(passName);

        self.passIdMap.putAssumeCapacity(persistentNameSlot.get(), passId);

        self.updateCounter += 1;
    }

    fn resolvePassDefinition(self: *RenderRegistryData, passDef: PassDefinition) !Pass {
        var pass: Pass = .{
            .name = passDef.name,
            .renderScaling = passDef.renderScaling,
            .outputTex = if (passDef.outputTex) |outputTex| try self.getTexturePassId(outputTex) else null,
            .execution = switch (passDef.execution) {
                .compute => |comp| PassExecutionFill{ .compute = comp },
                .computeIndirect => |compIndirect| PassExecutionFill{
                    .computeIndirect = .{ .indirectBuf = try self.getBufferPassId(compIndirect.indirectBuf), .indirectBufOffset = compIndirect.indirectBufOffset },
                },
                .taskOrMesh => |taskOrMesh| PassExecutionFill{ .taskOrMesh = taskOrMesh },
                .taskOrMeshIndirect => |taskOrMeshExec| PassExecutionFill{
                    .taskOrMeshIndirect = .{ .indirectBufId = try self.getBufferPassId(taskOrMeshExec.indirectBuf), .bufOffset = taskOrMeshExec.bufOffset },
                },
                .vertex => |vertex| PassExecutionFill{ .vertex = vertex },
                .vertexIndexed => |vertexIndexed| PassExecutionFill{ .vertexIndexed = vertexIndexed },
            },
        };

        for (passDef.passAttributes.constSlice()) |passAttrib| {
            const newProperty: PassProperty = switch (passAttrib) {
                .shaderSlot => |shaderSlot| .{ .shaderFill = try self.getShaderId(shaderSlot) },

                .vertexAttribute => |vertexAttribute| .{ .vertexAttribute = vertexAttribute },

                .renderState => |renderState| .{ .renderState = renderState },

                .passLink => |passLink| .{ .passLink = try self.getPassId(passLink.predecessor) },

                .bufLink => |bufLink| .{ .bufLink = .{ .in = try self.getBufferPassId(bufLink.in), .from = if (bufLink.from) |from| try self.getPassId(from) else null } },

                .texLink => |texLink| .{ .texLink = .{ .in = try self.getTexturePassId(texLink.in), .from = if (texLink.from) |from| try self.getPassId(from) else null } },

                .indexBuffer => |indexBuf| .{
                    .indexBuffer = indexBuf.swapBuf(BufferLink{ .in = try self.getBufferPassId(indexBuf.buf.in), .from = if (indexBuf.buf.from) |from| try self.getPassId(from) else null }),
                },

                .vertexBuffer => |vertBuf| .{
                    .vertexBuffer = vertBuf.swapBuf(BufferLink{ .in = try self.getBufferPassId(vertBuf.buf.in), .from = if (vertBuf.buf.from) |from| try self.getPassId(from) else null }),
                },

                .bufSlot => |bufSlot| .{
                    .bufSlot = bufSlot.swapBuf(BufferLink{ .in = try self.getBufferPassId(bufSlot.buf.in), .from = if (bufSlot.buf.from) |from| try self.getPassId(from) else null }),
                },

                .texSlot => |texSlot| .{
                    .texSlot = texSlot.swapTex(TextureLink{ .in = try self.getTexturePassId(texSlot.tex.in), .from = if (texSlot.tex.from) |from| try self.getPassId(from) else null }),
                },

                .colorAtt => |att| .{
                    .colorAtt = att.swapTex(TextureLink{ .in = try self.getTexturePassId(att.tex.in), .from = if (att.tex.from) |from| try self.getPassId(from) else null }),
                },

                .depthStencilAtt => |att| .{
                    .depthStencilAtt = att.swapTex(TextureLink{ .in = try self.getTexturePassId(att.tex.in), .from = if (att.tex.from) |from| try self.getPassId(from) else null }),
                },
            };

            try pass.passProperties.append(newProperty);
        }

        return pass;
    }

    pub fn changePassDefinition(self: *RenderRegistryData, passName: []const u8, passDef: PassDefinition) !void {
        if (self.passIdMap.get(passName)) |passId| {
            self.passes.update(passId, try resolvePassDefinition(self, passDef));
            self.updateCounter += 1;
        } else return error.PassDefinitionDoesNotExist;
    }

    pub fn removePassDefinition(self: *RenderRegistryData, name: []const u8) void {
        if (self.passIdMap.get(name)) |passId| {
            self.passIdMap.remove(name);
            self.passes.remove(passId);
            self.passPool.freeKey(passId.val());

            self.updateCounter += 1;
        }
    }

    pub fn addTextureDefinition(self: *RenderRegistryData, newName: []const u8, newTexDesc: TexDesc) !void {
        if (self.texPassIdMap.contains(newName) == true) {
            std.debug.print("ERROR: Texture Definition ({s}) already Exists\n", .{newName});
            return error.TextureNameAlreadyExists;
        }
        const texPassId: TexPassId = .id(self.texPool.tryReserveKey() orelse return error.noFreeTexPassId);

        self.texDefs.upsert(texPassId, newTexDesc);

        const persistentNameSlot = &self.texNames[texPassId.val()];
        persistentNameSlot.* = try .string(newName);

        self.texPassIdMap.putAssumeCapacity(persistentNameSlot.get(), texPassId);

        self.updateCounter += 1;
    }

    pub fn changeTextureDefinition(self: *RenderRegistryData, texName: []const u8, texDef: TexDesc) !void {
        if (self.texPassIdMap.get(texName)) |texPassId| {
            self.texDefs.update(texPassId, texDef);
            self.updateCounter += 1;
        } else return error.TexDefinitionDoesNotExist;
    }

    pub fn removeTextureDefinitionByString(self: *RenderRegistryData, name: []const u8) void {
        if (self.texPassIdMap.get(name)) |texPassId| {
            self.texPassIdMap.remove(name);
            self.texDefs.remove(texPassId);
            self.texPool.freeKey(texPassId.val());

            self.updateCounter += 1;
        }
    }

    pub fn addBufferDefinition(self: *RenderRegistryData, newName: []const u8, newBufDesc: BufDesc) !void {
        if (self.bufPassIdMap.contains(newName) == true) {
            std.debug.print("ERROR: Buffer Definition ({s}) already Exists\n", .{newName});
            return error.BufferNameAlreadyExists;
        }
        const bufPassId: BufPassId = .id(self.bufPool.tryReserveKey() orelse return error.noFreeBufPassId);

        self.bufDefs.upsert(bufPassId, newBufDesc);

        const persistentNameSlot = &self.bufNames[bufPassId.val()];
        persistentNameSlot.* = try .string(newName);

        self.bufPassIdMap.putAssumeCapacity(persistentNameSlot.get(), bufPassId);

        self.updateCounter += 1;
    }

    pub fn changeBufferDefinition(self: *RenderRegistryData, bufName: []const u8, bufDef: BufDesc) !void {
        if (self.bufPassIdMap.get(bufName)) |bufPassId| {
            self.bufDefs.update(bufPassId, bufDef);
            self.updateCounter += 1;
        } else return error.BufDefinitionDoesNotExist;
    }

    pub fn removeBufferDefinition(self: *RenderRegistryData, name: []const u8) void {
        if (self.bufPassIdMap.get(name)) |bufPassId| {
            self.bufPassIdMap.remove(name);
            self.bufDefs.remove(bufPassId);
            self.bufPool.freeKey(bufPassId.val());

            self.updateCounter += 1;
        }
    }

    pub fn setupDefinitions(self: *RenderRegistryData) !void {
        // Shaders
        try RenderRegistrySys.addShaderDefinition(self, "CompRayMarch", sc.compRayMarch);

        try RenderRegistrySys.addShaderDefinition(self, "QuantComp", sc.quantComp);
        try RenderRegistrySys.addShaderDefinition(self, "QuantGrid", sc.quantGrid);
        try RenderRegistrySys.addShaderDefinition(self, "QuantPlane", sc.quantPlane);
        try RenderRegistrySys.addShaderDefinition(self, "QuantFrag", sc.quantFrag);

        try RenderRegistrySys.addShaderDefinition(self, "FrustumMesh", sc.frustumMesh);

        try RenderRegistrySys.addShaderDefinition(self, "DepthViewComp", sc.depthViewComp);

        try RenderRegistrySys.addShaderDefinition(self, "EditorGridMesh", sc.editorGridMesh);
        try RenderRegistrySys.addShaderDefinition(self, "EditorGridFrag", sc.editorGridFrag);

        try RenderRegistrySys.addShaderDefinition(self, "ImguiVert", sc.imguiVert);
        try RenderRegistrySys.addShaderDefinition(self, "ImguiFrag", sc.imguiFrag);

        try RenderRegistrySys.addShaderDefinition(self, "CompositeVert", sc.compositeVert);
        try RenderRegistrySys.addShaderDefinition(self, "CompositeFrag", sc.compositeFrag);

        // Buffers
        try RenderRegistrySys.addBufferDefinition(self, "QuantIndirectSB", rc.INDIRECT_SB);
        try RenderRegistrySys.addBufferDefinition(self, "ReadbackSB", rc.READBACK_SB);

        try RenderRegistrySys.addBufferDefinition(self, "EntitySB", rc.ENTITY_SB);
        try RenderRegistrySys.addBufferDefinition(self, "MainCamUB", rc.CAMERA_UB);
        try RenderRegistrySys.addBufferDefinition(self, "DebugCamUB", rc.CAMERA_UB);

        try RenderRegistrySys.addBufferDefinition(self, "ImguiVB", rc.IMGUI_VB);
        try RenderRegistrySys.addBufferDefinition(self, "ImguiIB", rc.IMGUI_IB);

        // Textures
        try RenderRegistrySys.addTextureDefinition(self, "RayMarchTex", rc.TRANSIENT_COLOR_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "GridTex", rc.TRANSIENT_ATT_TEX);
        try RenderRegistrySys.addTextureDefinition(self, "GridDepthTex", rc.TRANSIENT_DEPTH_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "DebugGridTex", rc.TRANSIENT_ATT_TEX);
        try RenderRegistrySys.addTextureDefinition(self, "DebugGridDepthTex", rc.TRANSIENT_DEPTH_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "PlaneTex", rc.TRANSIENT_ATT_TEX);
        try RenderRegistrySys.addTextureDefinition(self, "PlaneDepthTex", rc.TRANSIENT_DEPTH_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "DebugPlaneTex", rc.TRANSIENT_ATT_TEX);
        try RenderRegistrySys.addTextureDefinition(self, "DebugPlaneDepthTex", rc.TRANSIENT_DEPTH_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "DepthViewTex", rc.TRANSIENT_COLOR_TEX);

        try RenderRegistrySys.addTextureDefinition(self, "TestTileTex", rc.PERSISTENT_COLOR_TEX);
        try RenderRegistrySys.addTextureDefinition(self, "ImguiFontTex", rc.IMGUI_FONT_TEX);

        try RenderRegistrySys.addPassDefinition(self, quantCompPass);

        try RenderRegistrySys.addPassDefinition(self, quantGridPass);
        try RenderRegistrySys.addPassDefinition(self, quantGridDebugPass);
        try RenderRegistrySys.addPassDefinition(self, quantPlanePass);
        try RenderRegistrySys.addPassDefinition(self, quantPlaneDebugPass);

        try RenderRegistrySys.addPassDefinition(self, frustumViewPass);

        try RenderRegistrySys.addPassDefinition(self, editorGridPlaneDebugPass);
        try RenderRegistrySys.addPassDefinition(self, editorGridGridDebugPass);

        try RenderRegistrySys.addPassDefinition(self, depthViewPass);
        try RenderRegistrySys.addPassDefinition(self, compRayMarchPass);
    }
};
