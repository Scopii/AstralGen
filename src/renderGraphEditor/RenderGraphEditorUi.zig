const RenderGraphQueue = @import("RenderGraphQueue.zig").RenderGraphQueue;
const rge = @import("RenderGraphEditor.zig");
const rgt = @import("RenderGraphTypes.zig");
const spe = @import("../shaderPassEditor/ShaderPassEditor.zig");
const WindowQueue = @import("../window/WindowQueue.zig").WindowQueue;
const WindowData = @import("../window/WindowData.zig").WindowData;
const InputData = @import("../input/InputData.zig").InputData;
const IdAllocator = @import("../core/IdAllocator.zig").IdAllocator;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const UiKit = @import("../ui/UiKit.zig");
const rc = @import("../.configs/renderConfig.zig");
const ic = @import("../.configs/idConfig.zig");
const zgui = @import("zgui");
const std = @import("std");

const Data = rge.RenderGraphEditorData;
const Sys = rge.RenderGraphEditorSys;
const NodeKind = rge.NodeKind;
const C = UiKit.C;

const MAX_KEY = @max(
    ic.BufVirtualId.MAX,
    @max(ic.TexVirtualId.MAX, @max(ic.PassId.MAX, @max(ic.CameraId.MAX, ic.WindowId.MAX))),
);

const MAX_VISIBLE_NODES = rc.BUF_MAX + rc.TEX_MAX + rc.CAMERA_MAX + rc.PASS_MAX + rc.MAX_WINDOWS;
const MAX_FRAME_SOCKETS = 512;
const MAX_FRAME_WIRES = 256;

// Locked v2.1 Studio Data & Stage Palette (5 coherent data hues, yellow reserved for PIN)
const C_UB = UiKit.rgb(0x22D3EE); // UniformBuf / CameraData (Cyan, unified with CAM)
const C_SB = UiKit.rgb(0xA78BFA); // Storage / Indirect / Vertex / Index Buffer (Purple)
const C_TEX = UiKit.rgb(0xF9A8D4); // Color Texture / MIX Layers (Pink)
const C_DEPTH = UiKit.rgb(0xCBD5E1); // Depth / Stencil Texture (Ice Silver)
const C_WIN = UiKit.rgb(0x4ADE80); // Window / Swapchain (Green)
const C_COMP = UiKit.rgb(0x2DD4BF); // Compute Pass (Teal, pill COMP)
const C_MESH = UiKit.rgb(0xFB923C); // Mesh Pass (Orange, pill MESH)
const C_TASK = UiKit.rgb(0xE879F9); // Task+Mesh Pass (Orchid, pill T+M)
const C_VERT = UiKit.rgb(0xA5B4FC); // Vertex Pass (Periwinkle, pill VTX)
const C_MIX = UiKit.rgb(0x60A5FA); // Composite Pass (Blue, pill MIX)
const C_DORMANT = UiKit.rgb(0x64748B); // Closed / Idle Dormant (Cool Slate, never red)
const C_DOT_BG = UiKit.rgb(0x1E2430); // Subtle Canvas Dot Grid

pub const CanvasBg = enum(u8) { Dots, Flat, Grid };

pub const View = struct {
    bg: CanvasBg = .Dots,
    nodeDetails: bool = true,
    slotBindings: bool = false,
    chainOnly: bool = false,
    colorDim: bool = true,
    counts: bool = true,
    wirePct: f32 = 30.0,
    nonChainPct: f32 = 42.0,
    saturationPct: f32 = 100.0,
};

pub const NodeRef = union(NodeKind) {
    buf: ic.BufVirtualId,
    tex: ic.TexVirtualId,
    cam: ic.CameraId,
    pass: ic.PassId,
    win: ic.WindowId,

    pub fn kindIdx(self: NodeRef) usize {
        return @intFromEnum(std.meta.activeTag(self));
    }

    pub fn raw(self: NodeRef) u32 {
        return switch (self) {
            inline else => |id| id.val(),
        };
    }

    pub fn eql(a: NodeRef, b: NodeRef) bool {
        return a.kindIdx() == b.kindIdx() and a.raw() == b.raw();
    }
};

const PortKind = union(enum) {
    resOut: NodeRef,
    passIn: struct { passId: ic.PassId, slot: spe.PassSlotKey },
    passOut: struct { passId: ic.PassId, slot: rgt.GraphSlotKey },
    compTargetIn: ic.PassId,
    compLayerIn: struct { passId: ic.PassId, layerIdx: u8 },
    compAddLayer: ic.PassId,
    foldIn: ic.PassId,
    foldOut: ic.PassId,

    fn isOutput(self: PortKind) bool {
        return self == .resOut or self == .passOut;
    }

    fn isInput(self: PortKind) bool {
        return self == .passIn or self == .compTargetIn or self == .compLayerIn or self == .compAddLayer;
    }

    fn eql(a: PortKind, b: PortKind) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .resOut => |r| r.eql(b.resOut),
            .passIn => |p| p.passId == b.passIn.passId and p.slot.eql(b.passIn.slot),
            .passOut => |p| p.passId == b.passOut.passId and p.slot.eql(b.passOut.slot),
            .compTargetIn => |pid| pid == b.compTargetIn,
            .compLayerIn => |l| l.passId == b.compLayerIn.passId and l.layerIdx == b.compLayerIn.layerIdx,
            .compAddLayer => |pid| pid == b.compAddLayer,
            .foldIn => |pid| pid == b.foldIn,
            .foldOut => |pid| pid == b.foldOut,
        };
    }
};

const WireDrag = struct {
    from: PortKind,
    domain: rgt.SlotDomain,
    color: [4]f32,
};

pub const RenderGraphEditorUiData = struct {
    view: View = .{},
    pan: [2]f32 = .{ 24.0, 24.0 },
    zoom: f32 = 0.80,
    inspectorW: f32 = 300.0,

    nodePos: [5][MAX_KEY][2]f32 = @splat(@splat(.{ 0.0, 0.0 })),
    hasPos: [5][MAX_KEY]bool = @splat(@splat(false)),
    folded: [5][MAX_KEY]bool = @splat(@splat(false)),
    layoutInitialized: bool = false,
    pendingFit: bool = true,
    nextWinIdx: u32 = 1,

    selected: ?NodeRef = null,
    pinned: ?NodeRef = null,
    hovered: ?NodeRef = null,

    dragNode: ?NodeRef = null,
    dragNodeOrig: [2]f32 = .{ 0.0, 0.0 },
    dragStartMouse: [2]f32 = .{ 0.0, 0.0 },
    dragPan: bool = false,
    dragPanBtn: zgui.MouseButton = .left,
    dragPanOrig: [2]f32 = .{ 0.0, 0.0 },
    dragPanMoved: bool = false,
    dragWire: ?WireDrag = null,
    splitDrag: bool = false,
    splitDragStartX: f32 = 0.0,
    splitDragStartW: f32 = 300.0,

    text: UiKit.TextState = .{},
};

const CardRect = struct {
    ref: NodeRef,
    pMin: [2]f32,
    pMax: [2]f32,
    hdrMaxY: f32,
    pillMaxX: f32,
    worldW: f32,
    worldH: f32,
};

const SocketEntry = struct {
    port: PortKind,
    pos: [2]f32,
    color: [4]f32,
    filled: bool,
    domain: rgt.SlotDomain,
};

const WireEntry = struct {
    fromNode: NodeRef,
    toNode: NodeRef,
    fromPort: PortKind,
    toPort: PortKind,
    color: [4]f32,
    isRelay: bool,
    invalid: bool,
    dormant: bool,
};

const FrameLayout = struct {
    cards: FixedList(CardRect, MAX_VISIBLE_NODES) = .{},
    sockets: FixedList(SocketEntry, MAX_FRAME_SOCKETS) = .{},
    wires: FixedList(WireEntry, MAX_FRAME_WIRES) = .{},
    chain: [5][MAX_KEY]bool = @splat(@splat(false)),
    hasChain: bool = false,
};

const Ctx = struct {
    d: *const Data,
    st: *RenderGraphEditorUiData,
    speData: *const spe.ShaderPassEditorData,
    q: *RenderGraphQueue,
    wq: *WindowQueue,
    idAlloc: *IdAllocator,
    winId: ic.WindowId,
    input: *const InputData,
    cancel: bool,
    canvasMin: [2]f32 = .{ 0, 0 },
    canvasSize: [2]f32 = .{ 800, 600 },
    zFs: f32 = 16.0,
    zSubFs: f32 = 12.0,
    hideText: bool = false,
    frame: FrameLayout = .{},
};

