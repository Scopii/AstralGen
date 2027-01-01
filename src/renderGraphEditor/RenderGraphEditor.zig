const RenderGraphQueue = @import("RenderGraphQueue.zig").RenderGraphQueue;
const rgt = @import("RenderGraphTypes.zig");
const spe = @import("../shaderPassEditor/ShaderPassEditor.zig");
const spt = @import("../shaderPassEditor/ShaderPassTypes.zig");
const WindowData = @import("../window/WindowData.zig").WindowData;
const IdAllocator = @import("../core/IdAllocator.zig").IdAllocator;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const String = @import("../globalHelper.zig").String;
const rc = @import("../.configs/renderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const std = @import("std");

const BufVirtualId = ic.BufVirtualId;
const TexVirtualId = ic.TexVirtualId;
const PassDefId = ic.PassDefId;
const PassId = ic.PassId;
const CameraId = ic.CameraId;
const WindowId = ic.WindowId;

pub const NodeKind = enum(u8) { buf, tex, cam, pass, win };

pub const RenderGraphEditorData = struct {
    updateCounter: u64 = 0,
    lastShaderPassUpdate: u64 = std.math.maxInt(u64),
    lastWindowUpdate: u64 = std.math.maxInt(u64),
    initialWindowSyncLogged: bool = false,

    bufDefs: LinkedMap(rgt.BufferDef, rc.BUF_MAX, BufVirtualId, BufVirtualId.MAX) = .{},
    texDefs: LinkedMap(rgt.TextureDef, rc.TEX_MAX, TexVirtualId, TexVirtualId.MAX) = .{},
    cameraNodes: LinkedMap(rgt.CameraNode, rc.CAMERA_MAX, CameraId, CameraId.MAX) = .{},
    passNodes: LinkedMap(rgt.PassNode, rc.PASS_MAX, PassId, PassId.MAX) = .{},
    windowNodes: LinkedMap(rgt.WindowNode, rc.MAX_WINDOWS, WindowId, WindowId.MAX) = .{},

    // Derived state rebuilt solely by RenderGraphEditorSys.rebuildDerived()
    passDerived: LinkedMap(rgt.PassDerived, rc.PASS_MAX, PassId, PassId.MAX) = .{},
    bufStatus: LinkedMap(rgt.NodeStatus, rc.BUF_MAX, BufVirtualId, BufVirtualId.MAX) = .{},
    texStatus: LinkedMap(rgt.NodeStatus, rc.TEX_MAX, TexVirtualId, TexVirtualId.MAX) = .{},
    camStatus: LinkedMap(rgt.NodeStatus, rc.CAMERA_MAX, CameraId, CameraId.MAX) = .{},
    winStatus: LinkedMap(rgt.NodeStatus, rc.MAX_WINDOWS, WindowId, WindowId.MAX) = .{},

    // Startup-only Frame-1 WindowId handoff (consumed once when WindowSys creates .render windows)
    pendingWindowSeeds: FixedList(rgt.PendingWindowSeed, rc.MAX_WINDOWS) = .{},

    activePassCount: u16 = 0,
    dormantPassCount: u16 = 0,
    invalidPassCount: u16 = 0,
    statusMsg: String(128, "") = .{},
    statusIsErr: bool = false,
};

pub const RenderGraphEditorSys = struct {
    // Seeds AstralGen's real 32-node Option G1 graph (2 Cam, 3 visible Buf, 11 Tex, 10 Shader Pass, 3 MIX Pass, 3 pending render Windows).
    pub fn init(self: *RenderGraphEditorData, speData: *const spe.ShaderPassEditorData, idAlloc: *IdAllocator) !void {
        // 2 Cameras (each auto-inserts its hidden origin = .camera Uniform BufferDef with slangType = "CameraData")
        const mainCam = try seedCamera(self, idAlloc, "MainCam", "MainCamUB", .{ 0.0, 5.0, -20.0 }, 170.0, 0.0, 60.0, 0.1, 100.0);
        const debugCam = try seedCamera(self, idAlloc, "DebugCam", "DebugCamUB", .{ 0.0, 20.0, -45.0 }, 170.0, 0.0, 110.0, 0.1, 300.0);

        // 3 Visible BufferDefs
        const entityBuf = try seedBuf(self, idAlloc, .{
            .name = try .string("EntitySB"),
            .origin = .external,
            .share = .persistent,
            .mem = .Gpu,
            .typ = .Storage,
            .slangType = try .string("Object"),
            .elementSize = rc.ENTITY_SB.elementSize,
            .len = rc.ENTITY_COUNT,
            .update = .Rarely,
            .resize = .Fit,
        });
        const readbackBuf = try seedBuf(self, idAlloc, .{
            .name = try .string("ReadbackSB"),
            .origin = .graph,
            .share = .persistent,
            .mem = .CpuRead,
            .typ = .Storage,
            .slangType = try .string("ReadbackData"),
            .elementSize = rc.READBACK_SB.elementSize,
            .len = 1,
            .update = .PerFrame,
            .resize = .Block,
        });
        const indirectBuf = try seedBuf(self, idAlloc, .{
            .name = try .string("QuantIndirectSB"),
            .origin = .graph,
            .share = .transient,
            .mem = .Gpu,
            .typ = .Indirect,
            .slangType = try .string("IndirectCommand"),
            .elementSize = rc.INDIRECT_SB.elementSize,
            .len = 1,
            .update = .PerFrame,
            .resize = .Block,
        });

        // 11 TextureDefs (1 external persistent + 10 transients)
        const testTileTex = try seedTex(self, idAlloc, .{
            .name = try .string("TestTileTex"),
            .origin = .external,
            .share = .persistent,
            .mem = .Gpu,
            .format = .Color16,
            .width = 256,
            .height = 256,
            .depth = 1,
            .fitPass = false,
            .update = .Rarely,
            .resize = .Block,
            .usage = .{ .storage = true, .sampled = true },
        });
        const rayMarchTex = try seedTransientTex(self, idAlloc, "RayMarchTex", .Color16);
        const gridTex = try seedTransientTex(self, idAlloc, "GridTex", .Color16);
        const gridDepthTex = try seedTransientTex(self, idAlloc, "GridDepthTex", .Depth32);
        const debugGridTex = try seedTransientTex(self, idAlloc, "DebugGridTex", .Color16);
        const debugGridDepthTex = try seedTransientTex(self, idAlloc, "DebugGridDepthTex", .Depth32);
        const planeTex = try seedTransientTex(self, idAlloc, "PlaneTex", .Color16);
        const planeDepthTex = try seedTransientTex(self, idAlloc, "PlaneDepthTex", .Depth32);
        const debugPlaneTex = try seedTransientTex(self, idAlloc, "DebugPlaneTex", .Color16);
        const debugPlaneDepthTex = try seedTransientTex(self, idAlloc, "DebugPlaneDepthTex", .Depth32);
        const depthViewTex = try seedTransientTex(self, idAlloc, "DepthViewTex", .Color16);

        const qCompDef = speData.quantCompPassId orelse return error.MissingSeedPassDef;
        const qGridDef = speData.quantGridPassId orelse return error.MissingSeedPassDef;
        const qPlaneDef = speData.quantPlanePassId orelse return error.MissingSeedPassDef;
        const frustumDef = speData.frustumViewPassId orelse return error.MissingSeedPassDef;
        const edGridDef = speData.editorGridPassId orelse return error.MissingSeedPassDef;
        const depthViewDef = speData.depthViewPassId orelse return error.MissingSeedPassDef;
        const rayMarchDef = speData.compRayMarchPassId orelse return error.MissingSeedPassDef;

        // 1. QuantComp
        var pQuantComp = rgt.ShaderPassNode{ .passDefId = qCompDef };
        try bindBufRoot(&pQuantComp, speData, qCompDef, "indirectCmds", indirectBuf);
        try bindBufRoot(&pQuantComp, speData, qCompDef, "entities", entityBuf);
        const quantCompId = try seedPass(self, idAlloc, .{ .name = try .string("QuantComp"), .kind = .{ .shader = pQuantComp } });
        const quantCompOutSlot = try findSlotKey(speData, qCompDef, "indirectCmds");

        // 2. CompRayMarch
        var pRayMarch = rgt.ShaderPassNode{ .passDefId = rayMarchDef };
        try bindBufRoot(&pRayMarch, speData, rayMarchDef, "entities", entityBuf);
        try bindBufRoot(&pRayMarch, speData, rayMarchDef, "viewCam", mainCam.bufId);
        try bindTexRoot(&pRayMarch, speData, rayMarchDef, "outputTex", .{ .tex = rayMarchTex });
        try bindBufRoot(&pRayMarch, speData, rayMarchDef, "readback", readbackBuf);
        try bindTexRoot(&pRayMarch, speData, rayMarchDef, "tileTex", .{ .tex = testTileTex });
        const rayMarchId = try seedPass(self, idAlloc, .{ .name = try .string("CompRayMarch"), .kind = .{ .shader = pRayMarch } });
        const rayMarchOutSlot = try findSlotKey(speData, rayMarchDef, "outputTex");

        // 3. QuantGridMain
        var pQuantGridMain = rgt.ShaderPassNode{ .passDefId = qGridDef };
        try bindBufPassOut(&pQuantGridMain, speData, qGridDef, "IndirectBuf", quantCompId, quantCompOutSlot);
        try bindBufRoot(&pQuantGridMain, speData, qGridDef, "viewCam", mainCam.bufId);
        try bindBufRoot(&pQuantGridMain, speData, qGridDef, "renderCam", mainCam.bufId);
        try bindTexRoot(&pQuantGridMain, speData, qGridDef, "Color", .{ .tex = gridTex });
        try bindTexRoot(&pQuantGridMain, speData, qGridDef, "Depth", .{ .tex = gridDepthTex });
        const quantGridMainId = try seedPass(self, idAlloc, .{ .name = try .string("QuantGridMain"), .kind = .{ .shader = pQuantGridMain } });
        const qGridColorSlot = try findSlotKey(speData, qGridDef, "Color");
        const qGridDepthSlot = try findSlotKey(speData, qGridDef, "Depth");

        // 4. QuantGridDebug
        var pQuantGridDebug = rgt.ShaderPassNode{ .passDefId = qGridDef };
        try bindBufPassOut(&pQuantGridDebug, speData, qGridDef, "IndirectBuf", quantCompId, quantCompOutSlot);
        try bindBufRoot(&pQuantGridDebug, speData, qGridDef, "viewCam", debugCam.bufId);
        try bindBufRoot(&pQuantGridDebug, speData, qGridDef, "renderCam", mainCam.bufId);
        try bindTexRoot(&pQuantGridDebug, speData, qGridDef, "Color", .{ .tex = debugGridTex });
        try bindTexRoot(&pQuantGridDebug, speData, qGridDef, "Depth", .{ .tex = debugGridDepthTex });
        const quantGridDebugId = try seedPass(self, idAlloc, .{ .name = try .string("QuantGridDebug"), .kind = .{ .shader = pQuantGridDebug } });

        // 5. QuantPlaneMain
        var pQuantPlaneMain = rgt.ShaderPassNode{ .passDefId = qPlaneDef };
        try bindBufPassOut(&pQuantPlaneMain, speData, qPlaneDef, "IndirectBuf", quantCompId, quantCompOutSlot);
        try bindBufRoot(&pQuantPlaneMain, speData, qPlaneDef, "viewCam", mainCam.bufId);
        try bindBufRoot(&pQuantPlaneMain, speData, qPlaneDef, "renderCam", mainCam.bufId);
        try bindTexRoot(&pQuantPlaneMain, speData, qPlaneDef, "Color", .{ .tex = planeTex });
        try bindTexRoot(&pQuantPlaneMain, speData, qPlaneDef, "Depth", .{ .tex = planeDepthTex });
        const quantPlaneMainId = try seedPass(self, idAlloc, .{ .name = try .string("QuantPlaneMain"), .kind = .{ .shader = pQuantPlaneMain } });
        const qPlaneColorSlot = try findSlotKey(speData, qPlaneDef, "Color");
        const qPlaneDepthSlot = try findSlotKey(speData, qPlaneDef, "Depth");

        // 6. QuantPlaneDebug
        var pQuantPlaneDebug = rgt.ShaderPassNode{ .passDefId = qPlaneDef };
        try bindBufPassOut(&pQuantPlaneDebug, speData, qPlaneDef, "IndirectBuf", quantCompId, quantCompOutSlot);
        try bindBufRoot(&pQuantPlaneDebug, speData, qPlaneDef, "viewCam", debugCam.bufId);
        try bindBufRoot(&pQuantPlaneDebug, speData, qPlaneDef, "renderCam", mainCam.bufId);
        try bindTexRoot(&pQuantPlaneDebug, speData, qPlaneDef, "Color", .{ .tex = debugPlaneTex });
        try bindTexRoot(&pQuantPlaneDebug, speData, qPlaneDef, "Depth", .{ .tex = debugPlaneDepthTex });
        const quantPlaneDebugId = try seedPass(self, idAlloc, .{ .name = try .string("QuantPlaneDebug"), .kind = .{ .shader = pQuantPlaneDebug } });

        // 7. EditorGridGridDebug
        var pEdGridG = rgt.ShaderPassNode{ .passDefId = edGridDef };
        try bindBufRoot(&pEdGridG, speData, edGridDef, "viewCam", debugCam.bufId);
        try bindTexPassOut(&pEdGridG, speData, edGridDef, "Color", quantGridDebugId, qGridColorSlot);
        try bindTexPassOut(&pEdGridG, speData, edGridDef, "Depth", quantGridDebugId, qGridDepthSlot);
        const edGridGId = try seedPass(self, idAlloc, .{ .name = try .string("EditorGridGridDebug"), .kind = .{ .shader = pEdGridG } });
        const edGridColorSlot = try findSlotKey(speData, edGridDef, "Color");
        const edGridDepthSlot = try findSlotKey(speData, edGridDef, "Depth");

        // 8. FrustumView (slot order matches src/.assets/passes/quant/FrustumView.zig:16-17)
        var pFrustum = rgt.ShaderPassNode{ .passDefId = frustumDef };
        try bindBufRoot(&pFrustum, speData, frustumDef, "viewCam", mainCam.bufId);
        try bindBufRoot(&pFrustum, speData, frustumDef, "renderCam", debugCam.bufId);
        try bindTexPassOut(&pFrustum, speData, frustumDef, "Color", quantPlaneDebugId, qPlaneColorSlot);
        try bindTexPassOut(&pFrustum, speData, frustumDef, "Depth", quantPlaneDebugId, qPlaneDepthSlot);
        const frustumId = try seedPass(self, idAlloc, .{ .name = try .string("FrustumView"), .kind = .{ .shader = pFrustum } });
        const frustumColorSlot = try findSlotKey(speData, frustumDef, "Color");
        const frustumDepthSlot = try findSlotKey(speData, frustumDef, "Depth");

        // 9. DepthView (renderScaling = 2.0)
        var pDepthView = rgt.ShaderPassNode{ .passDefId = depthViewDef, .renderScaling = 2.0 };
        try bindBufRoot(&pDepthView, speData, depthViewDef, "viewCam", mainCam.bufId);
        try bindTexRoot(&pDepthView, speData, depthViewDef, "depthOut", .{ .tex = depthViewTex });
        try bindTexPassOut(&pDepthView, speData, depthViewDef, "depthIn", edGridGId, edGridDepthSlot);
        const depthViewId = try seedPass(self, idAlloc, .{ .name = try .string("DepthView"), .kind = .{ .shader = pDepthView } });
        const depthViewOutSlot = try findSlotKey(speData, depthViewDef, "depthOut");

        // 10. EditorGridPlaneDebug
        var pEdGridP = rgt.ShaderPassNode{ .passDefId = edGridDef };
        try bindBufRoot(&pEdGridP, speData, edGridDef, "viewCam", debugCam.bufId);
        try bindTexPassOut(&pEdGridP, speData, edGridDef, "Color", frustumId, frustumColorSlot);
        try bindTexPassOut(&pEdGridP, speData, edGridDef, "Depth", frustumId, frustumDepthSlot);
        const edGridPId = try seedPass(self, idAlloc, .{ .name = try .string("EditorGridPlaneDebug"), .kind = .{ .shader = pEdGridP } });

        // 11. DepthMix (MIX -> Depth Window.Swapchain via Frame-1 PendingWindowSeed)
        var cDepth: rgt.CompositePassNode = .{};
        try cDepth.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = depthViewId, .slot = .{ .shaderSlot = depthViewOutSlot } } } },
            .areaX = 0.0,
            .areaY = 0.0,
            .areaWidth = 1.0,
            .areaHeight = 1.0,
        });
        const depthMixId = try seedPass(self, idAlloc, .{ .name = try .string("DepthMix"), .kind = .{ .composite = cDepth } });

        // 12. MainMix (MIX -> Main Window.Swapchain via Frame-1 PendingWindowSeed)
        var cMain: rgt.CompositePassNode = .{};
        try cMain.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = rayMarchId, .slot = .{ .shaderSlot = rayMarchOutSlot } } } },
            .areaX = 0.0,
            .areaY = 0.0,
            .areaWidth = 1.0,
            .areaHeight = 1.0,
        });
        const mainMixId = try seedPass(self, idAlloc, .{ .name = try .string("MainMix"), .kind = .{ .composite = cMain } });

        // 13. DebugQuad (MIX -> Debug Window.Swapchain, 4 quadrants, zero redundant Bot Left overdraw)
        var cDebug: rgt.CompositePassNode = .{};
        try cDebug.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = edGridGId, .slot = .{ .shaderSlot = edGridColorSlot } } } },
            .areaX = 0.0,
            .areaY = 0.0,
            .areaWidth = 0.5,
            .areaHeight = 0.5,
        });
        try cDebug.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = quantGridMainId, .slot = .{ .shaderSlot = qGridColorSlot } } } },
            .areaX = 0.5,
            .areaY = 0.0,
            .areaWidth = 0.5,
            .areaHeight = 0.5,
        });
        try cDebug.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = edGridPId, .slot = .{ .shaderSlot = edGridColorSlot } } } },
            .areaX = 0.0,
            .areaY = 0.5,
            .areaWidth = 0.5,
            .areaHeight = 0.5,
        });
        try cDebug.layers.append(.{
            .source = .{ .source = .{ .passOut = .{ .passId = quantPlaneMainId, .slot = .{ .shaderSlot = qPlaneColorSlot } } } },
            .areaX = 0.5,
            .areaY = 0.5,
            .areaWidth = 0.5,
            .areaHeight = 0.5,
        });
        const debugQuadId = try seedPass(self, idAlloc, .{ .name = try .string("DebugQuad"), .kind = .{ .composite = cDebug } });

        // Frame-1 PendingWindowSeeds (consumed once WindowSys creates the 3 .render windows)
        var depthAreas: FixedList(rgt.CameraArea, rc.MAX_CAMERA_AREAS) = .{};
        try depthAreas.append(.{ .cameraId = debugCam.camId, .areaX = 0.0, .areaY = 0.0, .areaWidth = 1.0, .areaHeight = 1.0 });
        try self.pendingWindowSeeds.append(.{ .title = try .string("Depth Window"), .compositePassId = depthMixId, .cameraAreas = depthAreas });

        var mainAreas: FixedList(rgt.CameraArea, rc.MAX_CAMERA_AREAS) = .{};
        try mainAreas.append(.{ .cameraId = mainCam.camId, .areaX = 0.0, .areaY = 0.0, .areaWidth = 1.0, .areaHeight = 1.0 });
        try self.pendingWindowSeeds.append(.{ .title = try .string("Main Window"), .compositePassId = mainMixId, .cameraAreas = mainAreas });

        var debugAreas: FixedList(rgt.CameraArea, rc.MAX_CAMERA_AREAS) = .{};
        try debugAreas.append(.{ .cameraId = debugCam.camId, .areaX = 0.0, .areaY = 0.0, .areaWidth = 0.5, .areaHeight = 0.5 });
        try debugAreas.append(.{ .cameraId = mainCam.camId, .areaX = 0.5, .areaY = 0.0, .areaWidth = 0.5, .areaHeight = 0.5 });
        try debugAreas.append(.{ .cameraId = debugCam.camId, .areaX = 0.0, .areaY = 0.5, .areaWidth = 0.5, .areaHeight = 0.5 });
        try debugAreas.append(.{ .cameraId = mainCam.camId, .areaX = 0.5, .areaY = 0.5, .areaWidth = 0.5, .areaHeight = 0.5 });
        try self.pendingWindowSeeds.append(.{ .title = try .string("Debug Window"), .compositePassId = debugQuadId, .cameraAreas = debugAreas });

        self.lastShaderPassUpdate = speData.updateCounter;
        _ = normalize(self, speData);
        rebuildDerived(self, speData);
    }

    // Strict single-writer entry point: runs immediately after ShaderPassEditorSys.update (zero 1-frame stale lag).
    pub fn update(
        self: *RenderGraphEditorData,
        queue: *RenderGraphQueue,
        speData: *const spe.ShaderPassEditorData,
        windowData: *const WindowData,
        idAlloc: *IdAllocator,
    ) void {
        const hasQueue = queue.get().len > 0;
        const speChanged = self.lastShaderPassUpdate != speData.updateCounter;
        const winChanged = self.lastWindowUpdate != windowData.updateCounter;
        if (!hasQueue and !speChanged and !winChanged) return;

        for (queue.get()) |event| {
            switch (event) {
                .createBuf => |ev| applyCreateBuf(self, idAlloc, ev.id, ev.item),
                .updateBuf => |ev| applyUpdateBuf(self, ev.id, ev.item),
                .deleteBuf => |id| applyDeleteBuf(self, idAlloc, id),

                .createTex => |ev| applyCreateTex(self, idAlloc, ev.id, ev.item),
                .updateTex => |ev| applyUpdateTex(self, ev.id, ev.item),
                .deleteTex => |id| applyDeleteTex(self, idAlloc, id),

                .createCamera => |ev| applyCreateCamera(self, idAlloc, ev.id, ev.item),
                .updateCamera => |ev| applyUpdateCamera(self, ev.id, ev.item),
                .deleteCamera => |id| applyDeleteCamera(self, idAlloc, id),

                .createPass => |ev| applyCreatePass(self, idAlloc, ev.id, ev.item),
                .updatePass => |ev| applyUpdatePass(self, ev.id, ev.item),
                .deletePass => |id| applyDeletePass(self, idAlloc, id),

                .updateWindow => |ev| applyUpdateWindow(self, ev.id, ev.item),

                .stripInvalidLinks => |pid| applyStripInvalidLinks(self, pid),
            }
        }
        queue.clear();

        if (winChanged) {
            if (syncWindows(self, windowData)) self.updateCounter += 1;
            self.lastWindowUpdate = windowData.updateCounter;
        }
        if (speChanged) {
            self.lastShaderPassUpdate = speData.updateCounter;
        }

        const prevAct = self.activePassCount;
        const prevDor = self.dormantPassCount;
        const prevInv = self.invalidPassCount;

        const dropped = normalize(self, speData);
        if (dropped > 0) self.updateCounter += 1;
        rebuildDerived(self, speData);

        if (!self.initialWindowSyncLogged and self.pendingWindowSeeds.len == 0 and self.windowNodes.getLen() > 0) {
            self.initialWindowSyncLogged = true;
            std.debug.print(
                "RenderGraphEditorSys: synced {d} render window(s) -> {d} active | {d} dormant | {d} invalid ({d} visible nodes)\n",
                .{ self.windowNodes.getLen(), self.activePassCount, self.dormantPassCount, self.invalidPassCount, countVisibleNodes(self) },
            );
        } else if (self.initialWindowSyncLogged and (prevAct != self.activePassCount or prevDor != self.dormantPassCount or prevInv != self.invalidPassCount or dropped > 0)) {
            std.debug.print(
                "RenderGraphEditorSys: {d} active | {d} dormant | {d} invalid (dropped {d} structural link(s))\n",
                .{ self.activePassCount, self.dormantPassCount, self.invalidPassCount, dropped },
            );
        }
    }

    // --- Pure read-only helpers for UI & downstream consumers ---

    pub fn countVisibleNodes(data: *const RenderGraphEditorData) u32 {
        var visibleBufs: u32 = 0;
        for (data.bufDefs.getConstItems()) |*b| {
            if (b.origin != .camera) visibleBufs += 1;
        }
        return visibleBufs + data.texDefs.getLen() + data.cameraNodes.getLen() + data.passNodes.getLen() + data.windowNodes.getLen();
    }

    pub fn getSlotSlangType(speData: *const spe.ShaderPassEditorData, slotKey: spe.PassSlotKey) []const u8 {
        return switch (slotKey) {
            .shaderInput => |siId| {
                const inp = speData.shaderInputs.getConstPtrByKeySave(siId) orelse return "";
                return switch (inp.spec) {
                    .uniformBuf => |*b| b.slangType.get(),
                    .storageBuf => |*b| b.slangType.get(),
                    .tex => "",
                };
            },
            else => "",
        };
    }

    pub fn slangTypesMatch(bufSlangType: []const u8, slotSlangType: []const u8) bool {
        const a = std.mem.trim(u8, bufSlangType, " \t\r\n");
        const b = std.mem.trim(u8, slotSlangType, " \t\r\n");
        if (a.len == 0 or b.len == 0) return true;
        return std.mem.eql(u8, a, b);
    }

    pub fn texRootMatchesSlot(
        data: *const RenderGraphEditorData,
        root: rgt.TexRoot,
        kind: spe.SlotKind,
        isCompositeLayer: bool,
    ) bool {
        return switch (root) {
            .swapchain => |wid| !isCompositeLayer and kind == .colorAtt and data.windowNodes.isKeyValid(wid) and data.windowNodes.isKeyUsed(wid),
            .tex => |tid| blk: {
                const tex = data.texDefs.getConstPtrByKeySave(tid) orelse break :blk false;
                break :blk rgt.texFormatMatchesSlot(tex.format, kind, isCompositeLayer);
            },
        };
    }

    // Vulkan-exact drag-time validation for Buffer wires (shared with RenderGraphEditorUi)
    pub fn canLinkBuf(
        data: *const RenderGraphEditorData,
        speData: *const spe.ShaderPassEditorData,
        src: rgt.BufSource,
        targetPassId: PassId,
        targetSlot: spe.PassSlotKey,
    ) bool {
        const targetPass = data.passNodes.getConstPtrByKeySave(targetPassId) orelse return false;
        const targetShader = switch (targetPass.kind) {
            .shader => |*sp| sp,
            .composite => return false,
        };
        const targetDefId = targetShader.passDefId orelse return false;
        const targetSlots = speData.cachedSlots.getConstPtrByKeySave(targetDefId) orelse return false;
        const slot = findPassSlot(targetSlots, targetSlot) orelse return false;
        if (rgt.slotDomain(slot.kind) != .buf) return false;
        const targetSlang = getSlotSlangType(speData, targetSlot);

        switch (src) {
            .root => |bid| {
                const buf = data.bufDefs.getConstPtrByKeySave(bid) orelse return false;
                return rgt.bufTypeMatchesSlot(buf.typ, slot.kind) and slangTypesMatch(buf.slangType.get(), targetSlang);
            },
            .passOut => |ref| {
                if (ref.passId == targetPassId) return false;
                const upPass = data.passNodes.getConstPtrByKeySave(ref.passId) orelse return false;
                const upShader = switch (upPass.kind) {
                    .shader => |*sp| sp,
                    .composite => return false,
                };
                const upSk = switch (ref.slot) {
                    .shaderSlot => |sk| sk,
                    .compositeTarget => return false,
                };
                const upDefId = upShader.passDefId orelse return false;
                const upSlots = speData.cachedSlots.getConstPtrByKeySave(upDefId) orelse return false;
                const upSlot = findPassSlot(upSlots, upSk) orelse return false;
                if (rgt.slotDomain(upSlot.kind) != .buf) return false;

                if (upShader.findLink(upSk)) |upLnk| {
                    if (upLnk.payload == .buf) {
                        if (upLnk.payload.buf.resolvedRes) |bid| {
                            const buf = data.bufDefs.getConstPtrByKeySave(bid) orelse return false;
                            return rgt.bufTypeMatchesSlot(buf.typ, slot.kind) and slangTypesMatch(buf.slangType.get(), targetSlang);
                        }
                    }
                }
                // Unrooted upstream buffer slot: reject obvious Uniform <-> non-Uniform & slangType mismatch
                if ((upSlot.kind == .uniformBuf) != (slot.kind == .uniformBuf)) return false;
                return slangTypesMatch(getSlotSlangType(speData, upSk), targetSlang);
            },
        }
    }

    // Vulkan-exact drag-time validation for Texture / Swapchain wires (targetSlot == null => CompositePass target or layer)
    pub fn canLinkTex(
        data: *const RenderGraphEditorData,
        speData: *const spe.ShaderPassEditorData,
        src: rgt.TexSource,
        targetPassId: PassId,
        targetSlot: ?spe.PassSlotKey,
        isCompositeLayer: bool,
    ) bool {
        const targetPass = data.passNodes.getConstPtrByKeySave(targetPassId) orelse return false;
        const targetKind: spe.SlotKind = if (targetSlot) |tsk| blk: {
            if (isCompositeLayer) return false;
            const sp = switch (targetPass.kind) {
                .shader => |*s| s,
                .composite => return false,
            };
            const defId = sp.passDefId orelse return false;
            const slots = speData.cachedSlots.getConstPtrByKeySave(defId) orelse return false;
            const slot = findPassSlot(slots, tsk) orelse return false;
            if (rgt.slotDomain(slot.kind) != .tex) return false;
            break :blk slot.kind;
        } else blk: {
            if (targetPass.kind != .composite) return false;
            break :blk if (isCompositeLayer) .texSampled else .colorAtt;
        };

        switch (src) {
            .root => |root| return texRootMatchesSlot(data, root, targetKind, isCompositeLayer),
            .passOut => |ref| {
                if (ref.passId == targetPassId) return false;
                const upPass = data.passNodes.getConstPtrByKeySave(ref.passId) orelse return false;
                switch (upPass.kind) {
                    .composite => |*cp| {
                        if (ref.slot != .compositeTarget) return false;
                        if (cp.target) |*tgt| {
                            if (tgt.resolvedRes) |root| return texRootMatchesSlot(data, root, targetKind, isCompositeLayer);
                        }
                        return targetKind != .depthStencilAtt;
                    },
                    .shader => |*sp| {
                        const upSk = switch (ref.slot) {
                            .shaderSlot => |sk| sk,
                            .compositeTarget => return false,
                        };
                        const upDefId = sp.passDefId orelse return false;
                        const upSlots = speData.cachedSlots.getConstPtrByKeySave(upDefId) orelse return false;
                        const upSlot = findPassSlot(upSlots, upSk) orelse return false;
                        if (rgt.slotDomain(upSlot.kind) != .tex) return false;

                        if (sp.findLink(upSk)) |upLnk| {
                            if (upLnk.payload == .tex) {
                                if (upLnk.payload.tex.resolvedRes) |root| {
                                    return texRootMatchesSlot(data, root, targetKind, isCompositeLayer);
                                }
                            }
                        }
                        // Unrooted upstream texture slot: reject obvious Depth <-> Color/Storage/MIX Layer mismatch
                        if (upSlot.kind == .depthStencilAtt and (targetKind == .colorAtt or targetKind == .texStorage or isCompositeLayer)) return false;
                        if ((upSlot.kind == .colorAtt or upSlot.kind == .texStorage) and targetKind == .depthStencilAtt) return false;
                        return true;
                    },
                }
            },
        }
    }

    pub fn makeUniqueName(data: *const RenderGraphEditorData, comptime kind: NodeKind, base: []const u8) rgt.NameStr {
        var i: u32 = 1;
        while (i < 1000) : (i += 1) {
            var buf: [rgt.NAME_CAP + 1]u8 = undefined;
            const s = std.fmt.bufPrint(&buf, "{s}_{d}", .{ base, i }) catch break;
            if (!isDuplicateName(data, kind, s, null)) return rgt.NameStr.string(s) catch .{};
        }
        return rgt.NameStr.string(base) catch .{};
    }

    // --- Structural normalization (drops impossible/dangling links; preserves format/type edits for red diagnostics) ---

    pub fn normalize(self: *RenderGraphEditorData, speData: *const spe.ShaderPassEditorData) u32 {
        var dropped: u32 = 0;

        // First clear passDefId on passes whose PassDefinition was deleted so downstream passOut checks see it
        for (self.passNodes.getItems()) |*pass| {
            switch (pass.kind) {
                .shader => |*sp| {
                    if (sp.passDefId) |defId| {
                        if (!speData.passDefs.isKeyUsed(defId)) {
                            sp.passDefId = null;
                            dropped += sp.links.len;
                            sp.links.clear();
                        }
                    }
                },
                .composite => {},
            }
        }

        for (self.passNodes.getItems(), 0..) |*pass, pIdx| {
            const selfPassId = self.passNodes.getKeyByIndex(@intCast(pIdx));
            switch (pass.kind) {
                .shader => |*sp| {
                    const defId = sp.passDefId orelse continue;
                    const slots = speData.cachedSlots.getConstPtrByKeySave(defId);
                    var i: usize = sp.links.len;
                    while (i > 0) {
                        i -= 1;
                        const lnk = sp.links.buffer[i];
                        const slot = if (slots) |sl| findPassSlot(sl, lnk.targetSlot) else null;

                        var dup = false;
                        for (sp.links.buffer[0..i]) |prev| {
                            if (prev.targetSlot.eql(lnk.targetSlot)) {
                                dup = true;
                                break;
                            }
                        }

                        const keep = blk: {
                            if (slot == null or dup) break :blk false;
                            const expectedDomain = rgt.slotDomain(slot.?.kind);
                            switch (lnk.payload) {
                                .buf => |b| {
                                    if (expectedDomain != .buf) break :blk false;
                                    break :blk isValidBufSource(self, speData, selfPassId, b.source);
                                },
                                .tex => |t| {
                                    if (expectedDomain != .tex) break :blk false;
                                    break :blk isValidTexSource(self, speData, selfPassId, t.source);
                                },
                            }
                        };

                        if (!keep) {
                            sp.links.removeInOrder(@intCast(i));
                            dropped += 1;
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |tgt| {
                        if (!isValidTexSource(self, speData, selfPassId, tgt.source)) {
                            cp.target = null;
                            dropped += 1;
                        }
                    }
                    var i: usize = cp.layers.len;
                    while (i > 0) {
                        i -= 1;
                        if (!isValidTexSource(self, speData, selfPassId, cp.layers.buffer[i].source.source)) {
                            cp.layers.removeInOrder(@intCast(i));
                            dropped += 1;
                        }
                    }
                },
            }
        }

        for (self.windowNodes.getItems()) |*wn| {
            for (wn.cameraAreas.slice()) |*area| {
                if (area.cameraId) |cid| {
                    if (!self.cameraNodes.isKeyUsed(cid)) area.cameraId = null;
                }
            }
        }

        return dropped;
    }

    // --- Exact 2-Pass Kahn rebuildDerived() + Timeline-Equivalent Validation + Active/Dormant/Invalid Cascade ---

    const UsageEntry = struct {
        passIdx: u16,
        res: rgt.ResKey,
        isWrite: bool,
    };

    pub fn rebuildDerived(self: *RenderGraphEditorData, speData: *const spe.ShaderPassEditorData) void {
        self.passDerived.clear();
        self.bufStatus.clear();
        self.texStatus.clear();
        self.camStatus.clear();
        self.winStatus.clear();
        self.activePassCount = 0;
        self.dormantPassCount = 0;
        self.invalidPassCount = 0;

        const n: usize = self.passNodes.getLen();
        for (self.passNodes.getItems(), 0..) |*pass, i| {
            const pid = self.passNodes.getKeyByIndex(@intCast(i));
            self.passDerived.upsert(pid, .{});
            resetPassLinks(pass);
        }

        // Pass 1: Wiring Graph Kahn Sort over ALL passOut edges (solid + relay)
        var inDeg: [rc.PASS_MAX]u16 = @splat(0);
        var adj: [rc.PASS_MAX]FixedList(u16, rc.PASS_MAX) = @splat(.{});

        for (self.passNodes.getConstItems(), 0..) |*pass, i| {
            const dst: u16 = @intCast(i);
            switch (pass.kind) {
                .shader => |*sp| {
                    for (sp.links.constSlice()) |*lnk| {
                        if (lnk.passOutRef()) |ref| {
                            if (self.passNodes.getIndexByKeySave(ref.passId)) |uIdx| {
                                addUniqueEdge(&adj, &inDeg, @intCast(uIdx), dst);
                            }
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| {
                        if (tgt.source == .passOut) {
                            if (self.passNodes.getIndexByKeySave(tgt.source.passOut.passId)) |uIdx| {
                                addUniqueEdge(&adj, &inDeg, @intCast(uIdx), dst);
                            }
                        }
                    }
                    for (cp.layers.constSlice()) |*layer| {
                        if (layer.source.source == .passOut) {
                            if (self.passNodes.getIndexByKeySave(layer.source.source.passOut.passId)) |uIdx| {
                                addUniqueEdge(&adj, &inDeg, @intCast(uIdx), dst);
                            }
                        }
                    }
                },
            }
        }

        var queue: [rc.PASS_MAX]u16 = undefined;
        var qHead: usize = 0;
        var qTail: usize = 0;
        for (0..n) |i| {
            if (inDeg[i] == 0) {
                queue[qTail] = @intCast(i);
                qTail += 1;
            }
        }

        var topoOrder: FixedList(u16, rc.PASS_MAX) = .{};
        var visited: [rc.PASS_MAX]bool = @splat(false);
        while (qHead < qTail) {
            const cur = queue[qHead];
            qHead += 1;
            visited[cur] = true;
            topoOrder.appendAssumeCapacity(cur);
            for (adj[cur].constSlice()) |nxt| {
                inDeg[nxt] -= 1;
                if (inDeg[nxt] == 0) {
                    queue[qTail] = nxt;
                    qTail += 1;
                }
            }
        }

        // Unvisited passes participate in or lie downstream of a wiring/relay cycle
        for (0..n) |i| {
            if (!visited[i]) {
                const pid = self.passNodes.getKeyByIndex(@intCast(i));
                const d = self.passDerived.getPtrByKey(pid);
                d.hasCycle = true;
                d.depth = null;
                d.status = .invalid;
                d.addDiag("Wiring or relay cycle detected");
            }
        }

        // Single forward pass in topological wiring order: resolve resolvedRes, resolvedDepPass, isRelay
        for (topoOrder.constSlice()) |idx| {
            const pid = self.passNodes.getKeyByIndex(idx);
            const pass = self.passNodes.getPtrByIndex(idx);
            const derived = self.passDerived.getPtrByKey(pid);

            switch (pass.kind) {
                .shader => |*sp| {
                    const slots = if (sp.passDefId) |defId| speData.cachedSlots.getConstPtrByKeySave(defId) else null;
                    for (sp.links.slice()) |*lnk| {
                        const targetSlot = if (slots) |sl| findPassSlot(sl, lnk.targetSlot) else null;
                        const targetIsWrite = if (targetSlot) |ts| ts.isWrite else false;
                        switch (lnk.payload) {
                            .buf => |*b| resolveBufLink(self, speData, b, targetIsWrite, derived),
                            .tex => |*t| resolveTexLink(self, speData, t, targetIsWrite, derived),
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| resolveTexLink(self, speData, tgt, true, derived);
                    for (cp.layers.slice()) |*layer| resolveTexLink(self, speData, &layer.source, false, derived);
                },
            }
        }

        // Pass 2: True GPU Execution Depth (D0..Dn) & Ancestor Reachability strictly from resolvedDepPass edges
        var anc: [rc.PASS_MAX][rc.PASS_MAX]bool = @splat(@splat(false));
        for (topoOrder.constSlice()) |idx| {
            const pid = self.passNodes.getKeyByIndex(idx);
            const pass = self.passNodes.getConstPtrByIndex(idx);
            var maxDepth: u16 = 0;

            switch (pass.kind) {
                .shader => |*sp| {
                    for (sp.links.constSlice()) |*lnk| {
                        if (lnk.resolvedDepPass()) |depPid| {
                            accumulateDep(self, idx, depPid, &maxDepth, &anc);
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| {
                        if (tgt.resolvedDepPass) |depPid| accumulateDep(self, idx, depPid, &maxDepth, &anc);
                    }
                    for (cp.layers.constSlice()) |*layer| {
                        if (layer.source.resolvedDepPass) |depPid| accumulateDep(self, idx, depPid, &maxDepth, &anc);
                    }
                },
            }
            self.passDerived.getPtrByKey(pid).depth = maxDepth;
        }

        // Pass 2b: Slot completeness, Vulkan format / BufferType / slangType checks, and usage collection for timeline checks
        var usages: FixedList(UsageEntry, rc.PASS_MAX * rc.PASS_LINK_MAX) = .{};

        for (self.passNodes.getItems(), 0..) |*pass, i| {
            const idx: u16 = @intCast(i);
            const pid = self.passNodes.getKeyByIndex(idx);
            const derived = self.passDerived.getPtrByKey(pid);

            switch (pass.kind) {
                .shader => |*sp| {
                    const defId = sp.passDefId orelse {
                        derived.addDiag("Missing PassDefinition");
                        continue;
                    };
                    const slots = speData.cachedSlots.getConstPtrByKeySave(defId) orelse {
                        derived.addDiag("PassDefinition slots unavailable");
                        continue;
                    };
                    if (slots.hasError) {
                        derived.addDiagFmt("PassDef error: {s}", .{slots.errorMsg.get()});
                    }
                    for (slots.slots.constSlice()) |*slot| {
                        const lnk = sp.findLinkMut(slot.key) orelse {
                            derived.addDiagFmt("Unbound slot '{s}'", .{slot.name.get()});
                            continue;
                        };
                        switch (lnk.payload) {
                            .buf => |*b| {
                                if (rgt.slotDomain(slot.kind) != .buf) {
                                    b.isInvalid = true;
                                    derived.addDiagFmt("Domain mismatch on '{s}'", .{slot.name.get()});
                                    continue;
                                }
                                if (b.resolvedRes) |bid| {
                                    const buf = self.bufDefs.getConstPtrByKeySave(bid) orelse {
                                        b.isInvalid = true;
                                        derived.addDiagFmt("Missing buffer on '{s}'", .{slot.name.get()});
                                        continue;
                                    };
                                    if (!rgt.bufTypeMatchesSlot(buf.typ, slot.kind)) {
                                        b.isInvalid = true;
                                        derived.addDiagFmt("Buffer type '{s}' incompatible with '{s}'", .{ @tagName(buf.typ), slot.name.get() });
                                    } else {
                                        const slotSlang = getSlotSlangType(speData, slot.key);
                                        if (!slangTypesMatch(buf.slangType.get(), slotSlang)) {
                                            b.isInvalid = true;
                                            derived.addDiagFmt("slangType '{s}' != '{s}' on '{s}'", .{ buf.slangType.get(), slotSlang, slot.name.get() });
                                        }
                                    }
                                    if (!b.isInvalid and visited[idx]) {
                                        if (!slot.isWrite and buf.share == .transient and b.resolvedDepPass == null) {
                                            b.isInvalid = true;
                                            derived.addDiagFmt("Transient buffer '{s}' read before write", .{buf.name.get()});
                                        }
                                        usages.append(.{ .passIdx = idx, .res = .{ .buf = bid }, .isWrite = slot.isWrite }) catch {};
                                    }
                                }
                            },
                            .tex => |*t| {
                                if (rgt.slotDomain(slot.kind) != .tex) {
                                    t.isInvalid = true;
                                    derived.addDiagFmt("Domain mismatch on '{s}'", .{slot.name.get()});
                                    continue;
                                }
                                if (t.resolvedRes) |root| {
                                    if (!texRootMatchesSlot(self, root, slot.kind, false)) {
                                        t.isInvalid = true;
                                        derived.addDiagFmt("Texture/swapchain incompatible with '{s}'", .{slot.name.get()});
                                    }
                                    if (!t.isInvalid and visited[idx]) {
                                        if (!slot.isWrite and isTransientTexRoot(self, root) and t.resolvedDepPass == null) {
                                            t.isInvalid = true;
                                            derived.addDiagFmt("Transient texture read before write on '{s}'", .{slot.name.get()});
                                        }
                                        usages.append(.{ .passIdx = idx, .res = texRootToResKey(root), .isWrite = slot.isWrite }) catch {};
                                    }
                                }
                            },
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| {
                        if (tgt.resolvedRes) |root| {
                            if (!texRootMatchesSlot(self, root, .colorAtt, false)) {
                                tgt.isInvalid = true;
                                derived.addDiag("MIX Target requires Color texture or Window Swapchain");
                            } else if (!tgt.isInvalid and visited[idx]) {
                                usages.append(.{ .passIdx = idx, .res = texRootToResKey(root), .isWrite = true }) catch {};
                            }
                        }
                    } else {
                        derived.addDiag("Missing MIX Target (Texture or Swapchain)");
                    }

                    if (cp.layers.len == 0) derived.addDiag("MIX pass has no layers");
                    for (cp.layers.slice(), 0..) |*layer, li| {
                        if (layer.source.resolvedRes) |root| {
                            if (!texRootMatchesSlot(self, root, .texSampled, true)) {
                                layer.source.isInvalid = true;
                                derived.addDiagFmt("MIX Layer {d} requires Color texture", .{li});
                            } else if (!layer.source.isInvalid and visited[idx]) {
                                if (isTransientTexRoot(self, root) and layer.source.resolvedDepPass == null) {
                                    layer.source.isInvalid = true;
                                    derived.addDiagFmt("MIX Layer {d} reads transient texture before write", .{li});
                                }
                                usages.append(.{ .passIdx = idx, .res = texRootToResKey(root), .isWrite = false }) catch {};
                            }
                        }
                    }
                },
            }
        }

        // Timeline-equivalent checks (5.7_Timeline.zig parity): parallel write conflicts & stale-version forks
        const uSlice = usages.constSlice();
        for (uSlice, 0..) |ua, ai| {
            for (uSlice[ai + 1 ..]) |ub| {
                if (ua.passIdx == ub.passIdx) continue;
                if (!ua.res.eql(ub.res)) continue;
                const serialized = anc[ub.passIdx][ua.passIdx] or anc[ua.passIdx][ub.passIdx];
                if (serialized) continue;

                if (ua.isWrite and ub.isWrite) {
                    const da = self.passDerived.getPtrByKey(self.passNodes.getKeyByIndex(ua.passIdx));
                    const db = self.passDerived.getPtrByKey(self.passNodes.getKeyByIndex(ub.passIdx));
                    da.addDiag("Parallel write conflict on shared resource");
                    db.addDiag("Parallel write conflict on shared resource");
                } else if (ua.isWrite != ub.isWrite) {
                    const readerIdx = if (ua.isWrite) ub.passIdx else ua.passIdx;
                    const dr = self.passDerived.getPtrByKey(self.passNodes.getKeyByIndex(readerIdx));
                    dr.addDiag("Stale-version fork: parallel write while reading");
                }
            }
        }

        // Mark passes with diagnostics invalid (invalid ALWAYS overrides dormant)
        for (0..n) |i| {
            const pid = self.passNodes.getKeyByIndex(@intCast(i));
            const d = self.passDerived.getPtrByKey(pid);
            if (d.diags.len > 0) d.status = .invalid;
        }

        // Forward invalid cascade along all passOut edges in topological wiring order
        for (topoOrder.constSlice()) |idx| {
            const pid = self.passNodes.getKeyByIndex(idx);
            const pass = self.passNodes.getConstPtrByIndex(idx);
            const d = self.passDerived.getPtrByKey(pid);
            if (passHasInvalidUpstream(self, pass)) {
                d.status = .invalid;
                if (d.diags.len == 0) d.addDiag("Upstream pass is invalid");
            }
        }

        // G1 reverse active walk from terminal swapchain writers of open render windows
        var bfsQ: [rc.PASS_MAX]u16 = undefined;
        var bfsH: usize = 0;
        var bfsT: usize = 0;

        for (self.windowNodes.getConstItems(), 0..) |*wn, wIdx| {
            if (!wn.open) continue;
            const wid = self.windowNodes.getKeyByIndex(@intCast(wIdx));
            const swRoot: rgt.TexRoot = .{ .swapchain = wid };

            for (0..n) |i| {
                const idx: u16 = @intCast(i);
                const pid = self.passNodes.getKeyByIndex(idx);
                const d = self.passDerived.getPtrByKey(pid);
                if (d.status == .invalid) continue;
                if (!passWritesTexRoot(self.passNodes.getConstPtrByIndex(idx), speData, swRoot)) continue;

                // Terminal if no other non-invalid pass depends on this pass's swapchain output
                var consumed = false;
                for (0..n) |j| {
                    if (j == i) continue;
                    const jPid = self.passNodes.getKeyByIndex(@intCast(j));
                    if (self.passDerived.getConstPtrByKey(jPid).status == .invalid) continue;
                    if (passConsumesDepOnTexRoot(self.passNodes.getConstPtrByIndex(@intCast(j)), pid, swRoot)) {
                        consumed = true;
                        break;
                    }
                }
                if (!consumed and d.status != .active) {
                    d.status = .active;
                    bfsQ[bfsT] = idx;
                    bfsT += 1;
                }
            }
        }

        // Reverse-BFS across true GPU dependencies (resolvedDepPass) so unused relay passes stay dormant
        while (bfsH < bfsT) {
            const cur = bfsQ[bfsH];
            bfsH += 1;
            const pass = self.passNodes.getConstPtrByIndex(cur);
            switch (pass.kind) {
                .shader => |*sp| {
                    for (sp.links.constSlice()) |*lnk| {
                        if (lnk.resolvedDepPass()) |depPid| enqueueActiveDep(self, depPid, &bfsQ, &bfsT);
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| {
                        if (tgt.resolvedDepPass) |depPid| enqueueActiveDep(self, depPid, &bfsQ, &bfsT);
                    }
                    for (cp.layers.constSlice()) |*layer| {
                        if (layer.source.resolvedDepPass) |depPid| enqueueActiveDep(self, depPid, &bfsQ, &bfsT);
                    }
                },
            }
        }

        // Tally pass statuses
        for (self.passDerived.getConstItems()) |*d| {
            switch (d.status) {
                .active => self.activePassCount += 1,
                .dormant => self.dormantPassCount += 1,
                .invalid => self.invalidPassCount += 1,
            }
        }

        // Derive resource, camera, and window node statuses
        deriveResourceStatuses(self);
    }

    // --- Window mirroring (Phase 2 passive mirror of .render windows + Frame-1 PendingWindowSeed handoff) ---

    fn syncWindows(self: *RenderGraphEditorData, windowData: *const WindowData) bool {
        var changed = false;

        // 1. Update existing WindowNodes (flip open = false on close/minimize, keep node & wiring intact)
        for (self.windowNodes.getItems(), 0..) |*wn, idx| {
            const wid = self.windowNodes.getKeyByIndex(@intCast(idx));
            if (windowData.windows.isKeyValid(wid) and windowData.windows.isKeyUsed(wid)) {
                const osWin = windowData.windows.getConstPtrByKey(wid);
                const isOpen = osWin.state != .inactive and osWin.state != .needDelete and osWin.state != .needInactive;
                const w: u32 = @intCast(@max(osWin.extent.width, 0));
                const h: u32 = @intCast(@max(osWin.extent.height, 0));
                if (wn.open != isOpen or wn.width != w or wn.height != h or !std.mem.eql(u8, wn.name.get(), osWin.name.get())) {
                    wn.open = isOpen;
                    wn.width = w;
                    wn.height = h;
                    wn.name.fill(osWin.name.get());
                    changed = true;
                }
            } else if (wn.open) {
                wn.open = false;
                changed = true;
            }
        }

        // 2. Mirror newly created .render windows (exclude .tool windows) and consume PendingWindowSeeds
        for (windowData.windows.getConstItems()) |*osWin| {
            if (!osWin.isRender()) continue;
            if (!self.windowNodes.isKeyValid(osWin.id) or self.windowNodes.isKeyUsed(osWin.id)) continue;
            if (self.windowNodes.isFull()) continue;

            var wn: rgt.WindowNode = .{
                .width = @intCast(@max(osWin.extent.width, 0)),
                .height = @intCast(@max(osWin.extent.height, 0)),
                .open = osWin.state != .inactive and osWin.state != .needDelete and osWin.state != .needInactive,
            };
            wn.name.fill(osWin.name.get());

            var si: usize = self.pendingWindowSeeds.len;
            while (si > 0) {
                si -= 1;
                const seed = &self.pendingWindowSeeds.buffer[si];
                if (std.mem.eql(u8, seed.title.get(), osWin.name.get())) {
                    wn.cameraAreas = seed.cameraAreas;
                    if (self.passNodes.getPtrByKeySave(seed.compositePassId)) |compPass| {
                        if (compPass.kind == .composite) {
                            compPass.kind.composite.target = .{ .source = .{ .root = .{ .swapchain = osWin.id } } };
                        }
                    }
                    self.pendingWindowSeeds.swapRemove(@intCast(si));
                    break;
                }
            }

            self.windowNodes.upsert(osWin.id, wn);
            changed = true;
        }

        return changed;
    }

    pub fn mapConst(data: *const RenderGraphEditorData, comptime kind: NodeKind) switch (kind) {
        .buf => *const @TypeOf(data.bufDefs),
        .tex => *const @TypeOf(data.texDefs),
        .cam => *const @TypeOf(data.cameraNodes),
        .pass => *const @TypeOf(data.passNodes),
        .win => *const @TypeOf(data.windowNodes),
    } {
        return switch (kind) {
            .buf => &data.bufDefs,
            .tex => &data.texDefs,
            .cam => &data.cameraNodes,
            .pass => &data.passNodes,
            .win => &data.windowNodes,
        };
    }

    // --- Queue event handlers ---

    fn setStatus(self: *RenderGraphEditorData, isErr: bool, comptime fmt: []const u8, args: anytype) void {
        self.statusIsErr = isErr;
        var buf: [128]u8 = undefined;
        self.statusMsg.fill(std.fmt.bufPrint(&buf, fmt, args) catch "Status overflow");
    }

    fn isEmptyName(name: []const u8) bool {
        return std.mem.trim(u8, name, " \t\r\n").len == 0;
    }

    fn isDuplicateName(data: *const RenderGraphEditorData, comptime kind: NodeKind, name: []const u8, ignoreRaw: ?u32) bool {
        const m = mapConst(data, kind);
        for (m.getConstItems(), 0..) |*item, idx| {
            const raw: u32 = m.getKeyByIndex(@intCast(idx)).val();
            if (ignoreRaw != null and raw == ignoreRaw.?) continue;
            if (std.mem.eql(u8, item.name.get(), name)) return true;
        }
        return false;
    }

    fn makeCameraBufName(camName: []const u8) rgt.NameStr {
        var buf: [rgt.NAME_CAP + 4]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "{s}UB", .{camName}) catch camName;
        var out: rgt.NameStr = .{};
        out.fill(s);
        return out;
    }

    fn makeCameraBufDef(bufName: rgt.NameStr) rgt.BufferDef {
        var st: rgt.SlangTypeStr = .{};
        st.fill("CameraData");
        return .{
            .name = bufName,
            .origin = .camera,
            .share = .persistent,
            .mem = .Gpu,
            .typ = .Uniform,
            .slangType = st,
            .elementSize = rc.CAMERA_UB.elementSize,
            .len = 1,
            .update = .Often,
            .resize = .Fit,
        };
    }

    fn applyCreateBuf(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: BufVirtualId, itemIn: rgt.BufferDef) void {
        var item = itemIn;
        item.origin = .graph;
        const name = item.name.get();
        if (self.bufDefs.isFull() or self.bufDefs.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .buf, name, null)) {
            idAlloc.bufVirtualPool.deferFree(id);
            return setStatus(self, true, "Create buffer rejected ('{s}')", .{name});
        }
        self.bufDefs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created buffer '{s}'", .{name});
    }

    fn applyUpdateBuf(self: *RenderGraphEditorData, id: BufVirtualId, itemIn: rgt.BufferDef) void {
        const existing = self.bufDefs.getConstPtrByKeySave(id) orelse return;
        if (existing.origin != .graph) return setStatus(self, true, "Rejected: external/camera buffer is immutable", .{});
        var item = itemIn;
        item.origin = .graph;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty buffer name", .{});
        if (isDuplicateName(self, .buf, name, id.val())) return setStatus(self, true, "Rejected: duplicate buffer '{s}'", .{name});
        self.bufDefs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Updated buffer '{s}'", .{name});
    }

    fn applyDeleteBuf(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: BufVirtualId) void {
        const existing = self.bufDefs.getConstPtrByKeySave(id) orelse return;
        if (existing.origin != .graph) return setStatus(self, true, "Rejected: cannot delete external/camera buffer", .{});
        const nameCopy = existing.name;
        self.bufDefs.remove(id);
        idAlloc.bufVirtualPool.deferFree(id);
        self.updateCounter += 1;
        setStatus(self, false, "Deleted buffer '{s}'", .{nameCopy.get()});
    }

    fn applyCreateTex(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: TexVirtualId, itemIn: rgt.TextureDef) void {
        var item = itemIn;
        item.origin = .graph;
        const name = item.name.get();
        if (self.texDefs.isFull() or self.texDefs.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .tex, name, null)) {
            idAlloc.texVirtualPool.deferFree(id);
            return setStatus(self, true, "Create texture rejected ('{s}')", .{name});
        }
        self.texDefs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created texture '{s}'", .{name});
    }

    fn applyUpdateTex(self: *RenderGraphEditorData, id: TexVirtualId, itemIn: rgt.TextureDef) void {
        const existing = self.texDefs.getConstPtrByKeySave(id) orelse return;
        if (existing.origin != .graph) return setStatus(self, true, "Rejected: external texture is immutable", .{});
        var item = itemIn;
        item.origin = .graph;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty texture name", .{});
        if (isDuplicateName(self, .tex, name, id.val())) return setStatus(self, true, "Rejected: duplicate texture '{s}'", .{name});
        self.texDefs.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Updated texture '{s}'", .{name});
    }

    fn applyDeleteTex(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: TexVirtualId) void {
        const existing = self.texDefs.getConstPtrByKeySave(id) orelse return;
        if (existing.origin != .graph) return setStatus(self, true, "Rejected: cannot delete external texture", .{});
        const nameCopy = existing.name;
        self.texDefs.remove(id);
        idAlloc.texVirtualPool.deferFree(id);
        self.updateCounter += 1;
        setStatus(self, false, "Deleted texture '{s}'", .{nameCopy.get()});
    }

    fn applyCreateCamera(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: CameraId, item: rgt.CameraNode) void {
        const name = item.name.get();
        if (self.cameraNodes.isFull() or self.cameraNodes.isKeyUsed(id) or
            self.bufDefs.isFull() or self.bufDefs.isKeyUsed(item.bufId) or
            isEmptyName(name) or isDuplicateName(self, .cam, name, null))
        {
            idAlloc.cameraPool.deferFree(id);
            idAlloc.bufVirtualPool.deferFree(item.bufId);
            return setStatus(self, true, "Create camera rejected ('{s}')", .{name});
        }
        self.bufDefs.upsert(item.bufId, makeCameraBufDef(makeCameraBufName(name)));
        self.cameraNodes.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created camera '{s}'", .{name});
    }

    fn applyUpdateCamera(self: *RenderGraphEditorData, id: CameraId, itemIn: rgt.CameraNode) void {
        const existing = self.cameraNodes.getConstPtrByKeySave(id) orelse return;
        var item = itemIn;
        item.bufId = existing.bufId; // preserve backing buffer binding
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty camera name", .{});
        if (isDuplicateName(self, .cam, name, id.val())) return setStatus(self, true, "Rejected: duplicate camera '{s}'", .{name});
        self.cameraNodes.upsert(id, item);
        if (self.bufDefs.getPtrByKeySave(item.bufId)) |b| b.name = makeCameraBufName(name);
        self.updateCounter += 1;
        setStatus(self, false, "Updated camera '{s}'", .{name});
    }

    fn applyDeleteCamera(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: CameraId) void {
        const existing = self.cameraNodes.getConstPtrByKeySave(id) orelse return;
        const nameCopy = existing.name;
        const bufId = existing.bufId;
        self.cameraNodes.remove(id);
        if (self.bufDefs.isKeyUsed(bufId)) self.bufDefs.remove(bufId);
        idAlloc.cameraPool.deferFree(id);
        idAlloc.bufVirtualPool.deferFree(bufId);
        self.updateCounter += 1;
        setStatus(self, false, "Deleted camera '{s}'", .{nameCopy.get()});
    }

    fn applyCreatePass(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: PassId, item: rgt.PassNode) void {
        const name = item.name.get();
        if (self.passNodes.isFull() or self.passNodes.isKeyUsed(id) or isEmptyName(name) or isDuplicateName(self, .pass, name, null)) {
            idAlloc.passNodePool.deferFree(id);
            return setStatus(self, true, "Create pass rejected ('{s}')", .{name});
        }
        self.passNodes.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Created pass '{s}'", .{name});
    }

    fn applyUpdatePass(self: *RenderGraphEditorData, id: PassId, item: rgt.PassNode) void {
        if (!self.passNodes.isKeyUsed(id)) return;
        const name = item.name.get();
        if (isEmptyName(name)) return setStatus(self, true, "Rejected: empty pass name", .{});
        if (isDuplicateName(self, .pass, name, id.val())) return setStatus(self, true, "Rejected: duplicate pass '{s}'", .{name});
        self.passNodes.upsert(id, item);
        self.updateCounter += 1;
        setStatus(self, false, "Updated pass '{s}'", .{name});
    }

    fn applyDeletePass(self: *RenderGraphEditorData, idAlloc: *IdAllocator, id: PassId) void {
        const existing = self.passNodes.getConstPtrByKeySave(id) orelse return;
        const nameCopy = existing.name;
        self.passNodes.remove(id);
        idAlloc.passNodePool.deferFree(id);
        self.updateCounter += 1;
        setStatus(self, false, "Deleted pass '{s}'", .{nameCopy.get()});
    }

    fn applyUpdateWindow(self: *RenderGraphEditorData, id: WindowId, itemIn: rgt.WindowNode) void {
        if (!self.windowNodes.isKeyValid(id)) return;
        const existing = self.windowNodes.getPtrByKeySave(id) orelse return;
        // Phase 2: OS mirror owns name/width/height/open; editor owns cameraAreas
        existing.cameraAreas = itemIn.cameraAreas;
        self.updateCounter += 1;
        setStatus(self, false, "Updated window areas on '{s}'", .{existing.name.get()});
    }

    fn applyStripInvalidLinks(self: *RenderGraphEditorData, passId: PassId) void {
        const pass = self.passNodes.getPtrByKeySave(passId) orelse return;
        var stripped: u32 = 0;
        switch (pass.kind) {
            .shader => |*sp| {
                var i: usize = sp.links.len;
                while (i > 0) {
                    i -= 1;
                    if (sp.links.buffer[i].isInvalid()) {
                        sp.links.removeInOrder(@intCast(i));
                        stripped += 1;
                    }
                }
            },
            .composite => |*cp| {
                if (cp.target) |*tgt| {
                    if (tgt.isInvalid) {
                        cp.target = null;
                        stripped += 1;
                    }
                }
                var i: usize = cp.layers.len;
                while (i > 0) {
                    i -= 1;
                    if (cp.layers.buffer[i].source.isInvalid) {
                        cp.layers.removeInOrder(@intCast(i));
                        stripped += 1;
                    }
                }
            },
        }
        if (stripped > 0) {
            self.updateCounter += 1;
            setStatus(self, false, "Stripped {d} invalid link(s) on '{s}'", .{ stripped, pass.name.get() });
        }
    }

    // --- Seed helpers ---

    const SeededCam = struct { camId: CameraId, bufId: BufVirtualId };

    fn seedCamera(
        self: *RenderGraphEditorData,
        idAlloc: *IdAllocator,
        name: []const u8,
        bufName: []const u8,
        pos: [3]f32,
        yaw: f32,
        pitch: f32,
        fov: f32,
        near: f32,
        far: f32,
    ) !SeededCam {
        const camId = try idAlloc.cameraPool.reserve();
        const bufId = try idAlloc.bufVirtualPool.reserve();
        self.bufDefs.upsert(bufId, makeCameraBufDef(try rgt.NameStr.string(bufName)));
        self.cameraNodes.upsert(camId, .{
            .name = try .string(name),
            .bufId = bufId,
            .initPos = pos,
            .initYaw = yaw,
            .initPitch = pitch,
            .fov = fov,
            .near = near,
            .far = far,
            .aspectRatio = 16.0 / 9.0,
        });
        self.updateCounter += 1;
        return .{ .camId = camId, .bufId = bufId };
    }

    fn seedBuf(self: *RenderGraphEditorData, idAlloc: *IdAllocator, def: rgt.BufferDef) !BufVirtualId {
        const id = try idAlloc.bufVirtualPool.reserve();
        self.bufDefs.upsert(id, def);
        self.updateCounter += 1;
        return id;
    }

    fn seedTex(self: *RenderGraphEditorData, idAlloc: *IdAllocator, def: rgt.TextureDef) !TexVirtualId {
        const id = try idAlloc.texVirtualPool.reserve();
        self.texDefs.upsert(id, def);
        self.updateCounter += 1;
        return id;
    }

    fn seedTransientTex(self: *RenderGraphEditorData, idAlloc: *IdAllocator, name: []const u8, format: spt.TexFormat) !TexVirtualId {
        return seedTex(self, idAlloc, .{
            .name = try .string(name),
            .origin = .graph,
            .share = .transient,
            .mem = .Gpu,
            .format = format,
            .width = 16,
            .height = 9,
            .depth = 1,
            .fitPass = true,
            .update = .Rarely,
            .resize = .Block,
        });
    }

    fn seedPass(self: *RenderGraphEditorData, idAlloc: *IdAllocator, node: rgt.PassNode) !PassId {
        const id = try idAlloc.passNodePool.reserve();
        self.passNodes.upsert(id, node);
        self.updateCounter += 1;
        return id;
    }

    fn findSlotKey(speData: *const spe.ShaderPassEditorData, passDefId: PassDefId, slotName: []const u8) !spe.PassSlotKey {
        const slots = speData.cachedSlots.getConstPtrByKeySave(passDefId) orelse return error.MissingCachedPassSlots;
        for (slots.slots.constSlice()) |*s| {
            if (std.mem.eql(u8, s.name.get(), slotName)) return s.key;
        }
        return error.SeedSlotNotFound;
    }

    fn bindBufRoot(sp: *rgt.ShaderPassNode, speData: *const spe.ShaderPassEditorData, defId: PassDefId, slotName: []const u8, bufId: BufVirtualId) !void {
        const sk = try findSlotKey(speData, defId, slotName);
        try sp.links.append(.{ .targetSlot = sk, .payload = .{ .buf = .{ .source = .{ .root = bufId } } } });
    }

    fn bindBufPassOut(sp: *rgt.ShaderPassNode, speData: *const spe.ShaderPassEditorData, defId: PassDefId, slotName: []const u8, upPass: PassId, upSlot: spe.PassSlotKey) !void {
        const sk = try findSlotKey(speData, defId, slotName);
        try sp.links.append(.{ .targetSlot = sk, .payload = .{ .buf = .{ .source = .{ .passOut = .{ .passId = upPass, .slot = .{ .shaderSlot = upSlot } } } } } });
    }

    fn bindTexRoot(sp: *rgt.ShaderPassNode, speData: *const spe.ShaderPassEditorData, defId: PassDefId, slotName: []const u8, root: rgt.TexRoot) !void {
        const sk = try findSlotKey(speData, defId, slotName);
        try sp.links.append(.{ .targetSlot = sk, .payload = .{ .tex = .{ .source = .{ .root = root } } } });
    }

    fn bindTexPassOut(sp: *rgt.ShaderPassNode, speData: *const spe.ShaderPassEditorData, defId: PassDefId, slotName: []const u8, upPass: PassId, upSlot: spe.PassSlotKey) !void {
        const sk = try findSlotKey(speData, defId, slotName);
        try sp.links.append(.{ .targetSlot = sk, .payload = .{ .tex = .{ .source = .{ .passOut = .{ .passId = upPass, .slot = .{ .shaderSlot = upSlot } } } } } });
    }

    // --- Internal validation & graph resolution helpers ---

    fn findPassSlot(slots: *const spe.PassDefinitionSlots, key: spe.PassSlotKey) ?*const spe.PassSlot {
        for (slots.slots.constSlice()) |*s| {
            if (s.key.eql(key)) return s;
        }
        return null;
    }

    fn isValidPassOut(
        self: *const RenderGraphEditorData,
        speData: *const spe.ShaderPassEditorData,
        selfPassId: PassId,
        ref: rgt.PassOutRef,
        expectedDomain: rgt.SlotDomain,
    ) bool {
        if (ref.passId == selfPassId) return false;
        const up = self.passNodes.getConstPtrByKeySave(ref.passId) orelse return false;
        return switch (up.kind) {
            .shader => |*sp| blk: {
                const sk = switch (ref.slot) {
                    .shaderSlot => |k| k,
                    .compositeTarget => break :blk false,
                };
                const defId = sp.passDefId orelse break :blk false;
                const slots = speData.cachedSlots.getConstPtrByKeySave(defId) orelse break :blk false;
                const slot = findPassSlot(slots, sk) orelse break :blk false;
                break :blk rgt.slotDomain(slot.kind) == expectedDomain;
            },
            .composite => ref.slot == .compositeTarget and expectedDomain == .tex,
        };
    }

    fn isValidBufSource(self: *const RenderGraphEditorData, speData: *const spe.ShaderPassEditorData, selfPassId: PassId, src: rgt.BufSource) bool {
        return switch (src) {
            .root => |bid| self.bufDefs.isKeyUsed(bid),
            .passOut => |ref| isValidPassOut(self, speData, selfPassId, ref, .buf),
        };
    }

    fn isValidTexSource(self: *const RenderGraphEditorData, speData: *const spe.ShaderPassEditorData, selfPassId: PassId, src: rgt.TexSource) bool {
        return switch (src) {
            .root => |root| switch (root) {
                .tex => |tid| self.texDefs.isKeyUsed(tid),
                .swapchain => |wid| self.windowNodes.isKeyValid(wid) and self.windowNodes.isKeyUsed(wid),
            },
            .passOut => |ref| isValidPassOut(self, speData, selfPassId, ref, .tex),
        };
    }

    fn resetPassLinks(pass: *rgt.PassNode) void {
        switch (pass.kind) {
            .shader => |*sp| {
                for (sp.links.slice()) |*lnk| {
                    switch (lnk.payload) {
                        .buf => |*b| {
                            b.resolvedRes = null;
                            b.resolvedDepPass = null;
                            b.isRelay = false;
                            b.isInvalid = false;
                        },
                        .tex => |*t| {
                            t.resolvedRes = null;
                            t.resolvedDepPass = null;
                            t.isRelay = false;
                            t.isInvalid = false;
                        },
                    }
                }
            },
            .composite => |*cp| {
                if (cp.target) |*tgt| {
                    tgt.resolvedRes = null;
                    tgt.resolvedDepPass = null;
                    tgt.isRelay = false;
                    tgt.isInvalid = false;
                }
                for (cp.layers.slice()) |*layer| {
                    layer.source.resolvedRes = null;
                    layer.source.resolvedDepPass = null;
                    layer.source.isRelay = false;
                    layer.source.isInvalid = false;
                }
            },
        }
    }

    fn addUniqueEdge(adj: *[rc.PASS_MAX]FixedList(u16, rc.PASS_MAX), inDeg: *[rc.PASS_MAX]u16, src: u16, dst: u16) void {
        for (adj[src].constSlice()) |existing| {
            if (existing == dst) return;
        }
        adj[src].appendAssumeCapacity(dst);
        inDeg[dst] += 1;
    }

    const UpstreamShaderLink = struct {
        link: *const rgt.PassLink,
        isWrite: bool,
    };

    fn lookupUpstreamShaderLink(
        sp: *const rgt.ShaderPassNode,
        speData: *const spe.ShaderPassEditorData,
        slot: rgt.GraphSlotKey,
        derived: *rgt.PassDerived,
    ) ?UpstreamShaderLink {
        const upSk = switch (slot) {
            .shaderSlot => |sk| sk,
            .compositeTarget => {
                derived.addDiag("Invalid passOut slot kind");
                return null;
            },
        };
        const upDefId = sp.passDefId orelse {
            derived.addDiag("Upstream pass missing PassDefinition");
            return null;
        };
        const upSlots = speData.cachedSlots.getConstPtrByKeySave(upDefId) orelse {
            derived.addDiag("Upstream pass slots unavailable");
            return null;
        };
        const upSlot = findPassSlot(upSlots, upSk) orelse {
            derived.addDiag("Upstream slot missing");
            return null;
        };
        const upLink = sp.findLink(upSk) orelse {
            derived.addDiag("Unrooted chain: upstream slot unbound");
            return null;
        };
        return .{ .link = upLink, .isWrite = upSlot.isWrite };
    }

    fn resolveBufLink(
        self: *const RenderGraphEditorData,
        speData: *const spe.ShaderPassEditorData,
        b: *rgt.BufLink,
        targetIsWrite: bool,
        derived: *rgt.PassDerived,
    ) void {
        switch (b.source) {
            .root => |bid| {
                if (!self.bufDefs.isKeyUsed(bid)) {
                    b.isInvalid = true;
                    derived.addDiag("Missing root buffer");
                    return;
                }
                b.resolvedRes = bid;
                b.resolvedDepPass = null;
                b.isRelay = false;
            },
            .passOut => |ref| {
                const upPass = self.passNodes.getConstPtrByKeySave(ref.passId) orelse {
                    b.isInvalid = true;
                    derived.addDiag("Missing upstream pass");
                    return;
                };
                const upShader = switch (upPass.kind) {
                    .shader => |*sp| sp,
                    .composite => {
                        b.isInvalid = true;
                        derived.addDiag("Composite pass has no buffer outputs");
                        return;
                    },
                };
                const up = lookupUpstreamShaderLink(upShader, speData, ref.slot, derived) orelse {
                    b.isInvalid = true;
                    return;
                };
                if (up.link.payload != .buf or up.link.payload.buf.resolvedRes == null) {
                    b.isInvalid = true;
                    derived.addDiag("Unrooted chain: upstream buffer unresolved");
                    return;
                }
                b.resolvedRes = up.link.payload.buf.resolvedRes;
                if (up.isWrite or targetIsWrite) {
                    b.isRelay = false;
                    b.resolvedDepPass = ref.passId;
                } else {
                    b.isRelay = true;
                    b.resolvedDepPass = up.link.payload.buf.resolvedDepPass;
                }
            },
        }
    }

    fn resolveTexLink(
        self: *const RenderGraphEditorData,
        speData: *const spe.ShaderPassEditorData,
        t: *rgt.TexLink,
        targetIsWrite: bool,
        derived: *rgt.PassDerived,
    ) void {
        switch (t.source) {
            .root => |root| {
                const ok = switch (root) {
                    .tex => |tid| self.texDefs.isKeyUsed(tid),
                    .swapchain => |wid| self.windowNodes.isKeyValid(wid) and self.windowNodes.isKeyUsed(wid),
                };
                if (!ok) {
                    t.isInvalid = true;
                    derived.addDiag("Missing root texture or window");
                    return;
                }
                t.resolvedRes = root;
                t.resolvedDepPass = null;
                t.isRelay = false;
            },
            .passOut => |ref| {
                const upPass = self.passNodes.getConstPtrByKeySave(ref.passId) orelse {
                    t.isInvalid = true;
                    derived.addDiag("Missing upstream pass");
                    return;
                };
                switch (upPass.kind) {
                    .composite => |*cp| {
                        if (ref.slot != .compositeTarget) {
                            t.isInvalid = true;
                            derived.addDiag("Invalid composite output slot");
                            return;
                        }
                        const upTgt = cp.target orelse {
                            t.isInvalid = true;
                            derived.addDiag("Unrooted chain: upstream MIX target unbound");
                            return;
                        };
                        if (upTgt.resolvedRes == null) {
                            t.isInvalid = true;
                            derived.addDiag("Unrooted chain: upstream MIX target unresolved");
                            return;
                        }
                        t.resolvedRes = upTgt.resolvedRes;
                        t.isRelay = false;
                        t.resolvedDepPass = ref.passId;
                    },
                    .shader => |*sp| {
                        const up = lookupUpstreamShaderLink(sp, speData, ref.slot, derived) orelse {
                            t.isInvalid = true;
                            return;
                        };
                        if (up.link.payload != .tex or up.link.payload.tex.resolvedRes == null) {
                            t.isInvalid = true;
                            derived.addDiag("Unrooted chain: upstream texture unresolved");
                            return;
                        }
                        t.resolvedRes = up.link.payload.tex.resolvedRes;
                        if (up.isWrite or targetIsWrite) {
                            t.isRelay = false;
                            t.resolvedDepPass = ref.passId;
                        } else {
                            t.isRelay = true;
                            t.resolvedDepPass = up.link.payload.tex.resolvedDepPass;
                        }
                    },
                }
            },
        }
    }

    fn accumulateDep(
        self: *const RenderGraphEditorData,
        dstIdx: u16,
        depPid: PassId,
        maxDepth: *u16,
        anc: *[rc.PASS_MAX][rc.PASS_MAX]bool,
    ) void {
        const depIdx: u16 = @intCast(self.passNodes.getIndexByKeySave(depPid) orelse return);
        const depDepth = self.passDerived.getConstPtrByKey(depPid).depth orelse return;
        maxDepth.* = @max(maxDepth.*, depDepth + 1);
        anc[dstIdx][depIdx] = true;
        const n: usize = self.passNodes.getLen();
        for (0..n) |k| {
            if (anc[depIdx][k]) anc[dstIdx][k] = true;
        }
    }

    fn isTransientTexRoot(self: *const RenderGraphEditorData, root: rgt.TexRoot) bool {
        return switch (root) {
            .swapchain => false,
            .tex => |tid| blk: {
                const tex = self.texDefs.getConstPtrByKeySave(tid) orelse break :blk false;
                break :blk tex.share == .transient;
            },
        };
    }

    fn texRootToResKey(root: rgt.TexRoot) rgt.ResKey {
        return switch (root) {
            .tex => |tid| .{ .tex = tid },
            .swapchain => |wid| .{ .swapchain = wid },
        };
    }

    fn passHasInvalidUpstream(self: *const RenderGraphEditorData, pass: *const rgt.PassNode) bool {
        switch (pass.kind) {
            .shader => |*sp| {
                for (sp.links.constSlice()) |*lnk| {
                    if (lnk.passOutRef()) |ref| {
                        if (self.passDerived.getConstPtrByKeySave(ref.passId)) |ud| {
                            if (ud.status == .invalid) return true;
                        }
                    }
                }
            },
            .composite => |*cp| {
                if (cp.target) |*tgt| {
                    if (tgt.source == .passOut) {
                        if (self.passDerived.getConstPtrByKeySave(tgt.source.passOut.passId)) |ud| {
                            if (ud.status == .invalid) return true;
                        }
                    }
                }
                for (cp.layers.constSlice()) |*layer| {
                    if (layer.source.source == .passOut) {
                        if (self.passDerived.getConstPtrByKeySave(layer.source.source.passOut.passId)) |ud| {
                            if (ud.status == .invalid) return true;
                        }
                    }
                }
            },
        }
        return false;
    }

    fn passWritesTexRoot(pass: *const rgt.PassNode, speData: *const spe.ShaderPassEditorData, target: rgt.TexRoot) bool {
        switch (pass.kind) {
            .composite => |*cp| {
                const tgt = cp.target orelse return false;
                const res = tgt.resolvedRes orelse return false;
                return !tgt.isInvalid and res.eql(target);
            },
            .shader => |*sp| {
                const defId = sp.passDefId orelse return false;
                const slots = speData.cachedSlots.getConstPtrByKeySave(defId) orelse return false;
                for (sp.links.constSlice()) |*lnk| {
                    if (lnk.payload != .tex) continue;
                    const t = &lnk.payload.tex;
                    if (t.isInvalid) continue;
                    const res = t.resolvedRes orelse continue;
                    if (!res.eql(target)) continue;
                    const slot = findPassSlot(slots, lnk.targetSlot) orelse continue;
                    if (slot.isWrite) return true;
                }
                return false;
            },
        }
    }

    fn passConsumesDepOnTexRoot(pass: *const rgt.PassNode, depPid: PassId, target: rgt.TexRoot) bool {
        switch (pass.kind) {
            .composite => |*cp| {
                if (cp.target) |*tgt| {
                    if (tgt.resolvedDepPass == depPid and tgt.resolvedRes != null and tgt.resolvedRes.?.eql(target)) return true;
                }
            },
            .shader => |*sp| {
                for (sp.links.constSlice()) |*lnk| {
                    if (lnk.payload != .tex) continue;
                    const t = &lnk.payload.tex;
                    if (t.resolvedDepPass == depPid and t.resolvedRes != null and t.resolvedRes.?.eql(target)) return true;
                }
            },
        }
        return false;
    }

    fn enqueueActiveDep(self: *RenderGraphEditorData, depPid: PassId, bfsQ: *[rc.PASS_MAX]u16, bfsT: *usize) void {
        const depIdx: u16 = @intCast(self.passNodes.getIndexByKeySave(depPid) orelse return);
        const d = self.passDerived.getPtrByKey(depPid);
        if (d.status == .invalid or d.status == .active) return;
        d.status = .active;
        bfsQ[bfsT.*] = depIdx;
        bfsT.* += 1;
    }

    fn deriveResourceStatuses(self: *RenderGraphEditorData) void {
        // Buffers
        for (0..self.bufDefs.getLen()) |bi| {
            const bid = self.bufDefs.getKeyByIndex(@intCast(bi));
            var anyAct = false;
            var anyInv = false;
            for (self.passNodes.getConstItems(), 0..) |*pass, pi| {
                if (pass.kind != .shader) continue;
                const pst = self.passDerived.getConstPtrByKey(self.passNodes.getKeyByIndex(@intCast(pi))).status;
                for (pass.kind.shader.links.constSlice()) |*lnk| {
                    if (lnk.payload == .buf and lnk.payload.buf.resolvedRes == bid) {
                        if (pst == .active) anyAct = true else if (pst == .invalid) anyInv = true;
                    }
                }
            }
            self.bufStatus.upsert(bid, if (anyAct) .active else if (anyInv) .invalid else .dormant);
        }

        // Cameras mirror their backing buffer status
        for (self.cameraNodes.getConstItems(), 0..) |*cam, ci| {
            const cid = self.cameraNodes.getKeyByIndex(@intCast(ci));
            const st = self.bufStatus.getByKeySave(cam.bufId) orelse .dormant;
            self.camStatus.upsert(cid, st);
        }

        // Textures
        for (0..self.texDefs.getLen()) |ti| {
            const tid = self.texDefs.getKeyByIndex(@intCast(ti));
            const target: rgt.TexRoot = .{ .tex = tid };
            var anyAct = false;
            var anyInv = false;
            for (self.passNodes.getConstItems(), 0..) |*pass, pi| {
                const pst = self.passDerived.getConstPtrByKey(self.passNodes.getKeyByIndex(@intCast(pi))).status;
                if (passRefsTexRoot(pass, target)) {
                    if (pst == .active) anyAct = true else if (pst == .invalid) anyInv = true;
                }
            }
            self.texStatus.upsert(tid, if (anyAct) .active else if (anyInv) .invalid else .dormant);
        }

        // Windows
        for (self.windowNodes.getConstItems(), 0..) |*wn, wi| {
            const wid = self.windowNodes.getKeyByIndex(@intCast(wi));
            if (!wn.open) {
                self.winStatus.upsert(wid, .dormant);
                continue;
            }
            const target: rgt.TexRoot = .{ .swapchain = wid };
            var anyAct = false;
            var anyInv = false;
            for (self.passNodes.getConstItems(), 0..) |*pass, pi| {
                const pst = self.passDerived.getConstPtrByKey(self.passNodes.getKeyByIndex(@intCast(pi))).status;
                if (passRefsTexRoot(pass, target)) {
                    if (pst == .active) anyAct = true else if (pst == .invalid) anyInv = true;
                }
            }
            self.winStatus.upsert(wid, if (anyInv) .invalid else if (anyAct) .active else .dormant);
        }
    }

    fn passRefsTexRoot(pass: *const rgt.PassNode, target: rgt.TexRoot) bool {
        switch (pass.kind) {
            .shader => |*sp| {
                for (sp.links.constSlice()) |*lnk| {
                    if (lnk.payload == .tex and lnk.payload.tex.resolvedRes != null and lnk.payload.tex.resolvedRes.?.eql(target)) return true;
                }
            },
            .composite => |*cp| {
                if (cp.target) |*tgt| {
                    if (tgt.resolvedRes != null and tgt.resolvedRes.?.eql(target)) return true;
                }
                for (cp.layers.constSlice()) |*layer| {
                    if (layer.source.resolvedRes != null and layer.source.resolvedRes.?.eql(target)) return true;
                }
            },
        }
        return false;
    }
};