pub const RenderGraphEditorUi = struct {
    pub fn draw(
        data: *const Data,
        st: *RenderGraphEditorUiData,
        speData: *const spe.ShaderPassEditorData,
        queue: *RenderGraphQueue,
        windowQueue: *WindowQueue,
        idAlloc: *IdAllocator,
        ui: *UiData,
        windowData: *const WindowData,
        inputData: *const InputData,
    ) void {
        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.RenderGraphEditor or !window.drawsUi()) continue;
            UiSys.selectWindow(ui, window);
            if (UiSys.beginTab(ui, window, .RenderGraphEditor, "Render Graph Editor")) {
                const cancelTriggered = windowData.focusedWindowId == window.id and inputData.hasAction(.uiCancel);
                var ctx = Ctx{
                    .d = data,
                    .st = st,
                    .speData = speData,
                    .q = queue,
                    .wq = windowQueue,
                    .idAlloc = idAlloc,
                    .winId = window.id,
                    .input = inputData,
                    .cancel = cancelTriggered,
                };
                drawEditor(&ctx);
                UiSys.endTab(ui, window);
            }
        }
    }

    fn drawEditor(ctx: *Ctx) void {
        const st = ctx.st;
        pruneRefs(ctx.d, st);

        // Auto-layout once Frame-1 render windows arrive (or immediately if no pending seeds)
        if (!st.layoutInitialized and (ctx.d.pendingWindowSeeds.len == 0 or ctx.d.windowNodes.getLen() > 0)) {
            applyAutoLayout(ctx);
            st.layoutInitialized = true;
            st.pendingFit = true;
        }

        const wasActive = zgui.isAnyItemActive();
        st.text.commit = false;
        if (ctx.cancel) {
            if (st.dragWire != null) {
                st.dragWire = null;
            } else if (st.dragNode != null) {
                st.dragNode = null;
            } else if (st.dragPan) {
                st.dragPan = false;
            } else if (!wasActive and !UiKit.anyPopupOpen()) {
                if (st.selected != null) st.selected = null else st.pinned = null;
            }
        }

        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 8, 6 } });
        _ = zgui.beginChild("##rge_root", .{
            .child_flags = .{ .always_use_window_padding = true },
            .window_flags = .{ .no_scrollbar = true, .no_scroll_with_mouse = true },
        });
        zgui.popStyleVar(.{});
        defer zgui.endChild();

        drawToolbar(ctx);

        const avail = zgui.getContentRegionAvail();
        const splitW: f32 = 8.0;
        const maxInspW = @max(240.0, avail[0] * 0.45);
        const inspW = std.math.clamp(st.inspectorW, 240.0, maxInspW);
        const canvasW = @max(160.0, avail[0] - inspW - splitW);
        const splitH = @max(120.0, avail[1]);

        // Left: Pure-DrawList 2D Pan/Zoom Canvas
        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 0, 0 } });
        zgui.pushStyleColor4f(.{ .idx = .child_bg, .c = C.bg });
        _ = zgui.beginChild("##rge_canvas", .{
            .w = canvasW,
            .h = splitH,
            .child_flags = .{ .border = true },
            .window_flags = .{ .no_scrollbar = true, .no_scroll_with_mouse = true },
        });
        zgui.popStyleColor(.{});
        zgui.popStyleVar(.{});

        ctx.canvasMin = zgui.getWindowPos();
        ctx.canvasSize = zgui.getWindowSize();
        ensurePositionsForNewNodes(ctx);
        if (st.pendingFit and ctx.canvasSize[0] > 60.0 and ctx.canvasSize[1] > 60.0) {
            fitView(ctx);
            st.pendingFit = false;
        }
        drawCanvas(ctx);
        zgui.dummy(.{ .w = 0, .h = 0 });
        zgui.endChild();

        // Draggable vertical splitter (drag adjusts inspectorW, double-click resets to 300px)
        zgui.sameLine(.{ .spacing = 0.0 });
        const spPos = zgui.getCursorScreenPos();
        _ = zgui.invisibleButton("##rge_split", .{ .w = splitW, .h = splitH });
        const spHot = zgui.isItemHovered(.{}) and !UiKit.anyPopupOpen();
        const spActive = zgui.isItemActive();
        if (spHot or spActive) zgui.setMouseCursor(.resize_ew);
        if (zgui.isItemActivated()) {
            st.splitDrag = true;
            st.splitDragStartX = zgui.getMousePos()[0];
            st.splitDragStartW = inspW;
        }
        if (st.splitDrag and spActive) {
            const dx = zgui.getMousePos()[0] - st.splitDragStartX;
            st.inspectorW = std.math.clamp(@round(st.splitDragStartW - dx), 240.0, maxInspW);
        } else if (st.splitDrag and !spActive) {
            st.splitDrag = false;
        }
        if (spHot and zgui.isMouseDoubleClicked(.left)) {
            st.inspectorW = 300.0;
            st.splitDrag = false;
        }
        const spMidX = @round(spPos[0] + splitW * 0.5);
        const spHalfW: f32 = if (spActive or spHot) 1.5 else 1.0;
        const spInset = @min(24.0, splitH * 0.25);
        zgui.getWindowDrawList().addRectFilled(.{
            .pmin = .{ spMidX - spHalfW, spPos[1] + spInset },
            .pmax = .{ spMidX + spHalfW, spPos[1] + splitH - spInset },
            .col = UiKit.col(if (spActive or spHot) C.primary else C.border, 1.0),
            .rounding = spHalfW,
        });

        // Right: Fixed 1.0x Studio Inspector
        zgui.sameLine(.{ .spacing = 0.0 });
        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 10, 8 } });
        zgui.pushStyleColor4f(.{ .idx = .child_bg, .c = C.panel });
        _ = zgui.beginChild("##rge_insp", .{
            .w = inspW,
            .h = splitH,
            .child_flags = .{ .border = true, .always_use_window_padding = true },
        });
        zgui.popStyleColor(.{});
        zgui.popStyleVar(.{});
        drawInspector(ctx);
        zgui.endChild();
    }

    // --- Wrapping Toolbar & Visibility Settings Popup ---

    fn buttonW(label: []const u8) f32 {
        return zgui.calcTextSize(label, .{})[0] + zgui.getStyle().frame_padding[0] * 2.0;
    }

    fn sameLineWrap(itemW: f32, spacing: f32) void {
        const rightEdge = zgui.getWindowPos()[0] + zgui.getWindowSize()[0] - zgui.getStyle().window_padding[0];
        if (zgui.getItemRectMax()[0] + spacing + itemW <= rightEdge) {
            zgui.sameLine(.{ .spacing = spacing });
        }
    }

    fn drawToolbar(ctx: *Ctx) void {
        const st = ctx.st;
        const v = &st.view;
        const sp: f32 = 5.0;

        if (UiKit.accentButton("+ Buf", true, C_SB)) spawnBuf(ctx);
        sameLineWrap(buttonW("+ Tex"), sp);
        if (UiKit.accentButton("+ Tex", true, C_TEX)) spawnTex(ctx);
        sameLineWrap(buttonW("+ Cam"), sp);
        if (UiKit.accentButton("+ Cam", true, C_UB)) spawnCam(ctx);
        sameLineWrap(buttonW("+ Pass"), sp);
        if (UiKit.accentButton("+ Pass", true, C_COMP)) spawnPass(ctx, false);
        sameLineWrap(buttonW("+ Mix"), sp);
        if (UiKit.accentButton("+ Mix", true, C_MIX)) spawnPass(ctx, true);
        sameLineWrap(buttonW("+ Win"), sp);
        if (UiKit.accentButton("+ Win", true, C_WIN)) spawnWin(ctx);

        sameLineWrap(buttonW("Auto-Layout"), 10.0);
        if (zgui.button("Auto-Layout", .{})) {
            applyAutoLayout(ctx);
            fitView(ctx);
        }
        sameLineWrap(buttonW("Fit"), sp);
        if (zgui.button("Fit", .{})) fitView(ctx);
        sameLineWrap(buttonW("1:1"), sp);
        if (zgui.button("1:1", .{})) st.zoom = 1.0;
        sameLineWrap(buttonW("Fold"), sp);
        if (zgui.button("Fold", .{})) st.folded = @splat(@splat(true));
        sameLineWrap(buttonW("Unfold"), sp);
        if (zgui.button("Unfold", .{})) st.folded = @splat(@splat(false));

        sameLineWrap(buttonW("View"), 10.0);
        if (UiKit.accentButton("View", zgui.isPopupOpen("##rge_view", .{}), C.primary)) {
            zgui.openPopup("##rge_view", .{});
        }
        if (zgui.beginPopup("##rge_view", .{})) {
            defer zgui.endPopup();
            zgui.textColored(C.muted, "Visibility Settings", .{});
            zgui.separator();
            zgui.setNextItemWidth(140.0);
            _ = UiKit.enumCombo("Background", &v.bg);
            _ = zgui.checkbox("Node Details (types, scale)", .{ .v = &v.nodeDetails });
            _ = zgui.checkbox("Slot Bindings (right-aligned)", .{ .v = &v.slotBindings });
            _ = zgui.checkbox("Chain Only", .{ .v = &v.chainOnly });
            _ = zgui.checkbox("Color Dim", .{ .v = &v.colorDim });
            _ = zgui.checkbox("Counts (D0..Dn)", .{ .v = &v.counts });
            zgui.setNextItemWidth(170.0);
            _ = zgui.sliderFloat("Dim Wire %", .{ .v = &v.wirePct, .min = 5.0, .max = 80.0, .cfmt = "%.0f%%" });
            zgui.setNextItemWidth(170.0);
            _ = zgui.sliderFloat("Non-Chain %", .{ .v = &v.nonChainPct, .min = 15.0, .max = 95.0, .cfmt = "%.0f%%" });
            zgui.setNextItemWidth(170.0);
            _ = zgui.sliderFloat("Saturation", .{ .v = &v.saturationPct, .min = 0.0, .max = 180.0, .cfmt = "%.0f%%" });
            if (zgui.button("Reset View Defaults", .{})) v.* = .{};
        }

        // Status readout
        var statBuf: [96]u8 = undefined;
        const statTxt = std.fmt.bufPrint(
            &statBuf,
            "{d}% | {d} active | {d} dormant | {d} invalid",
            .{ @as(u32, @intFromFloat(@round(st.zoom * 100.0))), ctx.d.activePassCount, ctx.d.dormantPassCount, ctx.d.invalidPassCount },
        ) catch "";
        const statCol = if (ctx.d.invalidPassCount > 0) C.err else if (ctx.d.dormantPassCount > 0) C.warn else C.ok;
        sameLineWrap(zgui.calcTextSize(statTxt, .{})[0], 12.0);
        zgui.alignTextToFramePadding();
        zgui.textColored(statCol, "{s}", .{statTxt});

        const msg = ctx.d.statusMsg.get();
        if (msg.len > 0) {
            sameLineWrap(zgui.calcTextSize(msg, .{})[0], 12.0);
            zgui.alignTextToFramePadding();
            zgui.textColored(if (ctx.d.statusIsErr) C.err else C.muted, "{s}", .{msg});
        }
        zgui.separator();
    }

    // --- Pure-DrawList 2D Canvas ---

    inline fn w2s(ctx: *const Ctx, wx: f32, wy: f32) [2]f32 {
        return .{
            ctx.canvasMin[0] + ctx.st.pan[0] + wx * ctx.st.zoom,
            ctx.canvasMin[1] + ctx.st.pan[1] + wy * ctx.st.zoom,
        };
    }

    fn drawCanvas(ctx: *Ctx) void {
        const st = ctx.st;
        const dl = zgui.getWindowDrawList();
        const z = st.zoom;
        ctx.hideText = z < 0.45;
        ctx.zFs = @round(std.math.clamp(UiKit.FONT_SIZE * z, 9.0, 26.0));
        ctx.zSubFs = @round(std.math.clamp(UiKit.FONT_SIZE * 0.78 * z, 8.0, 20.0));

        // 1. Background (Dots / Flat / Grid)
        drawCanvasBackground(ctx, dl);

        // 2. Collect wires + active chain set + card/socket screen geometry
        collectWires(ctx);
        computeChain(ctx);
        buildCardAndSocketLayouts(ctx);

        // 3. Handle canvas pan, wheel zoom, socket wiring, Kind-pill fold, double-click pin, drag node
        handleCanvasInput(ctx);

        // 4. Draw wires (dimmed behind, active/chain with C.bg casing on top)
        drawWires(ctx, dl);

        // 5. Draw cards (non-selected first, selected on top)
        for (ctx.frame.cards.constSlice()) |*card| {
            if (st.selected != null and st.selected.?.eql(card.ref)) continue;
            drawCard(ctx, dl, card);
        }
        for (ctx.frame.cards.constSlice()) |*card| {
            if (st.selected != null and st.selected.?.eql(card.ref)) drawCard(ctx, dl, card);
        }

        // 6. Active drag wire preview
        if (st.dragWire) |dw| {
            if (findSocketPos(ctx, dw.from)) |p1| {
                const mp = zgui.getMousePos();
                const hovSock = hitTestSocket(ctx, mp);
                var col = dw.color;
                if (hovSock) |hs| {
                    if (hs.port.isInput()) {
                        col = if (canConnectPorts(ctx, dw.from, hs.port)) C.ok else C.err;
                    }
                }
                drawBezierWire(dl, p1, mp, UiKit.col(col, 1.0), 1.8, false, true);
                dl.addCircleFilled(.{ .p = mp, .r = 4.2, .col = UiKit.col(col, 1.0) });
            }
        }
    }

    fn drawCanvasBackground(ctx: *const Ctx, dl: zgui.DrawList) void {
        if (ctx.st.view.bg == .Flat) return;
        const step = 32.0 * ctx.st.zoom;
        if (step < 10.0) return;
        const ox = @mod(ctx.st.pan[0], step);
        const oy = @mod(ctx.st.pan[1], step);
        const x0 = ctx.canvasMin[0];
        const y0 = ctx.canvasMin[1];
        const x1 = x0 + ctx.canvasSize[0];
        const y1 = y0 + ctx.canvasSize[1];

        if (ctx.st.view.bg == .Dots) {
            const dotCol = UiKit.col(C_DOT_BG, 1.0);
            var x = x0 + ox;
            while (x < x1) : (x += step) {
                var y = y0 + oy;
                while (y < y1) : (y += step) {
                    const rx = @round(x);
                    const ry = @round(y);
                    dl.addRectFilled(.{ .pmin = .{ rx, ry }, .pmax = .{ rx + 1.6, ry + 1.6 }, .col = dotCol });
                }
            }
        } else {
            const lineCol = UiKit.col(UiKit.mix(C.bg, C.border, 0.22), 1.0);
            var x = x0 + ox;
            while (x < x1) : (x += step) {
                dl.addLine(.{ .p1 = .{ x, y0 }, .p2 = .{ x, y1 }, .col = lineCol, .thickness = 1.0 });
            }
            var y = y0 + oy;
            while (y < y1) : (y += step) {
                dl.addLine(.{ .p1 = .{ x0, y }, .p2 = .{ x1, y }, .col = lineCol, .thickness = 1.0 });
            }
        }
    }

    fn collectWires(ctx: *Ctx) void {
        ctx.frame.wires.clear();
        for (ctx.d.passNodes.getConstItems(), 0..) |*pass, pi| {
            const pid = ctx.d.passNodes.getKeyByIndex(@intCast(pi));
            const pRef = NodeRef{ .pass = pid };
            const pSt = ctx.d.passDerived.getConstPtrByKeySave(pid);
            const pInv = if (pSt) |ps| ps.status == .invalid else false;
            const pDor = if (pSt) |ps| ps.status == .dormant else false;

            switch (pass.kind) {
                .shader => |*sp| {
                    const slots = if (sp.passDefId) |defId| ctx.speData.cachedSlots.getConstPtrByKeySave(defId) else null;
                    for (sp.links.constSlice()) |*lnk| {
                        const slotKind: spe.SlotKind = if (slots) |sl| (findSlotKind(sl, lnk.targetSlot) orelse .storageBuf) else .storageBuf;
                        switch (lnk.payload) {
                            .buf => |*b| {
                                const wCol = bufWireColor(ctx, b.resolvedRes, slotKind);
                                const wInv = pInv or b.isInvalid;
                                switch (b.source) {
                                    .root => |bid| {
                                        const fromRef = bufOrCamRef(ctx.d, bid);
                                        const fromDor = nodeStatus(ctx.d, fromRef) == .dormant;
                                        ctx.frame.wires.append(.{
                                            .fromNode = fromRef,
                                            .toNode = pRef,
                                            .fromPort = .{ .resOut = fromRef },
                                            .toPort = .{ .passIn = .{ .passId = pid, .slot = lnk.targetSlot } },
                                            .color = wCol,
                                            .isRelay = false,
                                            .invalid = wInv,
                                            .dormant = !wInv and (pDor or fromDor),
                                        }) catch {};
                                    },
                                    .passOut => |ref| {
                                        const upRef = NodeRef{ .pass = ref.passId };
                                        const upSt = nodeStatus(ctx.d, upRef);
                                        const inv = wInv or upSt == .invalid;
                                        ctx.frame.wires.append(.{
                                            .fromNode = upRef,
                                            .toNode = pRef,
                                            .fromPort = .{ .passOut = .{ .passId = ref.passId, .slot = ref.slot } },
                                            .toPort = .{ .passIn = .{ .passId = pid, .slot = lnk.targetSlot } },
                                            .color = wCol,
                                            .isRelay = b.isRelay,
                                            .invalid = inv,
                                            .dormant = !inv and (pDor or upSt == .dormant),
                                        }) catch {};
                                    },
                                }
                            },
                            .tex => |*t| {
                                const wCol = texWireColor(ctx, t.resolvedRes, slotKind);
                                const wInv = pInv or t.isInvalid;
                                appendTexWire(ctx, t, pRef, .{ .passIn = .{ .passId = pid, .slot = lnk.targetSlot } }, wCol, wInv, pDor);
                            },
                        }
                    }
                },
                .composite => |*cp| {
                    if (cp.target) |*tgt| {
                        const wCol = texWireColor(ctx, tgt.resolvedRes, .colorAtt);
                        const wInv = pInv or tgt.isInvalid;
                        appendTexWire(ctx, tgt, pRef, .{ .compTargetIn = pid }, wCol, wInv, pDor);
                    }
                    for (cp.layers.constSlice(), 0..) |*layer, li| {
                        const wCol = texWireColor(ctx, layer.source.resolvedRes, .texSampled);
                        const wInv = pInv or layer.source.isInvalid;
                        appendTexWire(ctx, &layer.source, pRef, .{ .compLayerIn = .{ .passId = pid, .layerIdx = @intCast(li) } }, wCol, wInv, pDor);
                    }
                },
            }
        }
    }

    fn appendTexWire(
        ctx: *Ctx,
        t: *const rgt.TexLink,
        toRef: NodeRef,
        toPort: PortKind,
        wCol: [4]f32,
        wInv: bool,
        pDor: bool,
    ) void {
        switch (t.source) {
            .root => |root| {
                const fromRef: NodeRef = switch (root) {
                    .tex => |tid| .{ .tex = tid },
                    .swapchain => |wid| .{ .win = wid },
                };
                const fromDor = nodeStatus(ctx.d, fromRef) == .dormant;
                ctx.frame.wires.append(.{
                    .fromNode = fromRef,
                    .toNode = toRef,
                    .fromPort = .{ .resOut = fromRef },
                    .toPort = toPort,
                    .color = wCol,
                    .isRelay = false,
                    .invalid = wInv,
                    .dormant = !wInv and (pDor or fromDor),
                }) catch {};
            },
            .passOut => |ref| {
                const upRef = NodeRef{ .pass = ref.passId };
                const upSt = nodeStatus(ctx.d, upRef);
                const inv = wInv or upSt == .invalid;
                ctx.frame.wires.append(.{
                    .fromNode = upRef,
                    .toNode = toRef,
                    .fromPort = .{ .passOut = .{ .passId = ref.passId, .slot = ref.slot } },
                    .toPort = toPort,
                    .color = wCol,
                    .isRelay = t.isRelay,
                    .invalid = inv,
                    .dormant = !inv and (pDor or upSt == .dormant),
                }) catch {};
            },
        }
    }

    fn computeChain(ctx: *Ctx) void {
        ctx.frame.chain = @splat(@splat(false));
        const anchor = ctx.st.pinned orelse ctx.st.selected orelse {
            ctx.frame.hasChain = false;
            return;
        };
        ctx.frame.hasChain = true;
        ctx.frame.chain[anchor.kindIdx()][anchor.raw()] = true;

        var q: [MAX_VISIBLE_NODES]NodeRef = undefined;
        // Upstream BFS
        var h: usize = 0;
        var t: usize = 1;
        q[0] = anchor;
        while (h < t) : (h += 1) {
            const cur = q[h];
            for (ctx.frame.wires.constSlice()) |*w| {
                if (w.toNode.eql(cur) and !ctx.frame.chain[w.fromNode.kindIdx()][w.fromNode.raw()]) {
                    ctx.frame.chain[w.fromNode.kindIdx()][w.fromNode.raw()] = true;
                    if (t < q.len) {
                        q[t] = w.fromNode;
                        t += 1;
                    }
                }
            }
        }
        // Downstream BFS
        h = 0;
        t = 1;
        q[0] = anchor;
        while (h < t) : (h += 1) {
            const cur = q[h];
            for (ctx.frame.wires.constSlice()) |*w| {
                if (w.fromNode.eql(cur) and !ctx.frame.chain[w.toNode.kindIdx()][w.toNode.raw()]) {
                    ctx.frame.chain[w.toNode.kindIdx()][w.toNode.raw()] = true;
                    if (t < q.len) {
                        q[t] = w.toNode;
                        t += 1;
                    }
                }
            }
        }
    }

    fn isInChain(ctx: *const Ctx, ref: NodeRef) bool {
        if (!ctx.frame.hasChain) return true;
        return ctx.frame.chain[ref.kindIdx()][ref.raw()];
    }

    fn buildCardAndSocketLayouts(ctx: *Ctx) void {
        ctx.frame.cards.clear();
        ctx.frame.sockets.clear();

        // Cameras
        for (0..ctx.d.cameraNodes.getLen()) |i| {
            addNodeLayout(ctx, .{ .cam = ctx.d.cameraNodes.getKeyByIndex(@intCast(i)) });
        }
        // Visible Buffers (skip hidden origin == .camera backing buffers)
        for (ctx.d.bufDefs.getConstItems(), 0..) |*b, i| {
            if (b.origin == .camera) continue;
            addNodeLayout(ctx, .{ .buf = ctx.d.bufDefs.getKeyByIndex(@intCast(i)) });
        }
        // Textures
        for (0..ctx.d.texDefs.getLen()) |i| {
            addNodeLayout(ctx, .{ .tex = ctx.d.texDefs.getKeyByIndex(@intCast(i)) });
        }
        // Windows
        for (0..ctx.d.windowNodes.getLen()) |i| {
            addNodeLayout(ctx, .{ .win = ctx.d.windowNodes.getKeyByIndex(@intCast(i)) });
        }
        // Passes (Shader + MIX)
        for (0..ctx.d.passNodes.getLen()) |i| {
            addNodeLayout(ctx, .{ .pass = ctx.d.passNodes.getKeyByIndex(@intCast(i)) });
        }
    }

    fn addNodeLayout(ctx: *Ctx, ref: NodeRef) void {
        if (ctx.st.view.chainOnly and ctx.frame.hasChain and !isInChain(ctx, ref)) return;

        const z = ctx.st.zoom;
        const pos = ctx.st.nodePos[ref.kindIdx()][ref.raw()];
        const folded = ctx.st.folded[ref.kindIdx()][ref.raw()];
        const isPass = ref == .pass;
        const showBody = !folded and (isPass or ctx.st.view.nodeDetails);

        const worldW = computeCardWorldWidth(ctx, ref, folded, showBody);
        const hdrH: f32 = 28.0;
        const rowH: f32 = 21.0;
        const bodyPad: f32 = 6.0;

        var worldH: f32 = hdrH;
        if (showBody) {
            if (!isPass) {
                worldH += 22.0;
            } else {
                const pass = ctx.d.passNodes.getConstPtrByKey(ref.pass);
                switch (pass.kind) {
                    .shader => |*sp| {
                        worldH += bodyPad * 2.0;
                        if (ctx.st.view.nodeDetails and hasDistinctPassDefName(ctx, pass, sp)) worldH += 18.0;
                        if (sp.passDefId) |defId| {
                            if (ctx.speData.cachedSlots.getConstPtrByKeySave(defId)) |sl| {
                                var prevShader = false;
                                for (sl.slots.constSlice()) |*s| {
                                    const isShaderIn = s.key == .shaderInput;
                                    if (prevShader and !isShaderIn) worldH += 7.0;
                                    prevShader = isShaderIn;
                                    worldH += rowH;
                                }
                            }
                        } else {
                            worldH += rowH;
                        }
                    },
                    .composite => |*cp| {
                        // Target + divider + layers + "+ Layer"
                        worldH += bodyPad * 2.0 + rowH + 6.0 + @as(f32, @floatFromInt(cp.layers.len)) * rowH + rowH;
                    },
                }
            }
        }

        const pMin = w2s(ctx, pos[0], pos[1]);
        const pMax = w2s(ctx, pos[0] + worldW, pos[1] + worldH);
        const hdrMaxY = pMin[1] + hdrH * z;
        const pillText = nodePillText(ctx, ref);
        const pillMaxX = pMin[0] + 8.0 * z + scaledPillW(pillText, z);

        ctx.frame.cards.append(.{
            .ref = ref,
            .pMin = pMin,
            .pMax = pMax,
            .hdrMaxY = hdrMaxY,
            .pillMaxX = pillMaxX,
            .worldW = worldW,
            .worldH = worldH,
        }) catch return;

        // Register sockets for this card
        const hdrCy = pMin[1] + hdrH * 0.5 * z;
        const accent = nodeAccent(ctx, ref);
        if (!isPass) {
            const outUsed = hasOutgoingWireFrom(ctx, .{ .resOut = ref });
            const dom: rgt.SlotDomain = if (ref == .buf or ref == .cam) .buf else .tex;
            ctx.frame.sockets.append(.{
                .port = .{ .resOut = ref },
                .pos = .{ pMax[0], hdrCy },
                .color = accent,
                .filled = outUsed,
                .domain = dom,
            }) catch {};
            return;
        }

        const pid = ref.pass;
        if (folded) {
            const hasIn = hasWireToNode(ctx, ref);
            const hasOut = hasWireFromNode(ctx, ref);
            ctx.frame.sockets.append(.{ .port = .{ .foldIn = pid }, .pos = .{ pMin[0], hdrCy }, .color = accent, .filled = hasIn, .domain = .tex }) catch {};
            ctx.frame.sockets.append(.{ .port = .{ .foldOut = pid }, .pos = .{ pMax[0], hdrCy }, .color = accent, .filled = hasOut, .domain = .tex }) catch {};
            return;
        }

        const pass = ctx.d.passNodes.getConstPtrByKey(pid);
        switch (pass.kind) {
            .shader => |*sp| {
                var wy = pos[1] + hdrH + bodyPad;
                if (ctx.st.view.nodeDetails and hasDistinctPassDefName(ctx, pass, sp)) wy += 18.0;
                const defId = sp.passDefId orelse return;
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(defId) orelse return;
                var prevShader = false;
                for (slots.slots.constSlice()) |*slot| {
                    const isShaderIn = slot.key == .shaderInput;
                    if (prevShader and !isShaderIn) wy += 7.0;
                    prevShader = isShaderIn;

                    const sy = w2s(ctx, pos[0], wy + rowH * 0.5)[1];
                    const lnk = sp.findLink(slot.key);
                    const dom = rgt.slotDomain(slot.kind);
                    const rowErr = if (lnk) |l| l.isInvalid() else false;
                    const sc = if (dom == .buf)
                        bufWireColor(ctx, if (lnk) |l| (if (l.payload == .buf) l.payload.buf.resolvedRes else null) else null, slot.kind)
                    else
                        texWireColor(ctx, if (lnk) |l| (if (l.payload == .tex) l.payload.tex.resolvedRes else null) else null, slot.kind);

                    ctx.frame.sockets.append(.{
                        .port = .{ .passIn = .{ .passId = pid, .slot = slot.key } },
                        .pos = .{ pMin[0], sy },
                        .color = if (rowErr) C.err else sc,
                        .filled = lnk != null,
                        .domain = dom,
                    }) catch {};

                    const outPort = PortKind{ .passOut = .{ .passId = pid, .slot = .{ .shaderSlot = slot.key } } };
                    const outUsed = hasOutgoingWireFrom(ctx, outPort);
                    ctx.frame.sockets.append(.{
                        .port = outPort,
                        .pos = .{ pMax[0], sy },
                        .color = sc,
                        .filled = outUsed,
                        .domain = dom,
                    }) catch {};

                    wy += rowH;
                }
            },
            .composite => |*cp| {
                var wy = pos[1] + hdrH + bodyPad;
                const tgtSy = w2s(ctx, pos[0], wy + rowH * 0.5)[1];
                const tgtErr = if (cp.target) |t| t.isInvalid else false;
                const tgtRes = if (cp.target) |t| t.resolvedRes else null;
                const tgtCol = if (tgtErr) C.err else texWireColor(ctx, tgtRes, .colorAtt);

                ctx.frame.sockets.append(.{
                    .port = .{ .compTargetIn = pid },
                    .pos = .{ pMin[0], tgtSy },
                    .color = tgtCol,
                    .filled = cp.target != null,
                    .domain = .tex,
                }) catch {};

                const outPort = PortKind{ .passOut = .{ .passId = pid, .slot = .compositeTarget } };
                ctx.frame.sockets.append(.{
                    .port = outPort,
                    .pos = .{ pMax[0], tgtSy },
                    .color = tgtCol,
                    .filled = hasOutgoingWireFrom(ctx, outPort),
                    .domain = .tex,
                }) catch {};

                wy += rowH + 6.0;
                for (cp.layers.constSlice(), 0..) |*layer, li| {
                    const lSy = w2s(ctx, pos[0], wy + rowH * 0.5)[1];
                    const lCol = if (layer.source.isInvalid) C.err else C_TEX;
                    ctx.frame.sockets.append(.{
                        .port = .{ .compLayerIn = .{ .passId = pid, .layerIdx = @intCast(li) } },
                        .pos = .{ pMin[0], lSy },
                        .color = lCol,
                        .filled = true,
                        .domain = .tex,
                    }) catch {};
                    wy += rowH;
                }

                const addSy = w2s(ctx, pos[0], wy + rowH * 0.5)[1];
                ctx.frame.sockets.append(.{
                    .port = .{ .compAddLayer = pid },
                    .pos = .{ pMin[0], addSy },
                    .color = C_TEX,
                    .filled = false,
                    .domain = .tex,
                }) catch {};
            },
        }
    }

    fn formatSocketTooltip(ctx: *const Ctx, port: PortKind, buf: *[96]u8) []const u8 {
        return switch (port) {
            .resOut => |r| if (r == .win) "Window Swapchain output (connect to MIX Target)" else "Drag right -> left dot to connect",
            .foldIn => "Folded pass inputs",
            .foldOut => "Folded pass outputs",
            .compTargetIn => "MIX Target: Color Texture or Window Swapchain (right-click disconnects)",
            .compLayerIn => "MIX Color Layer (right-click removes layer)",
            .compAddLayer => "Drop Color texture or Color pass output to add layer",
            .passOut => |po| blk: {
                if (po.slot == .compositeTarget) break :blk "MIX Target output";
                const sk = po.slot.shaderSlot;
                const p = ctx.d.passNodes.getConstPtrByKeySave(po.passId) orelse break :blk "Pass output";
                if (p.kind != .shader) break :blk "Pass output";
                const did = p.kind.shader.passDefId orelse break :blk "Pass output";
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(did) orelse break :blk "Pass output";
                for (slots.slots.constSlice()) |*slot| {
                    if (slot.key.eql(sk)) {
                        break :blk if (slot.isWrite) "Write output (solid GPU dependency)" else "Read-only relay output (dashed, 0 barrier)";
                    }
                }
                break :blk "Pass output";
            },
            .passIn => |pin| blk: {
                const p = ctx.d.passNodes.getConstPtrByKeySave(pin.passId) orelse break :blk "Pass input";
                if (p.kind != .shader) break :blk "Pass input";
                const did = p.kind.shader.passDefId orelse break :blk "Pass input";
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(did) orelse break :blk "Pass input";
                for (slots.slots.constSlice()) |*slot| {
                    if (slot.key.eql(pin.slot)) {
                        const slt = Sys.getSlotSlangType(ctx.speData, slot.key);
                        if (slt.len > 0) {
                            break :blk std.fmt.bufPrint(buf, "{s} | {s} | {s}", .{ slotKindLabel(slot.kind), slt, if (slot.isWrite) "Write" else "Read" }) catch slot.name.get();
                        }
                        break :blk std.fmt.bufPrint(buf, "{s} | {s}", .{ slotKindLabel(slot.kind), if (slot.isWrite) "Write" else "Read" }) catch slot.name.get();
                    }
                }
                break :blk "Pass input";
            },
        };
    }

    fn handleCanvasInput(ctx: *Ctx) void {
        const st = ctx.st;
        const mp = zgui.getMousePos();
        const inCanvas = mp[0] >= ctx.canvasMin[0] and mp[0] <= ctx.canvasMin[0] + ctx.canvasSize[0] and
            mp[1] >= ctx.canvasMin[1] and mp[1] <= ctx.canvasMin[1] + ctx.canvasSize[1];
        const canInteract = inCanvas and zgui.isWindowHovered(.{}) and !UiKit.anyPopupOpen();

        // 1. Wheel Zoom-around-cursor (via InputData.mouseWheelY)
        if (canInteract and ctx.input.mouseWindowId == ctx.winId and ctx.input.mouseWheelY != 0.0) {
            const prev = st.zoom;
            const delta: f32 = if (ctx.input.mouseWheelY > 0.0) 0.10 else -0.10;
            const next = std.math.clamp(@round((prev + delta) * 100.0) / 100.0, 0.30, 1.80);
            if (next != prev) {
                const sx = mp[0] - ctx.canvasMin[0];
                const sy = mp[1] - ctx.canvasMin[1];
                const wx = (sx - st.pan[0]) / prev;
                const wy = (sy - st.pan[1]) / prev;
                st.zoom = next;
                st.pan[0] = sx - wx * next;
                st.pan[1] = sy - wy * next;
            }
        }

        // 2. Hover tracking (sockets have priority over cards)
        const hovSock = if (canInteract) hitTestSocket(ctx, mp) else null;
        const hovCard = if (canInteract and hovSock == null) hitTestCard(ctx, mp) else null;
        st.hovered = if (hovCard) |c| c.ref else null;

        if (hovSock) |hs| {
            if (st.dragWire == null) {
                var tipBuf: [96]u8 = undefined;
                const tip = formatSocketTooltip(ctx, hs.port, &tipBuf);
                if (tip.len > 0 and zgui.beginTooltip()) {
                    defer zgui.endTooltip();
                    zgui.textUnformatted(tip);
                }
            }
        }

        // 3. Right-click bound input socket disconnects immediately
        if (canInteract and zgui.isMouseClicked(.right)) {
            if (hovSock) |hs| {
                if (hs.port.isInput()) {
                    disconnectInputPort(ctx, hs.port);
                    return;
                }
            }
        }

        // 4. Mouse down priority: Socket drag > Kind Pill fold > Header dblclick pin > Header drag > Card select > Pan
        if (canInteract and zgui.isMouseClicked(.left)) {
            if (hovSock) |hs| {
                if (hs.port.isOutput()) {
                    st.dragWire = .{ .from = hs.port, .domain = hs.domain, .color = hs.color };
                    return;
                }
            }
            if (hovCard) |hc| {
                const canFold = hc.ref == .pass or st.view.nodeDetails;
                if (canFold and mp[1] <= hc.hdrMaxY and mp[0] <= hc.pillMaxX) {
                    const k = hc.ref.kindIdx();
                    const r = hc.ref.raw();
                    st.folded[k][r] = !st.folded[k][r];
                    return;
                }
                st.selected = hc.ref;
                if (mp[1] <= hc.hdrMaxY) {
                    if (zgui.isMouseDoubleClicked(.left) and (!canFold or mp[0] > hc.pillMaxX)) {
                        const isPin = st.pinned != null and st.pinned.?.eql(hc.ref);
                        st.pinned = if (isPin) null else hc.ref;
                        st.dragNode = null;
                        return;
                    }
                    st.dragNode = hc.ref;
                    st.dragNodeOrig = st.nodePos[hc.ref.kindIdx()][hc.ref.raw()];
                    st.dragStartMouse = mp;
                }
                return;
            }
            // Empty canvas LMB pan
            st.dragPan = true;
            st.dragPanBtn = .left;
            st.dragPanOrig = st.pan;
            st.dragStartMouse = mp;
            st.dragPanMoved = false;
        }

        // MMB or RMB pan anywhere on canvas
        if (canInteract and !st.dragPan and st.dragWire == null) {
            if (zgui.isMouseClicked(.middle)) {
                st.dragPan = true;
                st.dragPanBtn = .middle;
                st.dragPanOrig = st.pan;
                st.dragStartMouse = mp;
                st.dragPanMoved = true;
            } else if (zgui.isMouseClicked(.right) and hovSock == null) {
                st.dragPan = true;
                st.dragPanBtn = .right;
                st.dragPanOrig = st.pan;
                st.dragStartMouse = mp;
                st.dragPanMoved = true;
            }
        }

        // 5. Active drags update & release
        if (st.dragNode) |dn| {
            if (zgui.isMouseDown(.left)) {
                const dx = (mp[0] - st.dragStartMouse[0]) / st.zoom;
                const dy = (mp[1] - st.dragStartMouse[1]) / st.zoom;
                st.nodePos[dn.kindIdx()][dn.raw()] = .{ @round(st.dragNodeOrig[0] + dx), @round(st.dragNodeOrig[1] + dy) };
            } else {
                st.dragNode = null;
            }
        }

        if (st.dragPan) {
            if (zgui.isMouseDown(st.dragPanBtn)) {
                const dx = mp[0] - st.dragStartMouse[0];
                const dy = mp[1] - st.dragStartMouse[1];
                if (@abs(dx) > 3.0 or @abs(dy) > 3.0) st.dragPanMoved = true;
                st.pan = .{ @round(st.dragPanOrig[0] + dx), @round(st.dragPanOrig[1] + dy) };
            } else {
                if (!st.dragPanMoved and st.dragPanBtn == .left) st.selected = null;
                st.dragPan = false;
            }
        }

        if (st.dragWire) |dw| {
            if (!zgui.isMouseDown(.left)) {
                if (hovSock) |hs| {
                    if (hs.port.isInput() and canConnectPorts(ctx, dw.from, hs.port)) {
                        commitWire(ctx, dw.from, hs.port);
                    }
                }
                st.dragWire = null;
            }
        }
    }

    // --- Wire & Card DrawList Rendering ---

    fn drawWires(ctx: *const Ctx, dl: zgui.DrawList) void {
        const v = &ctx.st.view;
        const dimAlpha = v.wirePct / 100.0;

        // Pass 1: dimmed wires
        for (ctx.frame.wires.constSlice()) |*w| {
            const inChain = !ctx.frame.hasChain or (isInChain(ctx, w.fromNode) and isInChain(ctx, w.toNode));
            if (inChain) continue;
            if (v.chainOnly and ctx.frame.hasChain) continue;
            const p1 = findWireSocketPos(ctx, w.fromPort, w.fromNode, false) orelse continue;
            const p2 = findWireSocketPos(ctx, w.toPort, w.toNode, true) orelse continue;
            const col = if (w.invalid)
                UiKit.col(C.err, @min(1.0, dimAlpha + 0.15))
            else if (w.dormant)
                UiKit.col(C_DORMANT, dimAlpha)
            else
                UiKit.col(if (v.colorDim) satCol(ctx, w.color) else C.muted, dimAlpha);
            drawBezierWire(dl, p1, p2, col, 1.0, w.isRelay or (w.dormant and !w.invalid), false);
        }

        // Pass 2: active / chain wires with tight C.bg casing
        for (ctx.frame.wires.constSlice()) |*w| {
            const inChain = !ctx.frame.hasChain or (isInChain(ctx, w.fromNode) and isInChain(ctx, w.toNode));
            if (!inChain) continue;
            const p1 = findWireSocketPos(ctx, w.fromPort, w.fromNode, false) orelse continue;
            const p2 = findWireSocketPos(ctx, w.toPort, w.toNode, true) orelse continue;
            const col = if (w.invalid)
                UiKit.col(C.err, 1.0)
            else if (w.dormant)
                UiKit.col(C_DORMANT, 1.0)
            else
                UiKit.col(satCol(ctx, w.color), 1.0);
            const th: f32 = if (w.isRelay) 1.45 else if (ctx.frame.hasChain) 1.70 else 1.45;
            drawBezierWire(dl, p1, p2, col, th, w.isRelay or (w.dormant and !w.invalid), true);
        }
    }

    fn drawBezierWire(dl: zgui.DrawList, p1: [2]f32, p2: [2]f32, col: u32, thickness: f32, dashed: bool, casing: bool) void {
        const dx = @max(40.0, @abs(p2[0] - p1[0]) * 0.45);
        const c1 = [2]f32{ p1[0] + dx, p1[1] };
        const c2 = [2]f32{ p2[0] - dx, p2[1] };
        if (casing) {
            dl.addBezierCubic(.{ .p1 = p1, .p2 = c1, .p3 = c2, .p4 = p2, .col = UiKit.col(C.bg, 1.0), .thickness = thickness + 2.0 });
        }
        if (!dashed) {
            dl.addBezierCubic(.{ .p1 = p1, .p2 = c1, .p3 = c2, .p4 = p2, .col = col, .thickness = thickness });
            return;
        }
        // Sampled 18-segment dashed cubic Bezier for Read -> Read relays & dormant wires
        const steps: usize = 18;
        var prev = p1;
        for (1..steps + 1) |si| {
            const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(steps));
            const u = 1.0 - t;
            const b0 = u * u * u;
            const b1 = 3.0 * u * u * t;
            const b2 = 3.0 * u * t * t;
            const b3 = t * t * t;
            const pt = [2]f32{
                b0 * p1[0] + b1 * c1[0] + b2 * c2[0] + b3 * p2[0],
                b0 * p1[1] + b1 * c1[1] + b2 * c2[1] + b3 * p2[1],
            };
            if (si % 2 == 1) dl.addLine(.{ .p1 = prev, .p2 = pt, .col = col, .thickness = thickness });
            prev = pt;
        }
    }

    fn drawCard(ctx: *const Ctx, dl: zgui.DrawList, card: *const CardRect) void {
        const st = ctx.st;
        const v = &st.view;
        const ref = card.ref;
        const z = st.zoom;
        const accent = satCol(ctx, nodeAccent(ctx, ref));
        const nSt = nodeStatus(ctx.d, ref);
        const isSel = st.selected != null and st.selected.?.eql(ref);
        const isPin = st.pinned != null and st.pinned.?.eql(ref);
        const isHov = st.hovered != null and st.hovered.?.eql(ref);
        const inChain = isInChain(ctx, ref);
        const folded = st.folded[ref.kindIdx()][ref.raw()];
        const showBody = card.pMax[1] > card.hdrMaxY + 2.0;

        var alpha: f32 = if (isSel or isPin or inChain) 1.0 else if (isHov) 0.90 else v.nonChainPct / 100.0;
        if (nSt == .dormant and !isSel and !isHov) alpha = @min(alpha, 0.62);

        const rnd = 6.0 * z;
        const bw = @max(1.0, (if (nSt == .invalid or isSel or isPin) @as(f32, 2.0) else if (nSt == .dormant) @as(f32, 1.5) else 1.0) * z);

        const headerFill = if (nSt == .invalid)
            UiKit.mix(C.card, C.err, 0.22)
        else if (nSt == .dormant)
            UiKit.mix(C.card, C_DORMANT, 0.12)
        else if (isSel)
            UiKit.mix(C.card, accent, 0.20)
        else if (isPin)
            UiKit.mix(C.card, accent, 0.16)
        else if (isHov)
            C.cardHover
        else
            UiKit.mix(C.card, accent, 0.07);

        const borderCol = if (nSt == .invalid)
            C.err
        else if (nSt == .dormant)
            C_DORMANT
        else if (isSel)
            accent
        else if (isPin)
            C.warn
        else if (ctx.frame.hasChain and inChain)
            UiKit.mix(C.border, accent, 0.78)
        else
            C.border;

        const isDashedBorder = (nSt == .dormant) or (isPin and !isSel and nSt != .invalid);

        // Card fill & border (flat pre-blended UiKit.col, zero left accent strip)
        if (!isDashedBorder) {
            dl.addRectFilled(.{ .pmin = card.pMin, .pmax = card.pMax, .col = UiKit.col(borderCol, alpha), .rounding = rnd });
        }
        const inMin = [2]f32{ card.pMin[0] + bw, card.pMin[1] + bw };
        const inMax = [2]f32{ card.pMax[0] - bw, card.pMax[1] - bw };
        dl.addRectFilled(.{ .pmin = inMin, .pmax = inMax, .col = UiKit.col(headerFill, alpha), .rounding = @max(0.0, rnd - bw) });
        if (showBody) {
            dl.addRectFilled(.{
                .pmin = .{ inMin[0], card.hdrMaxY },
                .pmax = inMax,
                .col = UiKit.col(C.cardBody, alpha),
                .rounding = @max(0.0, rnd - bw),
                .flags = zgui.DrawFlags.round_corners_bottom,
            });
            dl.addLine(.{
                .p1 = .{ inMin[0], card.hdrMaxY },
                .p2 = .{ inMax[0], card.hdrMaxY },
                .col = UiKit.col(C.border, alpha),
                .thickness = 1.0,
            });
        }
        if (isDashedBorder) {
            UiKit.dashedRect(
                dl,
                .{ card.pMin[0] + bw * 0.5, card.pMin[1] + bw * 0.5 },
                .{ card.pMax[0] - bw * 0.5, card.pMax[1] - bw * 0.5 },
                @max(0.0, rnd - bw * 0.5),
                UiKit.col(borderCol, alpha),
                bw,
                6.0 * z,
            );
        }

        // Header: Kind Pill (Option F2 click-to-fold) + Name + Right Badges
        const hdrCy = (card.pMin[1] + card.hdrMaxY) * 0.5;
        const ph = @round(16.0 * z);
        var x = card.pMin[0] + 8.0 * z;
        const pillText = nodePillText(ctx, ref);
        x += drawScaledPill(dl, .{ x, @round(hdrCy - ph * 0.5) }, ph, pillText, accent, alpha, z, ctx.hideText, !folded) + 6.0 * z;

        var rightX = card.pMax[0] - 8.0 * z;
        // Rightmost status / depth / EXT pill
        if (nSt == .dormant) {
            const lbl: []const u8 = if (ref == .win) "CLOSED" else "IDLE";
            const bwP = scaledPillW(lbl, z);
            rightX -= bwP;
            _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, lbl, C_DORMANT, alpha, z, ctx.hideText, false);
            rightX -= 4.0 * z;
        } else if (nSt == .invalid and ref == .pass) {
            const hasCyc = if (ctx.d.passDerived.getConstPtrByKeySave(ref.pass)) |pd| pd.hasCycle else false;
            const lbl: []const u8 = if (hasCyc) "CYC" else "ERR";
            const bwP = scaledPillW(lbl, z);
            rightX -= bwP;
            _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, lbl, C.err, alpha, z, ctx.hideText, true);
            rightX -= 4.0 * z;
        } else if (ref == .pass and v.counts) {
            if (ctx.d.passDerived.getConstPtrByKeySave(ref.pass)) |pd| {
                if (pd.depth) |d| {
                    var db: [12]u8 = undefined;
                    const dt = std.fmt.bufPrint(&db, "D{d}", .{d}) catch "D?";
                    const bwP = scaledPillW(dt, z);
                    rightX -= bwP;
                    _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, dt, C.muted, alpha, z, ctx.hideText, false);
                    rightX -= 4.0 * z;
                }
            }
        } else if (isExternalNode(ctx.d, ref)) {
            const bwP = scaledPillW("EXT", z);
            rightX -= bwP;
            _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, "EXT", C.muted, alpha, z, ctx.hideText, false);
            rightX -= 4.0 * z;
        }

        // Render Scaling badge when Node Details ON and != 1.0
        if (v.nodeDetails and ref == .pass) {
            const pNode = ctx.d.passNodes.getConstPtrByKey(ref.pass);
            if (pNode.kind == .shader and @abs(pNode.kind.shader.renderScaling - 1.0) > 0.001) {
                var sb: [16]u8 = undefined;
                const stxt = std.fmt.bufPrint(&sb, "{d:.1}x", .{pNode.kind.shader.renderScaling}) catch "";
                const bwP = scaledPillW(stxt, z);
                rightX -= bwP;
                _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, stxt, C.text, alpha, z, ctx.hideText, false);
                rightX -= 4.0 * z;
            }
        }

        // Yellow PIN pill
        if (isPin) {
            const bwP = scaledPillW("PIN", z);
            rightX -= bwP;
            _ = drawScaledPill(dl, .{ rightX, @round(hdrCy - ph * 0.5) }, ph, "PIN", C.warn, alpha, z, ctx.hideText, true);
            rightX -= 4.0 * z;
        }

        if (!ctx.hideText) {
            UiKit.textSized(dl, .{ x, @round(hdrCy - ctx.zFs * 0.5) }, rightX, nodeName(ctx.d, ref), UiKit.col(C.text, alpha), ctx.zFs);
        }

        // Body rows (pure DrawList, pill-free slots, right-aligned bare bound names when slotBindings ON)
        if (showBody and !ctx.hideText) {
            drawCardBodyText(ctx, dl, card, alpha);
        }

        // Sockets belonging to this card (drawn on top of card edges)
        const sockR = @max(3.0, 4.8 * z);
        const mp = zgui.getMousePos();
        for (ctx.frame.sockets.constSlice()) |*sock| {
            if (!socketBelongsToCard(sock.port, ref)) continue;
            var sAlpha = alpha;
            var hot = false;
            if (st.dragWire) |dw| {
                if (sock.port.eql(dw.from)) {
                    hot = true;
                    sAlpha = 1.0;
                } else if (sock.port.isInput() and canConnectPorts(ctx, dw.from, sock.port)) {
                    hot = true;
                    sAlpha = 1.0;
                } else {
                    sAlpha = 0.14;
                }
            } else {
                const dx = mp[0] - sock.pos[0];
                const dy = mp[1] - sock.pos[1];
                if (dx * dx + dy * dy <= (sockR + 4.0) * (sockR + 4.0)) hot = true;
            }
            drawCleanSocket(dl, sock.pos, sockR, satCol(ctx, sock.color), sock.filled, hot, sAlpha);
        }
    }

    // Connected = colored fill + thin dark uncolored border (no extra colored outer ring)
    // Unused    = inverted dark fill + colored ring + subtle dark outer separation
    fn drawCleanSocket(dl: zgui.DrawList, p: [2]f32, r: f32, c: [4]f32, filled: bool, hot: bool, alpha: f32) void {
        const dr = if (hot) r * 1.28 else r;
        if (hot) dl.addCircleFilled(.{ .p = p, .r = dr + 2.8, .col = UiKit.col(UiKit.mix(C.bg, C.ok, 0.45), alpha) });
        if (filled) {
            dl.addCircleFilled(.{ .p = p, .r = dr + 1.3, .col = UiKit.col(C.bg, alpha) });
            dl.addCircleFilled(.{ .p = p, .r = dr, .col = UiKit.col(c, alpha) });
        } else {
            dl.addCircleFilled(.{ .p = p, .r = dr + 1.0, .col = UiKit.col(C.bg, alpha) });
            dl.addCircleFilled(.{ .p = p, .r = dr, .col = UiKit.col(c, alpha) });
            dl.addCircleFilled(.{ .p = p, .r = @max(1.2, dr - 1.6), .col = UiKit.col(C.cardBody, alpha) });
        }
    }

    fn drawCardBodyText(ctx: *const Ctx, dl: zgui.DrawList, card: *const CardRect, alpha: f32) void {
        const ref = card.ref;
        const z = ctx.st.zoom;
        const padX = 10.0 * z;
        const xL = card.pMin[0] + padX;
        const xR = card.pMax[0] - padX;
        const rowH: f32 = 21.0 * z;

        if (ref != .pass) {
            var leftBuf: [48]u8 = undefined;
            var rightBuf: [32]u8 = undefined;
            const pair = resourceDetailStrings(ctx.d, ref, &leftBuf, &rightBuf);
            const y = @round((card.hdrMaxY + card.pMax[1]) * 0.5 - ctx.zSubFs * 0.5);
            const rw = textWAt(pair.right, ctx.zSubFs);
            UiKit.textSized(dl, .{ xL, y }, @max(xL + 8.0, xR - rw - 6.0 * z), pair.left, UiKit.col(C.muted, alpha), ctx.zSubFs);
            UiKit.textSized(dl, .{ @max(xL, xR - rw), y }, xR + 2.0, pair.right, UiKit.col(C.muted, alpha), ctx.zSubFs);
            return;
        }

        const pass = ctx.d.passNodes.getConstPtrByKey(ref.pass);
        var sy = card.hdrMaxY + 6.0 * z;

        switch (pass.kind) {
            .shader => |*sp| {
                if (ctx.st.view.nodeDetails and hasDistinctPassDefName(ctx, pass, sp)) {
                    const defName = ctx.speData.passDefs.getConstPtrByKey(sp.passDefId.?).name.get();
                    var db: [48]u8 = undefined;
                    const dt = std.fmt.bufPrint(&db, "def: {s}", .{defName}) catch defName;
                    UiKit.textSized(dl, .{ xL, @round(sy + 2.0 * z) }, xR, dt, UiKit.col(C.muted, alpha), ctx.zSubFs);
                    sy += 17.0 * z;
                    dl.addLine(.{ .p1 = .{ xL, sy }, .p2 = .{ xR, sy }, .col = UiKit.col(C.border, alpha), .thickness = 1.0 });
                    sy += 1.0 * z;
                }
                const defId = sp.passDefId orelse {
                    UiKit.textSized(dl, .{ xL, @round(sy + (rowH - ctx.zFs) * 0.5) }, xR, "Missing PassDef", UiKit.col(C.err, alpha), ctx.zFs);
                    return;
                };
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(defId) orelse return;
                var prevShader = false;
                for (slots.slots.constSlice()) |*slot| {
                    const isShaderIn = slot.key == .shaderInput;
                    if (prevShader and !isShaderIn) {
                        const divY = @round(sy + 3.5 * z);
                        dl.addLine(.{ .p1 = .{ xL, divY }, .p2 = .{ xR, divY }, .col = UiKit.col(C.border, alpha), .thickness = 1.0 });
                        sy += 7.0 * z;
                    }
                    prevShader = isShaderIn;

                    const lnk = sp.findLink(slot.key);
                    const rowErr = if (lnk) |l| l.isInvalid() else false;
                    const ty = @round(sy + (rowH - ctx.zFs) * 0.5);

                    var boundMaxX = xR;
                    if (ctx.st.view.slotBindings) {
                        const bTxt = if (lnk) |l| resolvedLinkName(ctx.d, l) else "?";
                        const bCol = if (rowErr or lnk == null) C.err else C.muted;
                        const bw = textWAt(bTxt, ctx.zSubFs);
                        const bx = @max(xL + 30.0 * z, xR - bw);
                        UiKit.textSized(dl, .{ bx, @round(sy + (rowH - ctx.zSubFs) * 0.5) }, xR + 2.0, bTxt, UiKit.col(bCol, alpha), ctx.zSubFs);
                        boundMaxX = @max(xL + 10.0, bx - 8.0 * z);
                    }
                    UiKit.textSized(dl, .{ xL, ty }, boundMaxX, slot.name.get(), UiKit.col(if (rowErr) C.err else C.text, alpha), ctx.zFs);
                    sy += rowH;
                }
            },
            .composite => |*cp| {
                // Target row (no redundant TGT pill)
                const tgtErr = if (cp.target) |t| t.isInvalid else false;
                var tgtMaxX = xR;
                if (ctx.st.view.slotBindings) {
                    const bTxt = if (cp.target) |*t| resolvedTexLinkName(ctx.d, t) else "?";
                    const bCol = if (tgtErr or cp.target == null) C.err else C.muted;
                    const bw = textWAt(bTxt, ctx.zSubFs);
                    const bx = @max(xL + 30.0 * z, xR - bw);
                    UiKit.textSized(dl, .{ bx, @round(sy + (rowH - ctx.zSubFs) * 0.5) }, xR + 2.0, bTxt, UiKit.col(bCol, alpha), ctx.zSubFs);
                    tgtMaxX = @max(xL + 10.0, bx - 8.0 * z);
                }
                UiKit.textSized(dl, .{ xL, @round(sy + (rowH - ctx.zFs) * 0.5) }, tgtMaxX, "Target", UiKit.col(if (tgtErr) C.err else C.text, alpha), ctx.zFs);
                sy += rowH;

                const divY = @round(sy + 3.0 * z);
                dl.addLine(.{ .p1 = .{ xL, divY }, .p2 = .{ xR, divY }, .col = UiKit.col(C.border, alpha), .thickness = 1.0 });
                sy += 6.0 * z;

                // Layer rows (clean "Layer 0..N", zero L0 blue pill!)
                for (cp.layers.constSlice(), 0..) |*layer, li| {
                    var lb: [16]u8 = undefined;
                    const lLbl = std.fmt.bufPrint(&lb, "Layer {d}", .{li}) catch "Layer";
                    var lMaxX = xR;
                    if (ctx.st.view.slotBindings) {
                        const bTxt = resolvedTexLinkName(ctx.d, &layer.source);
                        const bCol = if (layer.source.isInvalid) C.err else C.muted;
                        const bw = textWAt(bTxt, ctx.zSubFs);
                        const bx = @max(xL + 30.0 * z, xR - bw);
                        UiKit.textSized(dl, .{ bx, @round(sy + (rowH - ctx.zSubFs) * 0.5) }, xR + 2.0, bTxt, UiKit.col(bCol, alpha), ctx.zSubFs);
                        lMaxX = @max(xL + 10.0, bx - 8.0 * z);
                    }
                    UiKit.textSized(dl, .{ xL, @round(sy + (rowH - ctx.zFs) * 0.5) }, lMaxX, lLbl, UiKit.col(if (layer.source.isInvalid) C.err else C.text, alpha), ctx.zFs);
                    sy += rowH;
                }

                // "+ Layer" drop row
                UiKit.textSized(dl, .{ xL, @round(sy + (rowH - ctx.zSubFs) * 0.5) }, xR, "+ Layer", UiKit.col(C.muted, alpha), ctx.zSubFs);
            },
        }
    }

    // --- Fixed 1.0x Right Inspector (strictly copy -> edit -> queue) ---

    fn drawInspector(ctx: *Ctx) void {
        const st = ctx.st;
        zgui.textColored(C.muted, "INSPECTOR", .{});
        const sel = st.selected orelse {
            zgui.separator();
            zgui.textColored(C.muted, "Click any node to inspect and edit.", .{});
            zgui.textColored(C.dim, "- Click Kind Pill: fold / unfold", .{});
            zgui.textColored(C.dim, "- Double-click header: yellow PIN", .{});
            zgui.textColored(C.dim, "- Drag right -> left dot: connect", .{});
            zgui.textColored(C.dim, "- Right-click input dot: unplug", .{});
            zgui.textColored(C.dim, "- MMB / RMB / empty drag: pan", .{});
            zgui.textColored(C.dim, "- Mouse wheel: zoom at cursor", .{});
            return;
        };

        const isPin = st.pinned != null and st.pinned.?.eql(sel);
        zgui.sameLine(.{ .spacing = 10.0 });
        if (UiKit.accentButton(if (isPin) "Unpin" else "Pin", isPin, C.warn)) {
            st.pinned = if (isPin) null else sel;
        }
        zgui.sameLine(.{ .spacing = 6.0 });
        zgui.textColored(nodeAccent(ctx, sel), "[{s}]", .{nodePillText(ctx, sel)});
        zgui.separator();

        // Status & Diagnostics Card
        const nSt = nodeStatus(ctx.d, sel);
        const stCol = switch (nSt) {
            .active => C.ok,
            .dormant => C_DORMANT,
            .invalid => C.err,
        };
        UiKit.labeledRow("Status", false);
        zgui.textColored(stCol, "{s}", .{@tagName(nSt)});

        if (sel == .pass) {
            if (ctx.d.passDerived.getConstPtrByKeySave(sel.pass)) |pd| {
                UiKit.labeledRow("Exec Depth", false);
                if (pd.depth) |d| zgui.textColored(C.text, "D{d}", .{d}) else zgui.textColored(C.err, "CYCLE", .{});

                if (pd.diags.len > 0) {
                    zgui.separator();
                    zgui.textColored(C.err, "Diagnostics ({d}):", .{pd.diags.len});
                    zgui.pushTextWrapPos(0.0);
                    for (pd.diags.constSlice()) |*diag| {
                        zgui.textColored(C.err, "- {s}", .{diag.get()});
                    }
                    zgui.popTextWrapPos();
                    if (UiKit.accentButton("Strip Invalid Links", true, C.err)) {
                        ctx.q.append(.{ .stripInvalidLinks = sel.pass });
                    }
                }
            }
        }
        zgui.separator();

        zgui.pushIntId(@as(i32, @intCast(sel.kindIdx() * 1000 + sel.raw())));
        defer zgui.popId();
        zgui.pushItemWidth(-1.0);
        defer zgui.popItemWidth();

        switch (sel) {
            .buf => |bid| drawBufInspector(ctx, bid),
            .tex => |tid| drawTexInspector(ctx, tid),
            .cam => |cid| drawCamInspector(ctx, cid),
            .pass => |pid| drawPassInspector(ctx, pid),
            .win => |wid| drawWinInspector(ctx, wid),
        }
    }

    fn drawBufInspector(ctx: *Ctx, bid: ic.BufVirtualId) void {
        const orig = ctx.d.bufDefs.getConstPtrByKeySave(bid) orelse return;
        var tmp = orig.*;
        const ro = orig.origin != .graph;
        var changed = false;

        zgui.beginDisabled(.{ .disabled = ro });
        zgui.setNextItemWidth(if (ro) -1.0 else -64.0);
        changed = UiKit.textField(&ctx.st.text, "##bname", &tmp.name) or changed;
        zgui.endDisabled();

        if (!ro) {
            zgui.sameLine(.{ .spacing = 6.0 });
            if (UiKit.accentButton("Del", true, C.err)) {
                ctx.st.selected = null;
                ctx.q.append(.{ .deleteBuf = bid });
                return;
            }
        }
        UiKit.labeledRow("origin", false);
        zgui.textColored(C.muted, "{s}", .{@tagName(orig.origin)});

        zgui.beginDisabled(.{ .disabled = ro });
        changed = UiKit.editFields(&ctx.st.text, &tmp, &.{ "name", "origin" }) or changed;
        zgui.endDisabled();

        if (changed and !ro) ctx.q.append(.{ .updateBuf = .{ .id = bid, .item = tmp } });
    }

    fn drawTexInspector(ctx: *Ctx, tid: ic.TexVirtualId) void {
        const orig = ctx.d.texDefs.getConstPtrByKeySave(tid) orelse return;
        var tmp = orig.*;
        const ro = orig.origin != .graph;
        var changed = false;

        zgui.beginDisabled(.{ .disabled = ro });
        zgui.setNextItemWidth(if (ro) -1.0 else -64.0);
        changed = UiKit.textField(&ctx.st.text, "##tname", &tmp.name) or changed;
        zgui.endDisabled();

        if (!ro) {
            zgui.sameLine(.{ .spacing = 6.0 });
            if (UiKit.accentButton("Del", true, C.err)) {
                ctx.st.selected = null;
                ctx.q.append(.{ .deleteTex = tid });
                return;
            }
        }
        UiKit.labeledRow("origin", false);
        zgui.textColored(C.muted, "{s}", .{@tagName(orig.origin)});

        zgui.beginDisabled(.{ .disabled = ro });
        changed = UiKit.editFields(&ctx.st.text, &tmp, &.{ "name", "origin", "usage" }) or changed;
        zgui.endDisabled();

        if (changed and !ro) ctx.q.append(.{ .updateTex = .{ .id = tid, .item = tmp } });
    }

    fn drawCamInspector(ctx: *Ctx, cid: ic.CameraId) void {
        const orig = ctx.d.cameraNodes.getConstPtrByKeySave(cid) orelse return;
        var tmp = orig.*;
        var changed = false;

        zgui.setNextItemWidth(-64.0);
        changed = UiKit.textField(&ctx.st.text, "##cname", &tmp.name) or changed;
        zgui.sameLine(.{ .spacing = 6.0 });
        if (UiKit.accentButton("Del", true, C.err)) {
            ctx.st.selected = null;
            ctx.q.append(.{ .deleteCamera = cid });
            return;
        }

        if (ctx.d.bufDefs.getConstPtrByKeySave(orig.bufId)) |b| {
            UiKit.labeledRow("backingBuf", false);
            zgui.textColored(C_UB, "{s} (CameraData)", .{b.name.get()});
        }
        UiKit.labeledRow("initPos", false);
        zgui.setNextItemWidth(-1.0);
        changed = zgui.dragScalarN("##cpos", [3]f32, .{ .v = &tmp.initPos, .speed = 0.1 }) or changed;
        changed = UiKit.editFields(&ctx.st.text, &tmp, &.{ "name", "bufId", "initPos" }) or changed;

        if (changed) ctx.q.append(.{ .updateCamera = .{ .id = cid, .item = tmp } });
    }

    fn drawPassInspector(ctx: *Ctx, pid: ic.PassId) void {
        const orig = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse return;
        var tmp = orig.*;
        var changed = false;

        zgui.setNextItemWidth(-64.0);
        changed = UiKit.textField(&ctx.st.text, "##pname", &tmp.name) or changed;
        zgui.sameLine(.{ .spacing = 6.0 });
        if (UiKit.accentButton("Del", true, C.err)) {
            ctx.st.selected = null;
            ctx.q.append(.{ .deletePass = pid });
            return;
        }

        switch (tmp.kind) {
            .shader => |*sp| {
                // PassDefinition combo
                UiKit.labeledRow("PassDef", false);
                var prevBuf: [36:0]u8 = @splat(0);
                const prevName: [:0]const u8 = if (sp.passDefId) |defId| blk: {
                    if (ctx.speData.passDefs.getConstPtrByKeySave(defId)) |pd| {
                        const s = pd.name.get();
                        const n = @min(s.len, 35);
                        @memcpy(prevBuf[0..n], s[0..n]);
                        break :blk prevBuf[0..n :0];
                    }
                    break :blk "<deleted>";
                } else "<none>";

                zgui.setNextItemWidth(-1.0);
                if (zgui.beginCombo("##passdef", .{ .preview_value = prevName })) {
                    defer zgui.endCombo();
                    for (ctx.speData.passDefs.getConstItems(), 0..) |*pd, i| {
                        const did = ctx.speData.passDefs.getKeyByIndex(@intCast(i));
                        var lblBuf: [36:0]u8 = @splat(0);
                        const s = pd.name.get();
                        const n = @min(s.len, 35);
                        @memcpy(lblBuf[0..n], s[0..n]);
                        if (zgui.selectable(lblBuf[0..n :0], .{ .selected = sp.passDefId == did }) and sp.passDefId != did) {
                            sp.passDefId = did;
                            changed = true;
                        }
                    }
                }

                UiKit.labeledRow("renderScaling", @abs(sp.renderScaling - 1.0) > 0.001);
                zgui.setNextItemWidth(-1.0);
                if (zgui.dragScalar("##rscale", f32, .{ .v = &sp.renderScaling, .speed = 0.05, .min = 0.25, .max = 4.0 })) {
                    sp.renderScaling = std.math.clamp(sp.renderScaling, 0.25, 4.0);
                    changed = true;
                }

                zgui.separator();
                zgui.textColored(C.muted, "Pass Slots (read-only defs):", .{});
                if (sp.passDefId) |defId| {
                    if (ctx.speData.cachedSlots.getConstPtrByKeySave(defId)) |slots| {
                        for (slots.slots.constSlice(), 0..) |*slot, si| {
                            zgui.pushIntId(@intCast(si));
                            defer zgui.popId();
                            const lnk = sp.findLink(slot.key);
                            const rowErr = if (lnk) |l| l.isInvalid() else false;
                            const resTxt = if (lnk) |l| resolvedLinkName(ctx.d, l) else "unbound";
                            const modeTxt: []const u8 = if (lnk != null and lnk.?.isRelay()) "RELAY" else if (slot.isWrite) "WRITE" else "READ";
                            const depTxt = if (lnk) |l| (if (l.resolvedDepPass()) |dp| nodeName(ctx.d, .{ .pass = dp }) else "root") else "-";

                            zgui.textColored(if (rowErr) C.err else C.text, "{s}", .{slot.name.get()});
                            zgui.sameLine(.{ .spacing = 6.0 });
                            zgui.textColored(if (rowErr or lnk == null) C.err else C.muted, "-> {s}", .{resTxt});
                            if (lnk != null) {
                                zgui.sameLine(.{ .spacing = 6.0 });
                                if (zgui.smallButton("x")) {
                                    removeShaderLink(sp, slot.key);
                                    changed = true;
                                }
                            }
                            const slt = Sys.getSlotSlangType(ctx.speData, slot.key);
                            if (slt.len > 0) {
                                zgui.textColored(C.dim, "  {s} | {s} | dep: {s} | {s}", .{ slotKindLabel(slot.kind), slt, depTxt, modeTxt });
                            } else {
                                zgui.textColored(C.dim, "  {s} | dep: {s} | {s}", .{ slotKindLabel(slot.kind), depTxt, modeTxt });
                            }
                        }
                    }
                }
            },
            .composite => |*cp| {
                const tgtTxt = if (cp.target) |*t| resolvedTexLinkName(ctx.d, t) else "unbound";
                UiKit.labeledRow("Target", false);
                zgui.textColored(if (cp.target != null and !cp.target.?.isInvalid) C.text else C.err, "{s}", .{tgtTxt});
                if (cp.target != null) {
                    zgui.sameLine(.{ .spacing = 6.0 });
                    if (zgui.smallButton("x##tgt")) {
                        cp.target = null;
                        changed = true;
                    }
                }
                zgui.separator();
                zgui.textColored(C.muted, "Layers ({d}/{d}):", .{ cp.layers.len, rc.MAX_COMPOSITE_LAYERS });

                var removeIdx: ?usize = null;
                var swapPair: ?[2]usize = null;
                for (cp.layers.slice(), 0..) |*layer, li| {
                    zgui.pushIntId(@intCast(li));
                    defer zgui.popId();
                    zgui.textColored(if (layer.source.isInvalid) C.err else C_TEX, "Layer {d}: {s}", .{ li, resolvedTexLinkName(ctx.d, &layer.source) });
                    if (li > 0) {
                        zgui.sameLine(.{ .spacing = 6.0 });
                        if (zgui.smallButton("^")) swapPair = .{ li - 1, li };
                    }
                    if (li + 1 < cp.layers.len) {
                        zgui.sameLine(.{ .spacing = 4.0 });
                        if (zgui.smallButton("v")) swapPair = .{ li, li + 1 };
                    }
                    zgui.sameLine(.{ .spacing = 6.0 });
                    if (zgui.smallButton("x")) removeIdx = li;

                    var rect = [4]f32{ layer.areaX, layer.areaY, layer.areaWidth, layer.areaHeight };
                    UiKit.labeledRow("X Y W H", false);
                    zgui.setNextItemWidth(-1.0);
                    if (zgui.dragScalarN("##rect", [4]f32, .{ .v = &rect, .speed = 0.01, .min = 0.0, .max = 1.0 })) {
                        layer.areaX = rect[0];
                        layer.areaY = rect[1];
                        layer.areaWidth = rect[2];
                        layer.areaHeight = rect[3];
                        changed = true;
                    }
                    UiKit.labeledRow("Opacity", false);
                    zgui.setNextItemWidth(90.0);
                    changed = zgui.dragScalar("##op", f32, .{ .v = &layer.opacity, .speed = 0.02, .min = 0.0, .max = 1.0 }) or changed;
                    zgui.sameLine(.{ .spacing = 8.0 });
                    changed = zgui.checkbox("Stretch", .{ .v = &layer.stretch }) or changed;
                    zgui.separator();
                }
                if (swapPair) |spPair| {
                    cp.layers.swap(@intCast(spPair[0]), @intCast(spPair[1]));
                    changed = true;
                }
                if (removeIdx) |ri| {
                    cp.layers.removeInOrder(@intCast(ri));
                    changed = true;
                }
            },
        }

        if (changed) ctx.q.append(.{ .updatePass = .{ .id = pid, .item = tmp } });
    }

    fn drawWinInspector(ctx: *Ctx, wid: ic.WindowId) void {
        if (!ctx.d.windowNodes.isKeyValid(wid)) return;
        const orig = ctx.d.windowNodes.getConstPtrByKeySave(wid) orelse return;
        var tmp = orig.*;
        var changed = false;

        UiKit.labeledRow("Title", false);
        zgui.textColored(C.text, "{s}", .{orig.name.get()});
        UiKit.labeledRow("Extent", false);
        zgui.textColored(C.muted, "{d} x {d}", .{ orig.width, orig.height });
        UiKit.labeledRow("OS Window", false);
        zgui.textColored(if (orig.open) C.ok else C_DORMANT, "{s}", .{if (orig.open) "Open" else "Closed (Dormant)"});

        zgui.separator();
        zgui.textColored(C.muted, "Camera Areas ({d}/{d}):", .{ tmp.cameraAreas.len, rc.MAX_CAMERA_AREAS });
        if (UiKit.accentButton("Copy Rects from MIX", true, C_MIX)) {
            if (copyRectsFromTargetingMix(ctx.d, wid, &tmp)) changed = true;
        }
        if (tmp.cameraAreas.len < rc.MAX_CAMERA_AREAS) {
            zgui.sameLine(.{ .spacing = 6.0 });
            if (zgui.button("+ Area", .{})) {
                const defCam: ?ic.CameraId = if (ctx.d.cameraNodes.getLen() > 0) ctx.d.cameraNodes.getKeyByIndex(0) else null;
                tmp.cameraAreas.append(.{ .cameraId = defCam }) catch {};
                changed = true;
            }
        }

        var removeIdx: ?usize = null;
        for (tmp.cameraAreas.slice(), 0..) |*area, ai| {
            zgui.pushIntId(@intCast(ai));
            defer zgui.popId();
            zgui.textColored(C.text, "Area {d}", .{ai});
            zgui.sameLine(.{ .spacing = 8.0 });
            if (zgui.smallButton("x")) removeIdx = ai;

            // Camera dropdown
            UiKit.labeledRow("Camera", false);
            var cPrevBuf: [36:0]u8 = @splat(0);
            const cPrev: [:0]const u8 = if (area.cameraId) |cid| blk: {
                if (ctx.d.cameraNodes.getConstPtrByKeySave(cid)) |c| {
                    const s = c.name.get();
                    const n = @min(s.len, 35);
                    @memcpy(cPrevBuf[0..n], s[0..n]);
                    break :blk cPrevBuf[0..n :0];
                }
                break :blk "<none>";
            } else "<none>";

            zgui.setNextItemWidth(-1.0);
            if (zgui.beginCombo("##cam", .{ .preview_value = cPrev })) {
                defer zgui.endCombo();
                if (zgui.selectable("<none>", .{ .selected = area.cameraId == null }) and area.cameraId != null) {
                    area.cameraId = null;
                    changed = true;
                }
                for (ctx.d.cameraNodes.getConstItems(), 0..) |*c, ci| {
                    const cid = ctx.d.cameraNodes.getKeyByIndex(@intCast(ci));
                    var cb: [36:0]u8 = @splat(0);
                    const s = c.name.get();
                    const n = @min(s.len, 35);
                    @memcpy(cb[0..n], s[0..n]);
                    if (zgui.selectable(cb[0..n :0], .{ .selected = area.cameraId == cid }) and area.cameraId != cid) {
                        area.cameraId = cid;
                        changed = true;
                    }
                }
            }

            var rect = [4]f32{ area.areaX, area.areaY, area.areaWidth, area.areaHeight };
            UiKit.labeledRow("X Y W H", false);
            zgui.setNextItemWidth(-1.0);
            if (zgui.dragScalarN("##arect", [4]f32, .{ .v = &rect, .speed = 0.01, .min = 0.0, .max = 1.0 })) {
                area.areaX = rect[0];
                area.areaY = rect[1];
                area.areaWidth = rect[2];
                area.areaHeight = rect[3];
                changed = true;
            }
            zgui.separator();
        }
        if (removeIdx) |ri| {
            tmp.cameraAreas.removeInOrder(@intCast(ri));
            changed = true;
        }
        if (changed) ctx.q.append(.{ .updateWindow = .{ .id = wid, .item = tmp } });
    }

    fn copyRectsFromTargetingMix(data: *const Data, wid: ic.WindowId, outWin: *rgt.WindowNode) bool {
        const swRoot: rgt.TexRoot = .{ .swapchain = wid };
        for (data.passNodes.getConstItems()) |*pass| {
            if (pass.kind != .composite) continue;
            const cp = &pass.kind.composite;
            const tgt = cp.target orelse continue;
            const res = tgt.resolvedRes orelse continue;
            if (!res.eql(swRoot) or cp.layers.len == 0) continue;

            const defCam: ?ic.CameraId = if (data.cameraNodes.getLen() > 0) data.cameraNodes.getKeyByIndex(0) else null;
            var nextAreas: FixedList(rgt.CameraArea, rc.MAX_CAMERA_AREAS) = .{};
            const count = @min(cp.layers.len, rc.MAX_CAMERA_AREAS);
            for (0..count) |i| {
                const l = cp.layers.buffer[i];
                const keepCam = if (i < outWin.cameraAreas.len) outWin.cameraAreas.buffer[i].cameraId else defCam;
                nextAreas.appendAssumeCapacity(.{
                    .cameraId = keepCam,
                    .areaX = l.areaX,
                    .areaY = l.areaY,
                    .areaWidth = l.areaWidth,
                    .areaHeight = l.areaHeight,
                });
            }
            outWin.cameraAreas = nextAreas;
            return true;
        }
        return false;
    }

    // --- Wiring Commit / Disconnect / Compatibility (delegates strictly to RenderGraphEditorSys) ---

    fn canConnectPorts(ctx: *const Ctx, outPort: PortKind, inPort: PortKind) bool {
        if (!outPort.isOutput() or !inPort.isInput()) return false;
        switch (inPort) {
            .passIn => |pin| {
                const p = ctx.d.passNodes.getConstPtrByKeySave(pin.passId) orelse return false;
                if (p.kind != .shader) return false;
                const defId = p.kind.shader.passDefId orelse return false;
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(defId) orelse return false;
                const sk = findSlotKind(slots, pin.slot) orelse return false;
                if (rgt.slotDomain(sk) == .buf) {
                    const src = portToBufSource(ctx.d, outPort) orelse return false;
                    return Sys.canLinkBuf(ctx.d, ctx.speData, src, pin.passId, pin.slot);
                } else {
                    const src = portToTexSource(outPort) orelse return false;
                    return Sys.canLinkTex(ctx.d, ctx.speData, src, pin.passId, pin.slot, false);
                }
            },
            .compTargetIn => |pid| {
                const src = portToTexSource(outPort) orelse return false;
                return Sys.canLinkTex(ctx.d, ctx.speData, src, pid, null, false);
            },
            .compLayerIn => |cl| {
                const src = portToTexSource(outPort) orelse return false;
                return Sys.canLinkTex(ctx.d, ctx.speData, src, cl.passId, null, true);
            },
            .compAddLayer => |pid| {
                const p = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse return false;
                if (p.kind != .composite or p.kind.composite.layers.len >= rc.MAX_COMPOSITE_LAYERS) return false;
                const src = portToTexSource(outPort) orelse return false;
                return Sys.canLinkTex(ctx.d, ctx.speData, src, pid, null, true);
            },
            else => return false,
        }
    }

    fn commitWire(ctx: *Ctx, outPort: PortKind, inPort: PortKind) void {
        switch (inPort) {
            .passIn => |pin| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(pin.passId) orelse return;
                if (orig.kind != .shader) return;
                var tmp = orig.*;
                const sp = &tmp.kind.shader;
                const defId = sp.passDefId orelse return;
                const slots = ctx.speData.cachedSlots.getConstPtrByKeySave(defId) orelse return;
                const sk = findSlotKind(slots, pin.slot) orelse return;

                const payload: rgt.PassLink.Payload = if (rgt.slotDomain(sk) == .buf)
                    .{ .buf = .{ .source = portToBufSource(ctx.d, outPort) orelse return } }
                else
                    .{ .tex = .{ .source = portToTexSource(outPort) orelse return } };

                if (sp.findLinkMut(pin.slot)) |existing| {
                    existing.payload = payload;
                } else {
                    sp.links.append(.{ .targetSlot = pin.slot, .payload = payload }) catch return;
                }
                ctx.q.append(.{ .updatePass = .{ .id = pin.passId, .item = tmp } });
            },
            .compTargetIn => |pid| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse return;
                if (orig.kind != .composite) return;
                var tmp = orig.*;
                tmp.kind.composite.target = .{ .source = portToTexSource(outPort) orelse return };
                ctx.q.append(.{ .updatePass = .{ .id = pid, .item = tmp } });
            },
            .compLayerIn => |cl| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(cl.passId) orelse return;
                if (orig.kind != .composite or cl.layerIdx >= orig.kind.composite.layers.len) return;
                var tmp = orig.*;
                tmp.kind.composite.layers.buffer[cl.layerIdx].source = .{ .source = portToTexSource(outPort) orelse return };
                ctx.q.append(.{ .updatePass = .{ .id = cl.passId, .item = tmp } });
            },
            .compAddLayer => |pid| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse return;
                if (orig.kind != .composite or orig.kind.composite.layers.len >= rc.MAX_COMPOSITE_LAYERS) return;
                var tmp = orig.*;
                tmp.kind.composite.layers.append(.{ .source = .{ .source = portToTexSource(outPort) orelse return } }) catch return;
                ctx.q.append(.{ .updatePass = .{ .id = pid, .item = tmp } });
            },
            else => {},
        }
    }

    fn disconnectInputPort(ctx: *Ctx, inPort: PortKind) void {
        switch (inPort) {
            .passIn => |pin| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(pin.passId) orelse return;
                if (orig.kind != .shader) return;
                var tmp = orig.*;
                removeShaderLink(&tmp.kind.shader, pin.slot);
                ctx.q.append(.{ .updatePass = .{ .id = pin.passId, .item = tmp } });
            },
            .compTargetIn => |pid| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse return;
                if (orig.kind != .composite or orig.kind.composite.target == null) return;
                var tmp = orig.*;
                tmp.kind.composite.target = null;
                ctx.q.append(.{ .updatePass = .{ .id = pid, .item = tmp } });
            },
            .compLayerIn => |cl| {
                const orig = ctx.d.passNodes.getConstPtrByKeySave(cl.passId) orelse return;
                if (orig.kind != .composite or cl.layerIdx >= orig.kind.composite.layers.len) return;
                var tmp = orig.*;
                tmp.kind.composite.layers.removeInOrder(cl.layerIdx);
                ctx.q.append(.{ .updatePass = .{ .id = cl.passId, .item = tmp } });
            },
            else => {},
        }
    }

    fn portToBufSource(data: *const Data, outPort: PortKind) ?rgt.BufSource {
        return switch (outPort) {
            .resOut => |r| switch (r) {
                .buf => |bid| .{ .root = bid },
                .cam => |cid| if (data.cameraNodes.getConstPtrByKeySave(cid)) |c| .{ .root = c.bufId } else null,
                else => null,
            },
            .passOut => |p| .{ .passOut = .{ .passId = p.passId, .slot = p.slot } },
            else => null,
        };
    }

    fn portToTexSource(outPort: PortKind) ?rgt.TexSource {
        return switch (outPort) {
            .resOut => |r| switch (r) {
                .tex => |tid| .{ .root = .{ .tex = tid } },
                .win => |wid| .{ .root = .{ .swapchain = wid } },
                else => null,
            },
            .passOut => |p| .{ .passOut = .{ .passId = p.passId, .slot = p.slot } },
            else => null,
        };
    }

    // --- Spawn Helpers (Toolbar +Buf / +Tex / +Cam / +Pass / +Mix / +Win) ---

    fn spawnCenterWorld(ctx: *const Ctx) [2]f32 {
        const cx = (ctx.canvasSize[0] * 0.5 - ctx.st.pan[0]) / ctx.st.zoom - 80.0;
        const cy = (ctx.canvasSize[1] * 0.5 - ctx.st.pan[1]) / ctx.st.zoom - 30.0;
        return .{ @round(cx), @round(cy) };
    }

    fn registerSpawnPos(st: *RenderGraphEditorUiData, ref: NodeRef, pos: [2]f32) void {
        st.nodePos[ref.kindIdx()][ref.raw()] = pos;
        st.hasPos[ref.kindIdx()][ref.raw()] = true;
        st.folded[ref.kindIdx()][ref.raw()] = false;
        st.selected = ref;
    }

    fn spawnBuf(ctx: *Ctx) void {
        const id = ctx.idAlloc.bufVirtualPool.reserve() catch return;
        const name = Sys.makeUniqueName(ctx.d, .buf, "Buffer");
        ctx.q.append(.{ .createBuf = .{ .id = id, .item = .{ .name = name } } });
        registerSpawnPos(ctx.st, .{ .buf = id }, spawnCenterWorld(ctx));
    }

    fn spawnTex(ctx: *Ctx) void {
        const id = ctx.idAlloc.texVirtualPool.reserve() catch return;
        const name = Sys.makeUniqueName(ctx.d, .tex, "Texture");
        ctx.q.append(.{ .createTex = .{ .id = id, .item = .{ .name = name } } });
        registerSpawnPos(ctx.st, .{ .tex = id }, spawnCenterWorld(ctx));
    }

    fn spawnCam(ctx: *Ctx) void {
        const cid = ctx.idAlloc.cameraPool.reserve() catch return;
        const bid = ctx.idAlloc.bufVirtualPool.reserve() catch {
            ctx.idAlloc.cameraPool.deferFree(cid);
            return;
        };
        const name = Sys.makeUniqueName(ctx.d, .cam, "Camera");
        ctx.q.append(.{ .createCamera = .{ .id = cid, .item = .{ .name = name, .bufId = bid } } });
        registerSpawnPos(ctx.st, .{ .cam = cid }, spawnCenterWorld(ctx));
    }

    fn spawnPass(ctx: *Ctx, isMix: bool) void {
        const pid = ctx.idAlloc.passNodePool.reserve() catch return;
        const name = Sys.makeUniqueName(ctx.d, .pass, if (isMix) "Mix" else "Pass");
        const defId: ?ic.PassDefId = if (ctx.speData.passDefs.getLen() > 0) ctx.speData.passDefs.getKeyByIndex(0) else null;
        const node: rgt.PassNode = if (isMix)
            .{ .name = name, .kind = .{ .composite = .{} } }
        else
            .{ .name = name, .kind = .{ .shader = .{ .passDefId = defId } } };
        ctx.q.append(.{ .createPass = .{ .id = pid, .item = node } });
        registerSpawnPos(ctx.st, .{ .pass = pid }, spawnCenterWorld(ctx));
    }

    fn spawnWin(ctx: *Ctx) void {
        var titleBuf: [30]u8 = undefined;
        const titleTxt = std.fmt.bufPrint(&titleBuf, "Render Window {d}", .{ctx.st.nextWinIdx}) catch "Render Window";
        ctx.st.nextWinIdx += 1;
        var ev = WindowQueue.AddWindowEvent{
            .title = .{},
            .kind = .render,
            .w = 880,
            .h = 495,
            .x = 120 + @as(c_int, @intCast((ctx.st.nextWinIdx % 5) * 32)),
            .y = 100 + @as(c_int, @intCast((ctx.st.nextWinIdx % 5) * 32)),
            .resize = true,
        };
        ev.title.fill(titleTxt);
        ctx.wq.append(.{ .addWindow = ev });
    }

    // --- Auto-Layout & Fit View (Option G1 3-Lane Placement + Generic Fallback) ---

    const SeedPos = struct { name: []const u8, x: f32, y: f32 };
    const SEED_LAYOUT = [_]SeedPos{
        // Shared global inputs (far left)
        .{ .name = "MainCam", .x = 24, .y = 28 },
        .{ .name = "DebugCam", .x = 24, .y = 96 },
        .{ .name = "EntitySB", .x = 24, .y = 174 },
        // Lane 1: RayMarch -> Main Window -> MainMix
        .{ .name = "TestTileTex", .x = 215, .y = 14 },
        .{ .name = "ReadbackSB", .x = 215, .y = 76 },
        .{ .name = "RayMarchTex", .x = 215, .y = 138 },
        .{ .name = "CompRayMarch", .x = 425, .y = 24 },
        .{ .name = "Main Window", .x = 955, .y = 14 },
        .{ .name = "MainMix", .x = 1185, .y = 32 },
        // Lane 2: QuantComp -> QuantGrid -> EditorGrid -> DepthView -> DepthMix
        .{ .name = "QuantIndirectSB", .x = 215, .y = 250 },
        .{ .name = "QuantComp", .x = 425, .y = 234 },
        .{ .name = "GridTex", .x = 425, .y = 344 },
        .{ .name = "GridDepthTex", .x = 425, .y = 404 },
        .{ .name = "QuantGridMain", .x = 650, .y = 215 },
        .{ .name = "DebugGridTex", .x = 425, .y = 488 },
        .{ .name = "DebugGridDepthTex", .x = 425, .y = 548 },
        .{ .name = "QuantGridDebug", .x = 650, .y = 440 },
        .{ .name = "EditorGridGridDebug", .x = 900, .y = 440 },
        .{ .name = "DepthViewTex", .x = 650, .y = 648 },
        .{ .name = "DepthView", .x = 900, .y = 610 },
        .{ .name = "Depth Window", .x = 920, .y = 765 },
        .{ .name = "DepthMix", .x = 1185, .y = 645 },
        // Lane 3: QuantPlane + FrustumView + EditorGrid -> DebugQuad
        .{ .name = "PlaneTex", .x = 425, .y = 738 },
        .{ .name = "PlaneDepthTex", .x = 425, .y = 798 },
        .{ .name = "QuantPlaneMain", .x = 650, .y = 735 },
        .{ .name = "DebugPlaneTex", .x = 425, .y = 922 },
        .{ .name = "DebugPlaneDepthTex", .x = 425, .y = 982 },
        .{ .name = "QuantPlaneDebug", .x = 650, .y = 930 },
        .{ .name = "FrustumView", .x = 900, .y = 905 },
        .{ .name = "EditorGridPlaneDebug", .x = 900, .y = 1085 },
        // Debug Window parked top-left adjacent to DebugQuad
        .{ .name = "Debug Window", .x = 1185, .y = 240 },
        .{ .name = "DebugQuad", .x = 1185, .y = 318 },
    };

    fn lookupSeedPos(name: []const u8) ?[2]f32 {
        for (SEED_LAYOUT) |sp| {
            if (std.mem.eql(u8, sp.name, name)) return .{ sp.x, sp.y };
        }
        return null;
    }

    fn applyAutoLayout(ctx: *Ctx) void {
        const st = ctx.st;
        st.hasPos = @splat(@splat(false));
        var extraY: f32 = 1170.0;
        placeKindAuto(ctx, .cam, &extraY);
        placeKindAuto(ctx, .buf, &extraY);
        placeKindAuto(ctx, .tex, &extraY);
        placeKindAuto(ctx, .pass, &extraY);
        placeKindAuto(ctx, .win, &extraY);
    }

    fn placeKindAuto(ctx: *Ctx, comptime kind: NodeKind, extraY: *f32) void {
        const m = Sys.mapConst(ctx.d, kind);
        for (m.getConstItems(), 0..) |*item, i| {
            if (kind == .buf and item.origin == .camera) continue;
            const key = m.getKeyByIndex(@intCast(i));
            const ref = makeNodeRef(kind, key);
            if (lookupSeedPos(item.name.get())) |p| {
                ctx.st.nodePos[ref.kindIdx()][ref.raw()] = p;
            } else {
                const depthCol: f32 = if (kind == .pass) blk: {
                    const d = if (ctx.d.passDerived.getConstPtrByKeySave(key)) |pd| (pd.depth orelse 0) else 0;
                    break :blk 425.0 + @as(f32, @floatFromInt(d)) * 240.0;
                } else if (kind == .win) 1185.0 else 24.0;
                ctx.st.nodePos[ref.kindIdx()][ref.raw()] = .{ depthCol, extraY.* };
                extraY.* += 70.0;
            }
            ctx.st.hasPos[ref.kindIdx()][ref.raw()] = true;
        }
    }

    fn ensurePositionsForNewNodes(ctx: *Ctx) void {
        var extraY: f32 = 1170.0;
        var spawnIdx: f32 = 0.0;
        inline for (std.enums.values(NodeKind)) |k| {
            const m = Sys.mapConst(ctx.d, k);
            for (m.getConstItems(), 0..) |*item, i| {
                if (k == .buf and item.origin == .camera) continue;
                const ref = makeNodeRef(k, m.getKeyByIndex(@intCast(i)));
                if (!ctx.st.hasPos[ref.kindIdx()][ref.raw()]) {
                    if (lookupSeedPos(item.name.get())) |p| {
                        ctx.st.nodePos[ref.kindIdx()][ref.raw()] = p;
                    } else if (ctx.st.layoutInitialized and ctx.canvasSize[0] > 60.0 and ctx.canvasSize[1] > 60.0) {
                        const c = spawnCenterWorld(ctx);
                        ctx.st.nodePos[ref.kindIdx()][ref.raw()] = .{ c[0] + spawnIdx * 24.0, c[1] + spawnIdx * 24.0 };
                        spawnIdx += 1.0;
                    } else {
                        ctx.st.nodePos[ref.kindIdx()][ref.raw()] = .{ 24.0, extraY };
                        extraY += 70.0;
                    }
                    ctx.st.hasPos[ref.kindIdx()][ref.raw()] = true;
                }
            }
        }
    }

    fn fitView(ctx: *Ctx) void {
        if (ctx.canvasSize[0] < 60.0 or ctx.canvasSize[1] < 60.0) return;
        var minX: f32 = std.math.inf(f32);
        var minY: f32 = std.math.inf(f32);
        var maxX: f32 = -std.math.inf(f32);
        var maxY: f32 = -std.math.inf(f32);
        var any = false;

        inline for (std.enums.values(NodeKind)) |k| {
            const m = Sys.mapConst(ctx.d, k);
            for (m.getConstItems(), 0..) |*item, i| {
                if (k == .buf and item.origin == .camera) continue;
                const ref = makeNodeRef(k, m.getKeyByIndex(@intCast(i)));
                if (!ctx.st.hasPos[ref.kindIdx()][ref.raw()]) continue;
                const p = ctx.st.nodePos[ref.kindIdx()][ref.raw()];
                const estW: f32 = 185.0;
                const estH: f32 = if (ctx.st.folded[ref.kindIdx()][ref.raw()]) 32.0 else if (k == .pass) 150.0 else 52.0;
                minX = @min(minX, p[0]);
                minY = @min(minY, p[1]);
                maxX = @max(maxX, p[0] + estW);
                maxY = @max(maxY, p[1] + estH);
                any = true;
            }
        }
        if (!any) return;
        const gw = @max(120.0, maxX - minX);
        const gh = @max(120.0, maxY - minY);
        const pad: f32 = 32.0;
        const zx = (ctx.canvasSize[0] - pad * 2.0) / gw;
        const zy = (ctx.canvasSize[1] - pad * 2.0) / gh;
        ctx.st.zoom = @round(std.math.clamp(@min(1.0, @min(zx, zy)), 0.30, 1.0) * 100.0) / 100.0;
        ctx.st.pan[0] = @round((ctx.canvasSize[0] - gw * ctx.st.zoom) * 0.5 - minX * ctx.st.zoom);
        ctx.st.pan[1] = @round((ctx.canvasSize[1] - gh * ctx.st.zoom) * 0.5 - minY * ctx.st.zoom);
    }

    // --- Sizing, Pill, Hit-Test, Color & Label Helpers ---

    fn textW1x(txt: []const u8) f32 {
        return zgui.calcTextSize(txt, .{})[0];
    }

    fn textWAt(txt: []const u8, size: f32) f32 {
        return zgui.calcTextSize(txt, .{})[0] * (size / @max(1.0, zgui.getFontSize()));
    }

    fn scaledPillW(txt: []const u8, z: f32) f32 {
        return @round((textW1x(txt) * 0.72 + 11.0) * z);
    }

    fn drawScaledPill(dl: zgui.DrawList, pos: [2]f32, h: f32, txt: []const u8, accent: [4]f32, alpha: f32, z: f32, hideText: bool, strong: bool) f32 {
        const w = scaledPillW(txt, z);
        const rnd = @max(2.0, 3.0 * z);
        dl.addRectFilled(.{ .pmin = pos, .pmax = .{ pos[0] + w, pos[1] + h }, .col = UiKit.col(UiKit.mix(C.card, accent, if (strong) 0.62 else 0.38), alpha), .rounding = rnd });
        dl.addRectFilled(.{ .pmin = .{ pos[0] + 1.0, pos[1] + 1.0 }, .pmax = .{ pos[0] + w - 1.0, pos[1] + h - 1.0 }, .col = UiKit.col(UiKit.mix(C.card, accent, if (strong) 0.24 else 0.14), alpha), .rounding = @max(1.0, rnd - 1.0) });
        if (!hideText) {
            const pFs = @round(std.math.clamp(UiKit.FONT_SIZE * 0.70 * z, 7.0, 18.0));
            const tw = textWAt(txt, pFs);
            UiKit.textSized(dl, .{ pos[0] + @max(2.0, (w - tw) * 0.5), @round(pos[1] + (h - pFs) * 0.5) }, pos[0] + w, txt, UiKit.col(accent, alpha), pFs);
        }
        return w;
    }

    fn computeCardWorldWidth(ctx: *const Ctx, ref: NodeRef, folded: bool, showBody: bool) f32 {
        const pillW = textW1x(nodePillText(ctx, ref)) * 0.74 + 14.0;
        const nameW = textW1x(nodeName(ctx.d, ref));
        var badgeW: f32 = 0.0;
        if (ctx.st.pinned != null and ctx.st.pinned.?.eql(ref)) badgeW += 36.0;
        const nSt = nodeStatus(ctx.d, ref);
        if (nSt == .dormant) badgeW += (if (ref == .win) 54.0 else 40.0) else if (nSt == .invalid and ref == .pass) badgeW += 38.0 else if (ref == .pass and ctx.st.view.counts) badgeW += 32.0 else if (isExternalNode(ctx.d, ref)) badgeW += 36.0;

        if (ctx.st.view.nodeDetails and ref == .pass) {
            const p = ctx.d.passNodes.getConstPtrByKey(ref.pass);
            if (p.kind == .shader and @abs(p.kind.shader.renderScaling - 1.0) > 0.001) badgeW += 38.0;
        }

        var maxW = pillW + nameW + badgeW + 28.0;
        if (!folded and showBody) {
            if (ref != .pass) {
                var lb: [48]u8 = undefined;
                var rb: [32]u8 = undefined;
                const pair = resourceDetailStrings(ctx.d, ref, &lb, &rb);
                maxW = @max(maxW, (textW1x(pair.left) + textW1x(pair.right)) * 0.82 + 34.0);
            } else {
                const pass = ctx.d.passNodes.getConstPtrByKey(ref.pass);
                switch (pass.kind) {
                    .shader => |*sp| {
                        if (ctx.st.view.nodeDetails and hasDistinctPassDefName(ctx, pass, sp)) {
                            const defName = ctx.speData.passDefs.getConstPtrByKey(sp.passDefId.?).name.get();
                            maxW = @max(maxW, (textW1x("def: ") + textW1x(defName)) * 0.82 + 24.0);
                        }
                        if (sp.passDefId) |defId| {
                            if (ctx.speData.cachedSlots.getConstPtrByKeySave(defId)) |slots| {
                                for (slots.slots.constSlice()) |*slot| {
                                    var rw = 26.0 + textW1x(slot.name.get());
                                    if (ctx.st.view.slotBindings) {
                                        const bTxt = if (sp.findLink(slot.key)) |l| resolvedLinkName(ctx.d, l) else "?";
                                        rw += 14.0 + textW1x(bTxt) * 0.82;
                                    }
                                    if (rw > maxW) maxW = rw;
                                }
                            }
                        }
                    },
                    .composite => |*cp| {
                        var tw = 26.0 + textW1x("Target");
                        if (ctx.st.view.slotBindings) {
                            const bTxt = if (cp.target) |*t| resolvedTexLinkName(ctx.d, t) else "?";
                            tw += 14.0 + textW1x(bTxt) * 0.82;
                        }
                        maxW = @max(maxW, tw);
                        for (cp.layers.constSlice(), 0..) |*layer, li| {
                            var lb: [16]u8 = undefined;
                            const lLbl = std.fmt.bufPrint(&lb, "Layer {d}", .{li}) catch "Layer";
                            var rw = 26.0 + textW1x(lLbl);
                            if (ctx.st.view.slotBindings) rw += 14.0 + textW1x(resolvedTexLinkName(ctx.d, &layer.source)) * 0.82;
                            if (rw > maxW) maxW = rw;
                        }
                    },
                }
            }
        }
        return @round(std.math.clamp(maxW, 112.0, 320.0));
    }

    fn hitTestSocket(ctx: *const Ctx, mp: [2]f32) ?*const SocketEntry {
        const hitR = @max(7.0, 8.5 * ctx.st.zoom);
        const hitR2 = hitR * hitR;
        var i: usize = ctx.frame.sockets.len;
        while (i > 0) {
            i -= 1;
            const s = &ctx.frame.sockets.buffer[i];
            const dx = mp[0] - s.pos[0];
            const dy = mp[1] - s.pos[1];
            if (dx * dx + dy * dy <= hitR2) return s;
        }
        return null;
    }

    fn hitTestCard(ctx: *const Ctx, mp: [2]f32) ?*const CardRect {
        // Check selected card first (drawn on top)
        if (ctx.st.selected) |sel| {
            for (ctx.frame.cards.constSlice()) |*c| {
                if (c.ref.eql(sel) and mp[0] >= c.pMin[0] and mp[0] <= c.pMax[0] and mp[1] >= c.pMin[1] and mp[1] <= c.pMax[1]) return c;
            }
        }
        var i: usize = ctx.frame.cards.len;
        while (i > 0) {
            i -= 1;
            const c = &ctx.frame.cards.buffer[i];
            if (mp[0] >= c.pMin[0] and mp[0] <= c.pMax[0] and mp[1] >= c.pMin[1] and mp[1] <= c.pMax[1]) return c;
        }
        return null;
    }

    fn findSocketPos(ctx: *const Ctx, port: PortKind) ?[2]f32 {
        for (ctx.frame.sockets.constSlice()) |*s| {
            if (s.port.eql(port)) return s.pos;
        }
        return null;
    }

    fn findWireSocketPos(ctx: *const Ctx, port: PortKind, node: NodeRef, isInput: bool) ?[2]f32 {
        if (findSocketPos(ctx, port)) |p| return p;
        if (node == .pass) {
            const fb: PortKind = if (isInput) .{ .foldIn = node.pass } else .{ .foldOut = node.pass };
            return findSocketPos(ctx, fb);
        }
        return null;
    }

    fn socketBelongsToCard(port: PortKind, ref: NodeRef) bool {
        return switch (port) {
            .resOut => |r| r.eql(ref),
            .passIn => |p| ref == .pass and ref.pass == p.passId,
            .passOut => |p| ref == .pass and ref.pass == p.passId,
            .compTargetIn => |pid| ref == .pass and ref.pass == pid,
            .compLayerIn => |cl| ref == .pass and ref.pass == cl.passId,
            .compAddLayer => |pid| ref == .pass and ref.pass == pid,
            .foldIn => |pid| ref == .pass and ref.pass == pid,
            .foldOut => |pid| ref == .pass and ref.pass == pid,
        };
    }

    fn hasOutgoingWireFrom(ctx: *const Ctx, port: PortKind) bool {
        for (ctx.frame.wires.constSlice()) |*w| {
            if (w.fromPort.eql(port)) return true;
        }
        return false;
    }

    fn hasWireToNode(ctx: *const Ctx, ref: NodeRef) bool {
        for (ctx.frame.wires.constSlice()) |*w| {
            if (w.toNode.eql(ref)) return true;
        }
        return false;
    }

    fn hasWireFromNode(ctx: *const Ctx, ref: NodeRef) bool {
        for (ctx.frame.wires.constSlice()) |*w| {
            if (w.fromNode.eql(ref)) return true;
        }
        return false;
    }

    fn satCol(ctx: *const Ctx, c: [4]f32) [4]f32 {
        return UiKit.saturate(c, ctx.st.view.saturationPct / 100.0);
    }

    fn nodeAccent(ctx: *const Ctx, ref: NodeRef) [4]f32 {
        return switch (ref) {
            .cam => C_UB,
            .buf => |bid| if (ctx.d.bufDefs.getConstPtrByKeySave(bid)) |b| (if (b.typ == .Uniform) C_UB else C_SB) else C_SB,
            .tex => |tid| if (ctx.d.texDefs.getConstPtrByKeySave(tid)) |t| (if (rgt.isDepthFormat(t.format)) C_DEPTH else C_TEX) else C_TEX,
            .win => C_WIN,
            .pass => |pid| blk: {
                const p = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse break :blk C_COMP;
                break :blk switch (p.kind) {
                    .composite => C_MIX,
                    .shader => |*sp| if (sp.passDefId) |did| (if (ctx.speData.passDefs.getConstPtrByKeySave(did)) |pd| switch (pd.exec) {
                        .compute => C_COMP,
                        .mesh => C_MESH,
                        .taskMesh => C_TASK,
                        .vertex => C_VERT,
                    } else C_COMP) else C.err,
                };
            },
        };
    }

    fn nodePillText(ctx: *const Ctx, ref: NodeRef) []const u8 {
        return switch (ref) {
            .cam => "CAM",
            .buf => |bid| if (ctx.d.bufDefs.getConstPtrByKeySave(bid)) |b| switch (b.typ) {
                .Uniform => "UB",
                .Indirect => "IND",
                else => "SB",
            } else "BUF",
            .tex => |tid| if (ctx.d.texDefs.getConstPtrByKeySave(tid)) |t| (if (rgt.isDepthFormat(t.format)) "DEP" else "TEX") else "TEX",
            .win => "WIN",
            .pass => |pid| blk: {
                const p = ctx.d.passNodes.getConstPtrByKeySave(pid) orelse break :blk "PASS";
                break :blk switch (p.kind) {
                    .composite => "MIX",
                    .shader => |*sp| if (sp.passDefId) |did| (if (ctx.speData.passDefs.getConstPtrByKeySave(did)) |pd| switch (pd.exec) {
                        .compute => "COMP",
                        .mesh => "MESH",
                        .taskMesh => "T+M",
                        .vertex => "VTX",
                    } else "PASS") else "ERR",
                };
            },
        };
    }

    fn bufWireColor(ctx: *const Ctx, resolvedBuf: ?ic.BufVirtualId, slotKind: spe.SlotKind) [4]f32 {
        if (resolvedBuf) |bid| {
            if (ctx.d.bufDefs.getConstPtrByKeySave(bid)) |b| return if (b.typ == .Uniform) C_UB else C_SB;
        }
        return if (slotKind == .uniformBuf) C_UB else C_SB;
    }

    fn texWireColor(ctx: *const Ctx, resolvedTex: ?rgt.TexRoot, slotKind: spe.SlotKind) [4]f32 {
        if (resolvedTex) |root| {
            return switch (root) {
                .swapchain => C_WIN,
                .tex => |tid| if (ctx.d.texDefs.getConstPtrByKeySave(tid)) |t| (if (rgt.isDepthFormat(t.format)) C_DEPTH else C_TEX) else C_TEX,
            };
        }
        return if (slotKind == .depthStencilAtt) C_DEPTH else C_TEX;
    }

    fn slotKindLabel(kind: spe.SlotKind) []const u8 {
        return switch (kind) {
            .uniformBuf => "Uniform Buffer",
            .storageBuf => "Storage Buffer",
            .indirectBuf => "Indirect Buffer",
            .vertexBuf => "Vertex Buffer",
            .indexBuf => "Index Buffer",
            .texSampled => "Sampled Texture",
            .texStorage => "Storage Texture",
            .colorAtt => "Color Attachment",
            .depthStencilAtt => "Depth/Stencil Attachment",
        };
    }

    const DetailPair = struct { left: []const u8, right: []const u8 };

    fn resourceDetailStrings(data: *const Data, ref: NodeRef, lb: *[48]u8, rb: *[32]u8) DetailPair {
        return switch (ref) {
            .cam => |cid| blk: {
                const c = data.cameraNodes.getConstPtrByKey(cid);
                const r = std.fmt.bufPrint(rb, "FOV {d:.0}", .{c.fov}) catch "";
                break :blk .{ .left = "CameraData", .right = r };
            },
            .buf => |bid| blk: {
                const b = data.bufDefs.getConstPtrByKey(bid);
                const st = b.slangType.get();
                break :blk .{ .left = if (st.len > 0) st else @tagName(b.typ), .right = @tagName(b.share) };
            },
            .tex => |tid| blk: {
                const t = data.texDefs.getConstPtrByKey(tid);
                const r = if (t.fitPass) "fit" else (std.fmt.bufPrint(rb, "{d}x{d}", .{ t.width, t.height }) catch "");
                break :blk .{ .left = @tagName(t.format), .right = r };
            },
            .win => |wid| blk: {
                const w = data.windowNodes.getConstPtrByKey(wid);
                const l = std.fmt.bufPrint(lb, "{d}x{d}", .{ w.width, w.height }) catch "";
                const r = std.fmt.bufPrint(rb, "{d} area{s}", .{ w.cameraAreas.len, if (w.cameraAreas.len == 1) "" else "s" }) catch "";
                break :blk .{ .left = l, .right = r };
            },
            .pass => .{ .left = "", .right = "" },
        };
    }

    fn nodeName(data: *const Data, ref: NodeRef) []const u8 {
        return switch (ref) {
            .buf => |id| if (data.bufDefs.getConstPtrByKeySave(id)) |v| v.name.get() else "?",
            .tex => |id| if (data.texDefs.getConstPtrByKeySave(id)) |v| v.name.get() else "?",
            .cam => |id| if (data.cameraNodes.getConstPtrByKeySave(id)) |v| v.name.get() else "?",
            .pass => |id| if (data.passNodes.getConstPtrByKeySave(id)) |v| v.name.get() else "?",
            .win => |id| if (data.windowNodes.isKeyValid(id)) (if (data.windowNodes.getConstPtrByKeySave(id)) |v| v.name.get() else "?") else "?",
        };
    }

    fn nodeStatus(data: *const Data, ref: NodeRef) rgt.NodeStatus {
        return switch (ref) {
            .buf => |id| data.bufStatus.getByKeySave(id) orelse .dormant,
            .tex => |id| data.texStatus.getByKeySave(id) orelse .dormant,
            .cam => |id| data.camStatus.getByKeySave(id) orelse .dormant,
            .pass => |id| if (data.passDerived.getConstPtrByKeySave(id)) |pd| pd.status else .dormant,
            .win => |id| if (data.winStatus.isKeyValid(id)) (data.winStatus.getByKeySave(id) orelse .dormant) else .dormant,
        };
    }

    fn isExternalNode(data: *const Data, ref: NodeRef) bool {
        return switch (ref) {
            .buf => |id| if (data.bufDefs.getConstPtrByKeySave(id)) |b| b.origin == .external else false,
            .tex => |id| if (data.texDefs.getConstPtrByKeySave(id)) |t| t.origin == .external else false,
            else => false,
        };
    }

    fn bufOrCamRef(data: *const Data, bid: ic.BufVirtualId) NodeRef {
        for (data.cameraNodes.getConstItems(), 0..) |*c, i| {
            if (c.bufId == bid) return .{ .cam = data.cameraNodes.getKeyByIndex(@intCast(i)) };
        }
        return .{ .buf = bid };
    }

    fn resolvedLinkName(data: *const Data, lnk: *const rgt.PassLink) []const u8 {
        return switch (lnk.payload) {
            .buf => |b| if (b.resolvedRes) |bid| nodeName(data, bufOrCamRef(data, bid)) else "?",
            .tex => |*t| resolvedTexLinkName(data, t),
        };
    }

    fn resolvedTexLinkName(data: *const Data, t: *const rgt.TexLink) []const u8 {
        const res = t.resolvedRes orelse return "?";
        return switch (res) {
            .tex => |tid| nodeName(data, .{ .tex = tid }),
            .swapchain => |wid| nodeName(data, .{ .win = wid }),
        };
    }

    fn hasDistinctPassDefName(ctx: *const Ctx, pass: *const rgt.PassNode, sp: *const rgt.ShaderPassNode) bool {
        const defId = sp.passDefId orelse return false;
        const pd = ctx.speData.passDefs.getConstPtrByKeySave(defId) orelse return false;
        return !std.mem.eql(u8, pd.name.get(), pass.name.get());
    }

    fn findSlotKind(slots: *const spe.PassDefinitionSlots, key: spe.PassSlotKey) ?spe.SlotKind {
        for (slots.slots.constSlice()) |*s| {
            if (s.key.eql(key)) return s.kind;
        }
        return null;
    }

    fn removeShaderLink(sp: *rgt.ShaderPassNode, key: spe.PassSlotKey) void {
        var i: usize = sp.links.len;
        while (i > 0) {
            i -= 1;
            if (sp.links.buffer[i].targetSlot.eql(key)) {
                sp.links.removeInOrder(@intCast(i));
            }
        }
    }

    fn makeNodeRef(comptime kind: NodeKind, key: anytype) NodeRef {
        return switch (kind) {
            .buf => .{ .buf = key },
            .tex => .{ .tex = key },
            .cam => .{ .cam = key },
            .pass => .{ .pass = key },
            .win => .{ .win = key },
        };
    }

    fn refExists(data: *const Data, ref: NodeRef) bool {
        return switch (ref) {
            .buf => |id| data.bufDefs.isKeyUsed(id) and data.bufDefs.getConstPtrByKey(id).origin != .camera,
            .tex => |id| data.texDefs.isKeyUsed(id),
            .cam => |id| data.cameraNodes.isKeyUsed(id),
            .pass => |id| data.passNodes.isKeyUsed(id),
            .win => |id| data.windowNodes.isKeyValid(id) and data.windowNodes.isKeyUsed(id),
        };
    }

    fn pruneRefs(data: *const Data, st: *RenderGraphEditorUiData) void {
        inline for (.{ "selected", "pinned", "hovered", "dragNode" }) |f| {
            if (@field(st, f)) |r| {
                if (!refExists(data, r)) @field(st, f) = null;
            }
        }
    }
};
