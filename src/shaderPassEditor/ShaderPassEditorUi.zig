const ShaderPassQueue = @import("ShaderPassQueue.zig").ShaderPassQueue;
const IdAllocator = @import("../core/IdAllocator.zig").IdAllocator;
const RenderState = @import("../render/types/pass/RenderState.zig").RenderState;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const WindowData = @import("../window/WindowData.zig").WindowData;
const InputData = @import("../input/InputData.zig").InputData;
const spe = @import("ShaderPassEditor.zig");
const spt = @import("ShaderPassTypes.zig");
const ic = @import("../.configs/idConfig.zig");
const UiData = @import("../ui/Ui.zig").UiData;
const UiSys = @import("../ui/Ui.zig").UiSys;
const UiKit = @import("../ui/UiKit.zig");
const zgui = @import("zgui");
const std = @import("std");

const Data = spe.ShaderPassEditorData;
const Sys = spe.ShaderPassEditorSys;
const Kind = spe.Kind;
const ShaderStage = spt.ShaderStage;
const PassExecKind = spe.PassExecKind;
const SpecTag = std.meta.Tag(spe.ShaderInput.Spec);
const C = UiKit.C;

const MAX_KEY = @max(ic.ShaderInputId.MAX, @max(ic.ShaderId.MAX, ic.PassDefId.MAX));
const STAGE_COUNT = @typeInfo(ShaderStage).@"enum".field_names.len;
const F_CHAIN: u8 = 1 << 0;
const F_DRAWN: u8 = 1 << 1;
const COL_MIN_WEIGHT: f32 = 0.14;

const TITLES = [3][:0]const u8{ "SHADER INPUTS", "SHADERS & ACCESS", "PASS DEFINITIONS" };
const PLURAL = [3][]const u8{ "INPUTS", "SHADERS", "PASSES" };
const ADD_LABELS = [3][:0]const u8{ "+ Input", "+ Shader", "+ Pass" };
const ALL_LABELS = [3][:0]const u8{ "All Types", "All Stages", "All Kinds" };

const INPUT_COLORS = std.EnumArray(SpecTag, [4]f32).init(.{ .uniformBuf = UiKit.rgb(0x38BDF8), .storageBuf = UiKit.rgb(0xA78BFA), .tex = UiKit.rgb(0xF9A8D4) });
const STAGE_COLORS = std.EnumArray(ShaderStage, [4]f32).init(.{ .comp = UiKit.rgb(0x2DD4BF), .vert = UiKit.rgb(0xA5B4FC), .task = UiKit.rgb(0xE879F9), .meshWithTask = UiKit.rgb(0xFB923C), .meshNoTask = UiKit.rgb(0xFB923C), .frag = UiKit.rgb(0xFB7185) });
const PASS_COLORS = std.EnumArray(PassExecKind, [4]f32).init(.{ .compute = UiKit.rgb(0x2DD4BF), .mesh = UiKit.rgb(0xFB923C), .taskMesh = UiKit.rgb(0xE879F9), .vertex = UiKit.rgb(0xA5B4FC) });
const INPUT_SHORT = std.EnumArray(SpecTag, []const u8).init(.{ .uniformBuf = "UB", .storageBuf = "SB", .tex = "TEX" });
const STAGE_SHORT = std.EnumArray(ShaderStage, []const u8).init(.{ .comp = "COMP", .vert = "VERT", .task = "TASK", .meshWithTask = "MESH+", .meshNoTask = "MESH", .frag = "FRAG" });
const PASS_SHORT = std.EnumArray(PassExecKind, []const u8).init(.{ .compute = "COMP", .mesh = "MESH", .taskMesh = "T+M", .vertex = "VTX" });
const INPUT_GROUPS = std.EnumArray(SpecTag, []const u8).init(.{ .uniformBuf = "UNIFORM BUFFERS", .storageBuf = "STORAGE BUFFERS", .tex = "TEXTURES" });
const STAGE_GROUPS = std.EnumArray(ShaderStage, []const u8).init(.{ .comp = "COMPUTE SHADERS", .vert = "VERTEX SHADERS", .task = "TASK SHADERS", .meshWithTask = "MESH (WITH TASK)", .meshNoTask = "MESH SHADERS", .frag = "FRAGMENT SHADERS" });
const PASS_GROUPS = std.EnumArray(PassExecKind, []const u8).init(.{ .compute = "COMPUTE PASSES", .mesh = "MESH PASSES", .taskMesh = "TASK + MESH PASSES", .vertex = "VERTEX PASSES" });

pub const SortMode = enum { Name, Category, Wires };

pub const Ref = union(Kind) {
    input: ic.ShaderInputId,
    shader: ic.ShaderId,
    pass: ic.PassDefId,

    pub fn col(self: Ref) usize {
        return @intFromEnum(std.meta.activeTag(self));
    }
    pub fn raw(self: Ref) u32 {
        return switch (self) {
            inline else => |id| id.val(),
        };
    }
    pub fn eql(a: Ref, b: Ref) bool {
        return a.col() == b.col() and a.raw() == b.raw();
    }
};

pub const View = struct {
    floatChain: bool = true,
    chainOnly: bool = false,
    unfoldActive: bool = false,
    centerLists: bool = false,
    groups: bool = true,
    counts: bool = true,
    details: bool = false,
    colorDim: bool = true,
    zoomPct: f32 = 100,
    saturationPct: f32 = 100,
    marginPct: f32 = 0,
    gutterPct: f32 = 16,
    colWeight: [3]f32 = .{ 0.26, 0.40, 0.34 },
    cardGap: f32 = 4,
    wirePct: f32 = 30,
    nonChainPct: f32 = 45,
    sort: [3]SortMode = .{ .Name, .Category, .Category },
};

pub const ShaderPassEditorUiData = struct {
    view: View = .{},
    selected: ?Ref = null,
    pinned: ?Ref = null,
    open: [3][MAX_KEY]bool = @splat(@splat(false)),
    collapsedCats: [3]u32 = @splat(0),
    search: [3][48:0]u8 = @splat(@splat(0)),
    filter: [3]?u8 = @splat(null),
    text: UiKit.TextState = .{},
    drag: ?Ref = null,
    dragPos: [2]f32 = .{ 0, 0 },
    dragColor: [4]f32 = C.text,
    splitDrag: ?u8 = null,
    splitDragStartX: f32 = 0,
    splitDragStartW: [3]f32 = .{ 0.26, 0.40, 0.34 },
    hovered: ?Ref = null,
    colH: [3]f32 = @splat(0),
    shown: [3]usize = @splat(0),
    outPos: [2][MAX_KEY][2]f32 = undefined,
    accPos: [ic.ShaderId.MAX][spe.SHADER_INPUTS_PER_SHADER][2]f32 = undefined,
    slotPos: [ic.PassDefId.MAX][STAGE_COUNT][2]f32 = undefined,
};

const Ctx = struct {
    d: *const Data,
    st: *ShaderPassEditorUiData,
    q: *ShaderPassQueue,
    idAlloc: *IdAllocator,
    anchor: ?Ref,
    flags: [3][MAX_KEY]u8 = @splat(@splat(0)),
    wires: [3][MAX_KEY]u16 = @splat(@splat(0)),
    outWires: [3][MAX_KEY]u16 = @splat(@splat(0)),
    fs: f32 = 16,
    z: f32 = 1,
    wsMin: [2]f32 = .{ 0, 0 },
    wsMax: [2]f32 = .{ 0, 0 },
    hoverNext: ?Ref = null,

    inline fn has(self: *const Ctx, col: usize, raw: u32, bit: u8) bool {
        return (self.flags[col][raw] & bit) != 0;
    }
    inline fn set(self: *Ctx, col: usize, raw: u32, bit: u8) void {
        self.flags[col][raw] |= bit;
    }
};

const BodyResult = struct {
    changed: bool = false,
    deleted: bool = false,
};

pub const ShaderPassEditorUi = struct {
    pub fn draw(data: *const Data, st: *ShaderPassEditorUiData, queue: *ShaderPassQueue, idAlloc: *IdAllocator, ui: *UiData, windowData: *const WindowData, inputData: *const InputData) void {
        for (windowData.activeWindows.constSlice()) |*window| {
            if (!window.uiTag.ShaderPassEditor or !window.drawsUi()) continue;
            UiSys.selectWindow(ui, window);
            if (UiSys.beginTab(ui, window, .ShaderPassEditor, "Shader & Pass Editor")) {
                const cancelTriggered = windowData.focusedWindowId == window.id and inputData.hasAction(.uiCancel);
                drawEditor(data, st, queue, idAlloc, cancelTriggered);
                UiSys.endTab(ui, window);
            }
        }
    }

    fn drawEditor(data: *const Data, st: *ShaderPassEditorUiData, queue: *ShaderPassQueue, idAlloc: *IdAllocator, cancelTriggered: bool) void {
        inline for (.{ "selected", "pinned", "drag", "hovered" }) |f| {
            if (@field(st, f)) |r| if (!refExists(data, r)) {
                @field(st, f) = null;
            };
        }
        const v = &st.view;
        var ctx = Ctx{ .d = data, .st = st, .q = queue, .idAlloc = idAlloc, .anchor = st.pinned orelse st.selected, .z = v.zoomPct / 100.0 };

        const wasActive = zgui.isAnyItemActive();
        st.text.commit = false;
        if (cancelTriggered) {
            if (st.splitDrag != null) {
                v.colWeight = st.splitDragStartW;
                st.splitDrag = null;
            } else if (st.drag != null) {
                st.drag = null;
            } else if (!wasActive and !UiKit.anyPopupOpen()) {
                st.selected = null;
            }
        }

        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 8, 6 } });
        _ = zgui.beginChild("##spe", .{ .child_flags = .{ .always_use_window_padding = true }, .window_flags = .{ .no_scrollbar = true, .no_scroll_with_mouse = true } });
        zgui.popStyleVar(.{});
        defer zgui.endChild();

        drawToolbar(&ctx);

        zgui.pushFont(null, @round(UiKit.FONT_SIZE * ctx.z));
        defer zgui.popFont();
        ctx.fs = zgui.getFontSize();
        computeChains(&ctx);

        // Strict fit-to-window: sum(colW) + 2 * gutter == usable so Passes never clips off narrow/zoomed views
        const avail = zgui.getContentRegionAvail();
        const top = zgui.getCursorScreenPos();
        const padX = @round(ctx.fs * 0.6);
        const side = avail[0] * v.marginPct / 100.0;
        const usable = @max(120.0, avail[0] - side - padX * 2.0);
        const gutter = @floor(usable * v.gutterPct / 200.0);
        const colBudget = @max(90.0, @floor(usable - gutter * 2.0));
        const wSum = @max(0.001, v.colWeight[0] + v.colWeight[1] + v.colWeight[2]);
        const w0 = @floor(colBudget * (v.colWeight[0] / wSum));
        const w1 = @floor(colBudget * (v.colWeight[1] / wSum));
        const colW = [3]f32{ w0, w1, @max(1.0, colBudget - w0 - w1) };
        const x0 = top[0] + side * 0.5 + padX;
        const colX = [3]f32{
            x0,
            x0 + colW[0] + gutter,
            x0 + colW[0] + gutter + colW[1] + gutter,
        };

        inline for (std.enums.values(Kind), 0..) |k, i| drawColHeader(&ctx, k, .{ colX[i], top[1] }, colW[i]);
        const hdrBot = zgui.getCursorScreenPos()[1];
        drawColSplitters(&ctx, colX, colW, gutter, colBudget, top[1], hdrBot - zgui.getStyle().item_spacing[1], top[1] + avail[1]);

        // Fixed column headers above one shared scroll workspace
        const wsTop = hdrBot + ctx.fs * 0.35;
        zgui.setCursorScreenPos(.{ top[0], wsTop });
        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 0, 0 } });
        _ = zgui.beginChild("##ws", .{ .w = avail[0], .h = @max(60.0, top[1] + avail[1] - wsTop) });
        zgui.popStyleVar(.{});

        ctx.wsMin = zgui.getWindowPos();
        ctx.wsMax = .{ ctx.wsMin[0] + avail[0], ctx.wsMin[1] + zgui.getWindowSize()[1] };
        const colTop = zgui.getCursorScreenPos();
        const maxH = @max(st.colH[0], @max(st.colH[1], st.colH[2]));
        inline for (std.enums.values(Kind), 0..) |k, i| {
            const padY = if (v.centerLists) @max(0.0, (maxH - st.colH[i]) * 0.5) else 0.0;
            zgui.setCursorScreenPos(.{ colX[i] - padX, colTop[1] + padY + 4.0 * ctx.z });
            drawColumn(&ctx, k, colW[i] + padX * 2.0, padX);
        }
        zgui.setCursorScreenPos(.{ top[0], colTop[1] + @max(st.colH[0], @max(st.colH[1], st.colH[2])) + 16.0 * ctx.z });
        zgui.dummy(.{ .w = 1.0, .h = 1.0 });

        const onWire = drawWires(&ctx);
        const onEmpty = ctx.hoverNext == null and !onWire and !zgui.isAnyItemHovered() and zgui.isWindowHovered(.{ .child_windows = true });
        if (onEmpty and !wasActive and zgui.isMouseClicked(.left)) st.selected = null;
        zgui.endChild();

        // Active drag wire preview + bidirectional drop
        if (st.drag) |from| {
            const valid = if (ctx.hoverNext) |to| !from.eql(to) and canLink(data, from, to) else false;
            const c = UiKit.col(if (ctx.hoverNext == null or from.eql(ctx.hoverNext.?)) st.dragColor else if (valid) C.ok else C.err, 1.0);
            const p = st.dragPos;
            const m = zgui.getMousePos();
            const dx = @max(36.0 * ctx.z, @abs(m[0] - p[0]) * 0.45) * @as(f32, if (m[0] >= p[0]) 1.0 else -1.0);
            const fg = zgui.getForegroundDrawList();
            fg.addBezierCubic(.{ .p1 = p, .p2 = .{ p[0] + dx, p[1] }, .p3 = .{ m[0] - dx, m[1] }, .p4 = m, .col = c, .thickness = 2.6 * ctx.z });
            fg.addCircleFilled(.{ .p = m, .r = 4.8 * ctx.z, .col = c });
            if (zgui.isMouseReleased(.left)) {
                if (ctx.hoverNext) |to| if (!from.eql(to)) applyLink(&ctx, from, to);
                st.drag = null;
            }
        }
        st.hovered = ctx.hoverNext;
    }

    // --- Wrapping Studio Toolbar, Flat Column Headers & Draggable Splitters ---

    fn buttonW(label: []const u8) f32 {
        return zgui.calcTextSize(label, .{})[0] + zgui.getStyle().frame_padding[0] * 2.0;
    }

    fn sameLineWrap(itemW: f32, spacing: f32) void {
        const rightEdge = zgui.getWindowPos()[0] + zgui.getWindowSize()[0] - zgui.getStyle().window_padding[0];
        if (zgui.getItemRectMax()[0] + spacing + itemW <= rightEdge) {
            zgui.sameLine(.{ .spacing = spacing });
        }
    }

    fn drawColSplitters(ctx: *Ctx, colX: [3]f32, colW: [3]f32, gutter: f32, colBudget: f32, topY: f32, hdrBot: f32, wsBot: f32) void {
        const st = ctx.st;
        const v = &st.view;
        const h = @max(12.0, hdrBot - topY);
        const btnW = @max(8.0, @min(gutter - 4.0, 14.0));
        const inset = @min(6.0 * ctx.z, h * 0.25);
        const dl = zgui.getWindowDrawList();
        const fg = zgui.getForegroundDrawList();

        for (0..2) |idx| {
            zgui.pushIntId(300 + @as(i32, @intCast(idx)));
            defer zgui.popId();

            const midX = colX[idx] + colW[idx] + gutter * 0.5;
            zgui.setCursorScreenPos(.{ midX - btnW * 0.5, topY });
            _ = zgui.invisibleButton("##split", .{ .w = btnW, .h = h });
            const hot = zgui.isItemHovered(.{}) and !UiKit.anyPopupOpen() and st.drag == null;
            const active = zgui.isItemActive();

            if (zgui.isItemActivated()) {
                st.splitDrag = @intCast(idx);
                st.splitDragStartX = zgui.getMousePos()[0];
                st.splitDragStartW = v.colWeight;
            }
            if (active and st.splitDrag == @as(u8, @intCast(idx))) {
                const dx = zgui.getMousePos()[0] - st.splitDragStartX;
                const dw = dx / @max(1.0, colBudget);
                const pair = st.splitDragStartW[idx] + st.splitDragStartW[idx + 1];
                const minW = @min(COL_MIN_WEIGHT, pair * 0.5);
                v.colWeight[idx] = std.math.clamp(st.splitDragStartW[idx] + dw, minW, pair - minW);
                v.colWeight[idx + 1] = pair - v.colWeight[idx];
            } else if (st.splitDrag == @as(u8, @intCast(idx)) and !active) {
                st.splitDrag = null;
            }
            if (hot and zgui.isMouseDoubleClicked(.left)) {
                v.colWeight = (View{}).colWeight;
                st.splitDrag = null;
            }

            const halfW: f32 = if (active or hot) 1.5 else 1.0;
            dl.addRectFilled(.{
                .pmin = .{ midX - halfW, topY + inset },
                .pmax = .{ midX + halfW, topY + h - inset },
                .col = UiKit.col(if (active or hot) C.primary else C.border, 1.0),
                .rounding = halfW,
            });
            if (active or hot) {
                fg.addLine(.{
                    .p1 = .{ midX, topY },
                    .p2 = .{ midX, wsBot },
                    .col = UiKit.col(if (active) C.primary else UiKit.mix(C.bg, C.primary, 0.55), 1.0),
                    .thickness = if (active) 2.0 else 1.2,
                });
            }
        }
    }

    fn drawToolbar(ctx: *Ctx) void {
        const st = ctx.st;
        const v = &st.view;
        const sp = zgui.getStyle().item_spacing[0];
        const pinTarget = st.pinned orelse st.selected;
        var pinBuf: [64]u8 = undefined;
        const pinLbl: [:0]const u8 = if (pinTarget) |r|
            (std.mem.printSentinel(&pinBuf, "{s}: {s}##pin", .{ if (st.pinned != null) "Pinned" else "Pin", refName(ctx.d, r) }, 0) catch "Pin##pin")
        else
            "Pin##pin";
        zgui.beginDisabled(.{ .disabled = pinTarget == null });
        if (UiKit.accentButton(pinLbl, st.pinned != null, C.warn)) st.pinned = if (st.pinned != null) null else st.selected;
        zgui.endDisabled();

        inline for (.{ .{ "Float Chain", "floatChain" }, .{ "Chain Only", "chainOnly" }, .{ "Unfold Active", "unfoldActive" }, .{ "Groups", "groups" }, .{ "Color Dim", "colorDim" } }) |t| {
            sameLineWrap(buttonW(t[0]), sp);
            if (UiKit.accentButton(t[0], @field(v, t[1]), C.primary)) @field(v, t[1]) = !@field(v, t[1]);
        }
        sameLineWrap(buttonW("Unfold All"), sp);
        if (zgui.button("Unfold All", .{})) st.open = @splat(@splat(true));
        sameLineWrap(buttonW("Fold All"), sp);
        if (zgui.button("Fold All", .{})) st.open = @splat(@splat(false));

        const msg = ctx.d.statusMsg.get();
        if (msg.len > 0) {
            sameLineWrap(zgui.calcTextSize(msg, .{})[0], 12.0);
            zgui.alignTextToFramePadding();
            zgui.textColored(if (ctx.d.statusIsErr) C.err else C.ok, "{s}", .{msg});
        }

        inline for (.{
            .{ "zoomPct", "##z", "Zoom %.0f%%", 50.0, 200.0, 90.0 },
            .{ "gutterPct", "##g", "Gutter %.0f%%", 6.0, 50.0, 92.0 },
            .{ "marginPct", "##m", "Margin %.0f%%", 0.0, 45.0, 92.0 },
            .{ "cardGap", "##gp", "Gap %.0f", 0.0, 14.0, 70.0 },
            .{ "wirePct", "##w", "Wires %.0f%%", 0.0, 100.0, 90.0 },
            .{ "nonChainPct", "##nc", "Non-Chain %.0f%%", 15.0, 100.0, 114.0 },
            .{ "saturationPct", "##s", "Sat %.0f%%", 0.0, 200.0, 78.0 },
        }, 0..) |s, idx| {
            if (idx > 0) sameLineWrap(s[5], 5.0);
            zgui.setNextItemWidth(s[5]);
            _ = zgui.sliderFloat(s[1], .{ .v = &@field(v, s[0]), .min = s[3], .max = s[4], .cfmt = s[2] });
        }
        sameLineWrap(buttonW("Center"), 8.0);
        if (UiKit.accentButton("Center", v.centerLists, C.primary)) v.centerLists = !v.centerLists;
        sameLineWrap(buttonW("Counts"), 5.0);
        if (UiKit.accentButton("Counts", v.counts, C.primary)) v.counts = !v.counts;
        sameLineWrap(buttonW("Details"), 5.0);
        if (UiKit.accentButton("Details", v.details, C.primary)) v.details = !v.details;
        sameLineWrap(buttonW("Reset"), 5.0);
        if (zgui.button("Reset", .{})) v.* = .{};
        zgui.separator();
    }

    fn drawColHeader(ctx: *Ctx, comptime kind: Kind, pos: [2]f32, colW: f32) void {
        const col: usize = @intFromEnum(kind);
        const st = ctx.st;
        zgui.pushIntId(100 + @as(i32, @intCast(col)));
        defer zgui.popId();

        const btnW = buttonW(ADD_LABELS[col]);
        var titleBuf: [64]u8 = undefined;
        const titleTxt: []const u8 = if (st.view.counts)
            (std.fmt.bufPrint(&titleBuf, "{s} ({d}/{d})", .{ TITLES[col], st.shown[col], Sys.mapConst(ctx.d, kind).getLen() }) catch TITLES[col])
        else
            TITLES[col];
        UiKit.clippedText(zgui.getWindowDrawList(), .{ pos[0], pos[1] + zgui.getStyle().frame_padding[1] }, @max(pos[0] + 8.0, pos[0] + colW - btnW - 6.0), titleTxt, UiKit.col(C.muted, 1.0));

        zgui.setCursorScreenPos(.{ pos[0] + @max(0.0, colW - btnW), pos[1] });
        if (UiKit.accentButton(ADD_LABELS[col], true, C.primary)) createDefaultItem(ctx, kind);

        zgui.setCursorScreenPos(.{ pos[0], pos[1] + zgui.getFrameHeight() + 4.0 * ctx.z });
        const sp = 4.0 * ctx.z;
        const sortW = @min(colW * 0.26, ctx.fs * 5.6);
        const filtW = @min(colW * 0.28, ctx.fs * 6.4);
        zgui.setNextItemWidth(@max(18.0, colW - sortW - filtW - sp * 2.0));
        _ = zgui.inputTextWithHint("##search", .{ .hint = "Search...", .buf = st.search[col][0..47 :0] });
        zgui.sameLine(.{ .spacing = sp });
        zgui.setNextItemWidth(filtW);

        const E = switch (kind) {
            .input => SpecTag,
            .shader => ShaderStage,
            .pass => PassExecKind,
        };
        const flt = &st.filter[col];
        const preview: [:0]const u8 = if (flt.*) |f| @tagName(@as(E, @enumFromInt(f))) else ALL_LABELS[col];
        if (zgui.beginCombo("##flt", .{ .preview_value = preview })) {
            defer zgui.endCombo();
            if (zgui.selectable(ALL_LABELS[col], .{ .selected = flt.* == null })) flt.* = null;
            for (std.enums.values(E)) |ev| {
                const tagInt: u8 = @intFromEnum(ev);
                if (zgui.selectable(@tagName(ev), .{ .selected = flt.* == tagInt })) flt.* = tagInt;
            }
        }
        zgui.sameLine(.{ .spacing = sp });
        zgui.setNextItemWidth(sortW);
        _ = UiKit.enumCombo("##sort", &st.view.sort[col]);
    }

    fn createDefaultItem(ctx: *Ctx, comptime kind: Kind) void {
        const ref: Ref = switch (kind) {
            .input => blk: {
                const id = ctx.idAlloc.shaderInputPool.reserve() catch return;
                const spec: spe.ShaderInput.Spec = if (ctx.st.filter[0]) |f| switch (@as(SpecTag, @enumFromInt(f))) {
                    .uniformBuf => .{ .uniformBuf = .{} },
                    .storageBuf => .{ .storageBuf = .{} },
                    .tex => .{ .tex = .{} },
                } else .{ .storageBuf = .{} };
                ctx.q.append(.{ .createInput = .{ .id = id, .item = .{ .name = Sys.makeUniqueName(ctx.d, .input, "input"), .spec = spec } } });
                break :blk .{ .input = id };
            },
            .shader => blk: {
                const id = ctx.idAlloc.shaderDefPool.reserve() catch return;
                const stage: ShaderStage = if (ctx.st.filter[1]) |f| @enumFromInt(f) else .comp;
                ctx.q.append(.{ .createShader = .{ .id = id, .item = .{ .name = Sys.makeUniqueName(ctx.d, .shader, "shader"), .stage = stage } } });
                break :blk .{ .shader = id };
            },
            .pass => blk: {
                const id = ctx.idAlloc.passDefPool.reserve() catch return;
                const exec: spe.PassExec = if (ctx.st.filter[2]) |f| switch (@as(PassExecKind, @enumFromInt(f))) {
                    .compute => .{ .compute = .{} },
                    .mesh => .{ .mesh = .{} },
                    .taskMesh => .{ .taskMesh = .{} },
                    .vertex => .{ .vertex = .{} },
                } else .{ .compute = .{} };
                ctx.q.append(.{ .createPass = .{ .id = id, .item = .{ .name = Sys.makeUniqueName(ctx.d, .pass, "pass"), .exec = exec } } });
                break :blk .{ .pass = id };
            },
        };
        ctx.st.selected = ref;
        ctx.st.open[ref.col()][ref.raw()] = true;
    }

    // --- Active Chain & Wire Counts (click-only anchor) ---

    fn computeChains(ctx: *Ctx) void {
        const d = ctx.d;
        for (d.shaderDefs.getConstItems(), 0..) |*sh, idx| {
            const sid = d.shaderDefs.getKeyByIndex(@intCast(idx));
            for (sh.inputAccesses.constSlice()) |acc| if (d.shaderInputs.isKeyUsed(acc.inputId)) {
                ctx.wires[0][acc.inputId.val()] += 1;
                ctx.outWires[0][acc.inputId.val()] += 1;
                ctx.wires[1][sid.val()] += 1;
            };
        }
        for (d.passDefs.getConstItems(), 0..) |*pass, idx| {
            const pid = d.passDefs.getKeyByIndex(@intCast(idx));
            inline for (std.enums.values(ShaderStage)) |s| if (pass.getShader(s)) |sid| if (d.shaderDefs.isKeyUsed(sid)) {
                ctx.wires[1][sid.val()] += 1;
                ctx.outWires[1][sid.val()] += 1;
                ctx.wires[2][pid.val()] += 1;
            };
        }
        if (ctx.anchor) |a| markChain(ctx, a, F_CHAIN);
    }

    fn markChain(ctx: *Ctx, anchor: Ref, bit: u8) void {
        const d = ctx.d;
        switch (anchor) {
            .input => |inId| {
                ctx.set(0, inId.val(), bit);
                for (d.shaderDefs.getConstItems(), 0..) |*sh, idx| if (Sys.shaderHasInput(sh, inId)) ctx.set(1, d.shaderDefs.getKeyByIndex(@intCast(idx)).val(), bit);
                for (d.passDefs.getConstItems(), 0..) |*pass, idx| inline for (std.enums.values(ShaderStage)) |s| {
                    if (pass.getShader(s)) |sid| if (ctx.has(1, sid.val(), bit)) ctx.set(2, d.passDefs.getKeyByIndex(@intCast(idx)).val(), bit);
                };
            },
            .shader => |sid| {
                ctx.set(1, sid.val(), bit);
                if (d.shaderDefs.getConstPtrByKeySave(sid)) |sh| for (sh.inputAccesses.constSlice()) |acc| if (d.shaderInputs.isKeyUsed(acc.inputId)) ctx.set(0, acc.inputId.val(), bit);
                for (d.passDefs.getConstItems(), 0..) |*pass, idx| if (pass.usesShader(sid)) ctx.set(2, d.passDefs.getKeyByIndex(@intCast(idx)).val(), bit);
            },
            .pass => |pid| {
                ctx.set(2, pid.val(), bit);
                if (d.passDefs.getConstPtrByKeySave(pid)) |pass| inline for (std.enums.values(ShaderStage)) |s| {
                    if (pass.getShader(s)) |sid| if (d.shaderDefs.getConstPtrByKeySave(sid)) |sh| {
                        ctx.set(1, sid.val(), bit);
                        for (sh.inputAccesses.constSlice()) |acc| if (d.shaderInputs.isKeyUsed(acc.inputId)) ctx.set(0, acc.inputId.val(), bit);
                    };
                };
            },
        }
    }

    // --- Columns, Groups & Studio Cards ---

    fn drawColumn(ctx: *Ctx, comptime kind: Kind, childW: f32, padX: f32) void {
        const col: usize = @intFromEnum(kind);
        const st = ctx.st;
        const v = &st.view;
        const search = std.mem.sliceTo(&st.search[col], 0);
        const m = Sys.mapConst(ctx.d, kind);
        const Cap = switch (kind) {
            .input => spe.SHADER_INPUT_MAX,
            .shader => spe.SHADER_MAX,
            .pass => spe.PASS_DEF_MAX,
        };
        const Entry = struct { rawId: u32, cat: u8, chain: bool, wires: u16, name: []const u8 };
        var entries: FixedList(Entry, Cap) = .{};

        for (m.getConstItems(), 0..) |*it, idx| {
            const raw: u32 = m.getKeyByIndex(@intCast(idx)).val();
            const cat: u8 = switch (kind) {
                .input => @intFromEnum(std.meta.activeTag(it.spec)),
                .shader => @intFromEnum(it.stage),
                .pass => @intFromEnum(std.meta.activeTag(it.exec)),
            };
            const inChain = ctx.has(col, raw, F_CHAIN);
            if (ctx.anchor != null and v.chainOnly and !inChain) continue;
            if (st.filter[col]) |f| if (cat != f) continue;
            if (search.len > 0 and std.ascii.findIgnoreCase(it.name.get(), search) == null) continue;
            entries.appendAssumeCapacity(.{ .rawId = raw, .cat = cat, .chain = inChain, .wires = ctx.wires[col][raw], .name = it.name.get() });
        }
        st.shown[col] = entries.len;

        const SortCtx = struct {
            mode: SortMode,
            floatChain: bool,
            hasAnchor: bool,
            fn floated(sc: @This(), e: Entry) bool {
                return sc.hasAnchor and sc.floatChain and e.chain;
            }
            fn less(sc: @This(), a: Entry, b: Entry) bool {
                if (sc.floated(a) != sc.floated(b)) return sc.floated(a);
                switch (sc.mode) {
                    .Category => if (a.cat != b.cat) return a.cat < b.cat,
                    .Wires => if (a.wires != b.wires) return a.wires > b.wires,
                    .Name => {},
                }
                return std.ascii.lessThanIgnoreCase(a.name, b.name);
            }
        };
        const sortCtx = SortCtx{ .mode = v.sort[col], .floatChain = v.floatChain, .hasAnchor = ctx.anchor != null };
        std.sort.pdq(Entry, entries.slice(), sortCtx, SortCtx.less);

        var floatedN: usize = 0;
        for (entries.constSlice()) |e| floatedN += @intFromBool(sortCtx.floated(e));

        zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ padX, 2.0 } });
        _ = zgui.beginChild(@tagName(kind), .{ .w = childW, .child_flags = .{ .auto_resize_y = true, .always_use_window_padding = true }, .window_flags = .{ .no_scrollbar = true } });
        zgui.popStyleVar(.{});
        defer zgui.endChild();

        const startY = zgui.getCursorScreenPos()[1];
        UiKit.channelsSplit(2); // 0: card backgrounds (drawn after measuring height), 1: content
        UiKit.channel(1);

        var lastCat: ?u8 = null;
        var catOpen = true;
        const slice = entries.constSlice();
        for (slice, 0..) |e, i| {
            const isFloated = sortCtx.floated(e);
            if (v.groups and floatedN > 0 and (i == 0 or i == floatedN)) {
                var buf: [48]u8 = undefined;
                const isChain = i == 0;
                const label = if (isChain)
                    (if (st.pinned != null) "PINNED CHAIN" else "ACTIVE CHAIN")
                else
                    (std.fmt.bufPrint(&buf, "OTHER {s}", .{PLURAL[col]}) catch PLURAL[col]);
                _ = drawGroupHeader(ctx, label, if (isChain) floatedN else slice.len - floatedN, if (isChain) C.text else null, null);
            }
            if (v.groups and v.sort[col] == .Category and !isFloated and lastCat != e.cat) {
                lastCat = e.cat;
                const bit = @as(u32, 1) << @intCast(e.cat);
                var collapsed = (st.collapsedCats[col] & bit) != 0;
                var n: usize = 0;
                for (slice[i..]) |other| {
                    if (other.cat != e.cat or sortCtx.floated(other)) break;
                    n += 1;
                }
                const catLabel: []const u8 = switch (kind) {
                    .input => INPUT_GROUPS.get(@enumFromInt(e.cat)),
                    .shader => STAGE_GROUPS.get(@enumFromInt(e.cat)),
                    .pass => PASS_GROUPS.get(@enumFromInt(e.cat)),
                };
                catOpen = drawGroupHeader(ctx, catLabel, n, null, &collapsed);
                st.collapsedCats[col] = if (collapsed) (st.collapsedCats[col] | bit) else (st.collapsedCats[col] & ~bit);
            }
            if (catOpen or isFloated) drawCard(ctx, kind, e.rawId);
        }
        UiKit.channelsMerge();
        st.colH[col] = zgui.getCursorScreenPos()[1] - startY;
    }

    fn drawGroupHeader(ctx: *Ctx, label: []const u8, count: usize, accent: ?[4]f32, collapsed: ?*bool) bool {
        const fs = @round(ctx.fs * 0.84);
        const p = zgui.getCursorScreenPos();
        const w = zgui.getContentRegionAvail()[0];
        const h = fs + 6.0 * ctx.z;
        var hot = false;
        zgui.pushStrId(label);
        defer zgui.popId();
        if (collapsed) |c| {
            if (zgui.invisibleButton("##grp", .{ .w = w, .h = h })) c.* = !c.*;
            hot = zgui.isItemHovered(.{}) and !UiKit.anyPopupOpen();
        } else {
            zgui.dummy(.{ .w = w, .h = h });
        }
        const dl = zgui.getWindowDrawList();
        var x = p[0] + 2.0;
        if (collapsed) |c| {
            UiKit.icon(dl, .{ x + fs * 0.35, p[1] + h * 0.5 }, fs * 0.3, if (c.*) .right else .down, UiKit.col(if (hot) C.text else C.muted, 1.0));
            x += fs * 0.9;
        }
        var buf: [64]u8 = undefined;
        const txt = if (ctx.st.view.counts) (std.fmt.bufPrint(&buf, "{s} ({d})", .{ label, count }) catch label) else label;
        UiKit.textSized(dl, .{ x, p[1] + (h - fs) * 0.5 }, p[0] + w, txt, UiKit.col(accent orelse (if (hot) C.text else C.muted), 1.0), fs);
        return if (collapsed) |c| !c.* else true;
    }

    fn drawCard(ctx: *Ctx, comptime kind: Kind, raw: u32) void {
        const col: usize = @intFromEnum(kind);
        const st = ctx.st;
        const v = &st.view;
        const fs = ctx.fs;
        const z = ctx.z;
        const ref: Ref = switch (kind) {
            .input => .{ .input = ic.ShaderInputId.id(@intCast(raw)) },
            .shader => .{ .shader = ic.ShaderId.id(@intCast(raw)) },
            .pass => .{ .pass = ic.PassDefId.id(@intCast(raw)) },
        };
        const item = switch (kind) {
            .input => ctx.d.shaderInputs.getConstPtrByKey(ref.input),
            .shader => ctx.d.shaderDefs.getConstPtrByKey(ref.shader),
            .pass => ctx.d.passDefs.getConstPtrByKey(ref.pass),
        };
        const satCol: [4]f32 = switch (kind) {
            .input => inputColor(ctx, item),
            .shader => stageColor(ctx, item.stage),
            .pass => passColor(ctx, item),
        };
        const badge: []const u8 = switch (kind) {
            .input => INPUT_SHORT.get(std.meta.activeTag(item.spec)),
            .shader => STAGE_SHORT.get(item.stage),
            .pass => PASS_SHORT.get(std.meta.activeTag(item.exec)),
        };

        const inChain = ctx.anchor != null and ctx.has(col, raw, F_CHAIN);
        const isSel = st.selected != null and st.selected.?.eql(ref);
        const isPin = st.pinned != null and st.pinned.?.eql(ref);
        const isHot = st.hovered != null and st.hovered.?.eql(ref);
        const open = st.open[col][raw] or (v.unfoldActive and inChain);
        const alpha: f32 = if (ctx.anchor == null or inChain or open or isSel) 1.0 else if (isHot) 0.94 else v.nonChainPct / 100.0;
        const accent = if (ctx.anchor == null or inChain or isSel or isHot or !v.colorDim) satCol else UiKit.mix(C.muted, satCol, 0.22);
        const hasErr = if (kind == .pass) (if (ctx.d.cachedSlots.getConstPtrByKeySave(ref.pass)) |cs| cs.hasError else false) else false;

        ctx.set(col, raw, F_DRAWN);
        zgui.pushIntId(@intCast(raw));
        defer zgui.popId();
        zgui.pushStyleVar1f(.{ .idx = .alpha, .v = alpha });
        defer zgui.popStyleVar(.{});

        const dl = zgui.getWindowDrawList();
        const p0 = zgui.getCursorScreenPos();
        const w = zgui.getContentRegionAvail()[0];
        const hh = @round(zgui.getFrameHeight() + fs * 0.3);
        const cy = p0[1] + hh * 0.5;

        // Header: chevron zone folds/unfolds, rest selects, double-click pins/unpins
        zgui.setNextItemAllowOverlap();
        if (zgui.invisibleButton("##hdr", .{ .w = w, .h = hh })) {
            if (zgui.getMousePos()[0] < p0[0] + fs * 1.5) {
                st.open[col][raw] = !open;
            } else {
                st.selected = ref;
            }
        }
        const hdrHot = zgui.isItemHovered(.{}) and !UiKit.anyPopupOpen();
        if (hdrHot and zgui.getMousePos()[0] >= p0[0] + fs * 1.5 and zgui.isMouseDoubleClicked(.left)) st.pinned = if (isPin) null else ref;
        UiKit.icon(dl, .{ p0[0] + fs * 0.8, cy }, fs * 0.3, if (open) .down else .right, UiKit.col(if (hdrHot) C.text else C.muted, alpha));

        var x = p0[0] + fs * 1.55;
        const ph = @round(fs * 1.05);
        x += UiKit.pill(dl, .{ x, @round(cy - ph * 0.5) }, ph, badge, accent, alpha) + fs * 0.4;

        var right = p0[0] + w - fs * 0.7;
        if (kind == .shader) {
            var ubuf: [16]u8 = undefined;
            const utxt = std.fmt.bufPrint(&ubuf, "{d}/{d} u32", .{ item.inputAccesses.len, spe.SHADER_INPUTS_PER_SHADER }) catch "";
            const fullCol = if (item.inputAccesses.len == spe.SHADER_INPUTS_PER_SHADER) C.err else C.muted;
            right -= UiKit.pill(dl, .{ right - UiKit.pillWidth(utxt), @round(cy - ph * 0.5) }, ph, utxt, fullCol, alpha) + fs * 0.3;
        }
        if (isPin) {
            right -= UiKit.pill(dl, .{ right - UiKit.pillWidth("PIN"), @round(cy - ph * 0.5) }, ph, "PIN", C.warn, alpha) + fs * 0.3;
        }
        if (hasErr) {
            right -= 10.0 * z;
            dl.addCircleFilled(.{ .p = .{ right + 4.0 * z, cy }, .r = 3.8 * z, .col = UiKit.col(C.err, alpha) });
        }
        if (!open and v.counts and ctx.wires[col][raw] > 0) {
            var cb: [12]u8 = undefined;
            const cs = std.fmt.bufPrint(&cb, "{d}", .{ctx.wires[col][raw]}) catch "";
            const cw = zgui.calcTextSize(cs, .{})[0] * 0.82;
            right -= cw + 5.0 * z;
            UiKit.textSized(dl, .{ right + 1.0, @round(cy - fs * 0.41) }, right + cw + 3.0, cs, UiKit.col(C.muted, alpha), fs * 0.82);
        }
        if (!open and v.details) {
            var subBuf: [48]u8 = undefined;
            const subtitle = cardSubtitle(kind, item, &subBuf);
            if (subtitle.len > 0 and right > x + fs * 6.5) {
                const subFs = fs * 0.82;
                const subW = @min(zgui.calcTextSize(subtitle, .{})[0] * 0.82, (right - x) * 0.44);
                const subX = right - subW - 4.0 * z;
                UiKit.textSized(dl, .{ subX, @round(cy - subFs * 0.5) }, right, subtitle, UiKit.col(C.dim, alpha), subFs);
                right = subX - 6.0 * z;
            }
        }

        var tmp = item.*;
        var changed = false;
        if (open) {
            zgui.setCursorScreenPos(.{ x - fs * 0.25, @round(cy - zgui.getFrameHeight() * 0.5) });
            zgui.setNextItemWidth(@max(32.0, right - x + fs * 0.25));
            changed = UiKit.textField(&st.text, "##name", &tmp.name);
        } else {
            UiKit.clippedText(dl, .{ x, @round(cy - fs * 0.5) }, @max(x + 8.0, right - fs * 0.2), item.name.get(), UiKit.col(C.text, alpha));
        }

        // Header sockets (left sockets move onto body rows when unfolded)
        const r = @round(5.0 * z * 2.0) / 2.0;
        const dragHot = if (st.drag) |from| !from.eql(ref) and canLink(ctx.d, from, ref) else false;
        if (kind != .pass) {
            st.outPos[col][raw] = drawSocket(ctx, ref, 0, .{ p0[0] + w, cy }, r, accent, ctx.outWires[col][raw] > 0, dragHot and st.drag.?.col() > col, alpha);
        }
        if (kind == .shader and !open) {
            const left = drawSocket(ctx, ref, 1, .{ p0[0], cy }, r, C.text, item.inputAccesses.len > 0, dragHot and st.drag.?.col() < col, alpha);
            for (0..item.inputAccesses.len) |j| st.accPos[raw][j] = left;
        }
        if (kind == .pass and !open) {
            var n: f32 = 0;
            inline for (std.enums.values(ShaderStage)) |s| n += @floatFromInt(@intFromBool(item.acceptsStage(s)));
            var si: f32 = 0;
            inline for (std.enums.values(ShaderStage)) |s| if (item.acceptsStage(s)) {
                si += 1;
                const sy = p0[1] + hh * si / (n + 1.0);
                const sCol = stageColor(ctx, s);
                const sDropHot = if (st.drag) |from| (from == .shader and (if (ctx.d.shaderDefs.getConstPtrByKeySave(from.shader)) |sh| sh.stage == s else false)) else false;
                const miniR = @min(r * 0.85, hh / (n + 1.0) * 0.45);
                st.slotPos[raw][@intFromEnum(s)] = drawSocket(ctx, ref, 2 + @as(u32, @intFromEnum(s)), .{ p0[0], sy }, miniR, sCol, item.getShader(s) != null, sDropHot, alpha);
            };
        }

        // Body: Row 1 = kind/stage/exec + Delete, then per-kind editors
        var deleted = false;
        var endY = p0[1] + hh;
        if (open) {
            const pad = fs * 0.55;
            zgui.setCursorScreenPos(.{ p0[0], p0[1] + hh + 5.0 * z });
            zgui.indent(.{ .indent_w = pad });
            zgui.pushItemWidth(-pad);
            const res = drawBody(ctx, kind, ref, &tmp, p0[0], w, pad, alpha);
            deleted = res.deleted;
            changed = res.changed or changed;
            zgui.popItemWidth();
            zgui.unindent(.{ .indent_w = pad });
            endY = zgui.getCursorScreenPos()[1] - zgui.getStyle().item_spacing[1] + 5.0 * z;
        }
        if (changed and !deleted) {
            switch (kind) {
                .input => ctx.q.append(.{ .updateInput = .{ .id = ref.input, .item = tmp } }),
                .shader => ctx.q.append(.{ .updateShader = .{ .id = ref.shader, .item = tmp } }),
                .pass => ctx.q.append(.{ .updatePass = .{ .id = ref.pass, .item = tmp } }),
            }
        }

        // Card background on channel 0 after exact height is measured (no vertical left accent bar)
        UiKit.channel(0);
        const pmax = [2]f32{ p0[0] + w, endY };
        const rnd = 6.0 * z;
        const bw = @round(@max(1.0, (if (isSel or isPin or inChain) @as(f32, 2.0) else 1.0) * z));
        const dashed = isPin and !isSel;
        const headerFill = if (isSel)
            UiKit.mix(C.card, accent, if (hdrHot) 0.20 else 0.14)
        else if (isPin)
            UiKit.mix(C.card, accent, if (hdrHot) 0.16 else 0.10)
        else if (hdrHot or isHot)
            C.cardHover
        else
            C.card;
        const border = if (isSel)
            accent
        else if (inChain)
            UiKit.mix(C.border, accent, 0.8)
        else if (isHot)
            UiKit.mix(C.border, C.text, 0.25)
        else
            C.border;

        if (!dashed) dl.addRectFilled(.{ .pmin = p0, .pmax = pmax, .col = UiKit.col(border, alpha), .rounding = rnd });
        const inMin = [2]f32{ p0[0] + bw, p0[1] + bw };
        const inMax = [2]f32{ pmax[0] - bw, pmax[1] - bw };
        dl.addRectFilled(.{ .pmin = inMin, .pmax = inMax, .col = UiKit.col(headerFill, alpha), .rounding = @max(0.0, rnd - bw) });
        if (open and pmax[1] > p0[1] + hh + 2.0) {
            dl.addRectFilled(.{ .pmin = .{ inMin[0], p0[1] + hh }, .pmax = inMax, .col = UiKit.col(C.cardBody, alpha), .rounding = @max(0.0, rnd - bw), .flags = zgui.DrawFlags.round_corners_bottom });
            dl.addLine(.{ .p1 = .{ inMin[0], p0[1] + hh }, .p2 = .{ inMax[0], p0[1] + hh }, .col = UiKit.col(C.border, alpha), .thickness = 1.0 });
        }
        if (dashed) UiKit.dashedRect(dl, .{ p0[0] + bw * 0.5, p0[1] + bw * 0.5 }, .{ pmax[0] - bw * 0.5, pmax[1] - bw * 0.5 }, @max(0.0, rnd - bw * 0.5), UiKit.col(accent, alpha), bw, 6.5 * z);
        UiKit.channel(1);

        const mp = zgui.getMousePos();
        if (!deleted and !UiKit.anyPopupOpen() and mp[0] >= p0[0] and mp[0] <= pmax[0] and mp[1] >= p0[1] and mp[1] <= pmax[1] and mp[1] >= ctx.wsMin[1] and mp[1] <= ctx.wsMax[1]) {
            ctx.hoverNext = ref;
        }
        if (st.drag) |from| if (!from.eql(ref) and isHot) {
            dl.addRect(.{ .pmin = p0, .pmax = pmax, .col = UiKit.col(if (canLink(ctx.d, from, ref)) C.ok else C.err, 1.0), .rounding = rnd, .thickness = 2.0 * z });
        };

        zgui.setCursorScreenPos(.{ p0[0], endY + v.cardGap * z });
        zgui.pushStyleVar2f(.{ .idx = .item_spacing, .v = .{ 0, 0 } });
        zgui.dummy(.{ .w = 0, .h = 0 });
        zgui.popStyleVar(.{});
    }

    // Draws a socket and starts a drag only once the mouse actually moves while held
    fn drawSocket(ctx: *Ctx, ref: Ref, id: u32, p: [2]f32, r: f32, c: [4]f32, filled: bool, dropHot: bool, alpha: f32) [2]f32 {
        const keep = zgui.getCursorScreenPos();
        const hitR = r + 3.5 * ctx.z;
        zgui.setCursorScreenPos(.{ p[0] - hitR, p[1] - hitR });
        zgui.pushIntId(@intCast(1000 + id));
        _ = zgui.invisibleButton("##sock", .{ .w = hitR * 2.0, .h = hitR * 2.0 });
        zgui.popId();
        const hot = (zgui.isItemHovered(.{}) or zgui.isItemActive()) and !UiKit.anyPopupOpen();
        if (zgui.isItemActive() and zgui.isMouseDragging(.left, -1) and ctx.st.drag == null) {
            ctx.st.drag = ref;
            ctx.st.dragPos = p;
            ctx.st.dragColor = c;
        }
        zgui.setCursorScreenPos(keep);
        UiKit.socket(zgui.getWindowDrawList(), p, r, c, filled, hot or dropHot, alpha);
        return p;
    }

    // --- Per-Kind Body Editors (strictly copy -> edit -> queue) ---

    fn drawBody(ctx: *Ctx, comptime kind: Kind, ref: Ref, item: anytype, x0: f32, w: f32, pad: f32, alpha: f32) BodyResult {
        var changed = false;

        // Row 1: kind / stage / exec + Delete (name is edited inline in header)
        const delW = zgui.calcTextSize("Delete", .{})[0] + zgui.getStyle().frame_padding[0] * 2.0;
        zgui.setNextItemWidth(@max(48.0, w - pad * 2.0 - delW - zgui.getStyle().item_spacing[0]));
        switch (kind) {
            .input => {
                var tag = std.meta.activeTag(item.spec);
                if (UiKit.enumCombo("##kind", &tag)) {
                    item.switchSpec(tag);
                    changed = true;
                }
            },
            .shader => changed = UiKit.enumCombo("##kind", &item.stage) or changed,
            .pass => {
                var tag = std.meta.activeTag(item.exec);
                if (UiKit.enumCombo("##kind", &tag)) {
                    item.* = item.withExecKind(tag);
                    changed = true;
                }
            },
        }
        zgui.sameLine(.{});
        zgui.pushStyleColor4f(.{ .idx = .text, .c = C.err });
        if (zgui.button("Delete", .{})) {
            zgui.popStyleColor(.{});
            ctx.st.open[ref.col()][ref.raw()] = false;
            inline for (.{ "selected", "pinned", "drag" }) |f| {
                if (@field(ctx.st, f)) |r| if (r.eql(ref)) {
                    @field(ctx.st, f) = null;
                };
            }
            switch (kind) {
                .input => ctx.q.append(.{ .deleteInput = ref.input }),
                .shader => ctx.q.append(.{ .deleteShader = ref.shader }),
                .pass => ctx.q.append(.{ .deletePass = ref.pass }),
            }
            return .{ .changed = false, .deleted = true };
        }
        zgui.popStyleColor(.{});

        switch (kind) {
            .input => switch (item.spec) {
                inline else => |*p| changed = UiKit.editFields(&ctx.st.text, p, &.{}) or changed,
            },
            .shader => changed = drawShaderRows(ctx, ref.shader, item, x0, w, pad, alpha) or changed,
            .pass => changed = drawPassRows(ctx, ref.pass, item, x0, w, pad, alpha) or changed,
        }
        return .{ .changed = changed, .deleted = false };
    }

    fn drawShaderRows(ctx: *Ctx, id: ic.ShaderId, sh: *spe.ShaderDefinition, x0: f32, w: f32, pad: f32, alpha: f32) bool {
        const st = ctx.st;
        const fs = ctx.fs;
        const fh = zgui.getFrameHeight();
        const fp = zgui.getStyle().frame_padding;
        const dl = zgui.getWindowDrawList();
        const right = x0 + w - pad;
        const iconW = fh * 0.8;
        const ph = @round(fs * 1.05);

        var changed = UiKit.textField(&st.text, "##path", &sh.shaderFilePath);
        zgui.alignTextToFramePadding();
        zgui.textColored(C.muted, "push data  {d} / {d} B", .{ @as(u32, sh.inputAccesses.len) * 4, spe.SHADER_INPUTS_PER_SHADER * 4 });

        // Access rows: socket at card edge | kind pill | name | access | +offset | up down x
        var swapA: ?u32 = null;
        var swapB: ?u32 = null;
        var rmIdx: ?u32 = null;
        for (sh.inputAccesses.slice(), 0..) |*acc, j| {
            zgui.pushIntId(@intCast(j));
            defer zgui.popId();
            const y = zgui.getCursorScreenPos()[1];
            const cy = y + fh * 0.5;
            const optInp = ctx.d.shaderInputs.getConstPtrByKeySave(acc.inputId);
            const inCol = if (optInp) |inp| inputColor(ctx, inp) else C.err;
            const inBadge = if (optInp) |inp| INPUT_SHORT.get(std.meta.activeTag(inp.spec)) else "???";
            const inName = if (optInp) |inp| inp.name.get() else "<missing>";

            st.accPos[id.val()][j] = drawSocket(ctx, .{ .shader = id }, 20 + @as(u32, @intCast(j)), .{ x0, cy }, @round(4.2 * ctx.z * 2.0) / 2.0, inCol, true, false, alpha);
            var rx = zgui.getCursorScreenPos()[0];
            rx += UiKit.pill(dl, .{ rx, @round(cy - ph * 0.5) }, ph, inBadge, inCol, alpha) + fs * 0.35;

            const offX = right - iconW * 3.0 - fs * 2.6;
            const comboW = @max(48.0, @min(fs * 7.5, w * 0.34));
            const comboX = offX - comboW - fs * 0.3;
            UiKit.clippedText(dl, .{ rx, y + fp[1] }, @max(rx + 8.0, comboX - fs * 0.3), inName, UiKit.col(C.text, alpha));

            var obuf: [12]u8 = undefined;
            UiKit.clippedText(dl, .{ offX, y + fp[1] }, right, std.fmt.bufPrint(&obuf, "+{d}B", .{j * 4}) catch "", UiKit.col(inCol, alpha));

            if (j > 0 and UiKit.iconButton("##up", .{ right - iconW * 2.5, cy }, iconW, .up, C.text, alpha)) {
                swapA = @intCast(j);
                swapB = @intCast(j - 1);
            }
            if (j + 1 < sh.inputAccesses.len and UiKit.iconButton("##dn", .{ right - iconW * 1.5, cy }, iconW, .down, C.text, alpha)) {
                swapA = @intCast(j);
                swapB = @intCast(j + 1);
            }
            if (UiKit.iconButton("##rm", .{ right - iconW * 0.5, cy }, iconW, .close, C.err, alpha)) rmIdx = @intCast(j);

            switch (acc.access) {
                .uniformRead => UiKit.clippedText(dl, .{ comboX, y + fp[1] }, @max(comboX + 8.0, offX - fs * 0.3), "UniformRead", UiKit.col(C.muted, alpha)),
                inline else => |*e| {
                    zgui.setCursorScreenPos(.{ comboX, y });
                    zgui.setNextItemWidth(@max(32.0, offX - comboX - fs * 0.3));
                    if (UiKit.enumCombo("##acc", e)) changed = true;
                },
            }
            zgui.setCursorScreenPos(.{ x0 + pad, y + fh + zgui.getStyle().item_spacing[1] });
        }
        if (swapA != null and swapB != null) {
            sh.inputAccesses.swap(swapA.?, swapB.?);
            changed = true;
        } else if (rmIdx) |ri| {
            sh.inputAccesses.removeInOrder(ri);
            changed = true;
        }

        // Attach row: hollow white socket + picker (card drop also works)
        if (sh.inputAccesses.len < spe.SHADER_INPUTS_PER_SHADER) {
            const ay = zgui.getCursorScreenPos()[1];
            const dropHot = if (st.drag) |from| (from == .input and Sys.canLinkInputToShader(ctx.d, from.input, id)) else false;
            _ = drawSocket(ctx, .{ .shader = id }, 9, .{ x0, ay + fh * 0.5 }, @round(4.2 * ctx.z * 2.0) / 2.0, C.text, false, dropHot, alpha);
            if (zgui.beginCombo("##attach", .{ .preview_value = "+ Drop input or pick..." })) {
                defer zgui.endCombo();
                for (ctx.d.shaderInputs.getConstItems(), 0..) |*inp, i| {
                    const inId = ctx.d.shaderInputs.getKeyByIndex(@intCast(i));
                    if (Sys.shaderHasInput(sh, inId)) continue;
                    var buf: [64]u8 = undefined;
                    const lbl = std.mem.printSentinel(&buf, "{s} ({s})##{d}", .{ inp.name.get(), @tagName(std.meta.activeTag(inp.spec)), inId.val() }, 0) catch continue;
                    if (zgui.selectable(lbl, .{ .selected = false })) {
                        sh.inputAccesses.append(Sys.defaultAccessForInput(inId, inp.spec)) catch {};
                        changed = true;
                    }
                }
            }
        }
        return changed;
    }

    fn drawPassRows(ctx: *Ctx, id: ic.PassDefId, pass: *spe.PassDefinition, x0: f32, w: f32, pad: f32, alpha: f32) bool {
        const st = ctx.st;
        const fs = ctx.fs;
        const fh = zgui.getFrameHeight();
        const dl = zgui.getWindowDrawList();
        const right = x0 + w - pad;
        const iconW = fh * 0.8;
        const ph = @round(fs * 1.05);
        var changed = false;

        // Shader slots: stage-colored socket | stage pill | stage-filtered picker | clear x
        inline for (std.enums.values(ShaderStage)) |stage| if (pass.acceptsStage(stage)) {
            zgui.pushStrIdZ(@tagName(stage));
            defer zgui.popId();
            const y = zgui.getCursorScreenPos()[1];
            const cy = y + fh * 0.5;
            const cur = pass.getShader(stage);
            const sCol = stageColor(ctx, stage);
            const dropHot = if (st.drag) |from| (from == .shader and (if (ctx.d.shaderDefs.getConstPtrByKeySave(from.shader)) |sh| sh.stage == stage else false)) else false;
            st.slotPos[id.val()][@intFromEnum(stage)] = drawSocket(ctx, .{ .pass = id }, 10 + @as(u32, @intFromEnum(stage)), .{ x0, cy }, @round(4.2 * ctx.z * 2.0) / 2.0, sCol, cur != null, dropHot, alpha);

            const rx = zgui.getCursorScreenPos()[0];
            const pw = UiKit.pill(dl, .{ rx, @round(cy - ph * 0.5) }, ph, STAGE_SHORT.get(stage), sCol, alpha);
            if (cur != null and UiKit.iconButton("##rm", .{ right - iconW * 0.5, cy }, iconW, .close, C.err, alpha)) {
                _ = pass.bindShader(stage, null);
                changed = true;
            }
            const comboX = rx + @max(pw, fs * 3.0) + fs * 0.4;
            zgui.setCursorScreenPos(.{ comboX, y });
            zgui.setNextItemWidth(@max(48.0, right - iconW - fs * 0.3 - comboX));
            var pBuf: [64]u8 = undefined;
            const prev: [:0]const u8 = if (cur) |sid|
                (if (ctx.d.shaderDefs.getConstPtrByKeySave(sid)) |sh| (std.mem.printSentinel(&pBuf, "{s}", .{sh.name.get()}, 0) catch "?") else "<missing>")
            else
                "<none>";
            if (zgui.beginCombo("##slot", .{ .preview_value = prev })) {
                defer zgui.endCombo();
                if (zgui.selectable("<none>", .{ .selected = cur == null }) and cur != null) {
                    _ = pass.bindShader(stage, null);
                    changed = true;
                }
                for (ctx.d.shaderDefs.getConstItems(), 0..) |*sh, i| {
                    if (sh.stage != stage) continue;
                    const sid = ctx.d.shaderDefs.getKeyByIndex(@intCast(i));
                    var oBuf: [64]u8 = undefined;
                    const optLbl = std.mem.printSentinel(&oBuf, "{s}##{d}", .{ sh.name.get(), sid.val() }, 0) catch continue;
                    if (zgui.selectable(optLbl, .{ .selected = cur == sid }) and cur != sid) {
                        _ = pass.bindShader(stage, sid);
                        changed = true;
                    }
                }
            }
            zgui.setCursorScreenPos(.{ x0 + pad, y + fh + zgui.getStyle().item_spacing[1] });
        };

        switch (pass.exec) {
            inline else => |*p| {
                var mTag = std.meta.activeTag(p.mode);
                UiKit.labeledRow("mode", false);
                if (UiKit.enumCombo("##mode", &mTag)) {
                    p.mode = switch (mTag) {
                        inline else => |t| @unionInit(@TypeOf(p.mode), @tagName(t), .{}),
                    };
                    changed = true;
                }
                switch (p.mode) {
                    inline else => |*mp| if (UiKit.editFields(&st.text, mp, &.{ "access", "stage" })) {
                        changed = true;
                    },
                }
            },
        }
        if (pass.exec == .compute and pass.exec.compute.mode == .direct) {
            changed = drawDispatchTargetTex(ctx, pass.exec.compute.comp, &pass.exec.compute.mode.direct.dispatchTargetTex) or changed;
        }
        if (pass.exec == .vertex) {
            const vtx = &pass.exec.vertex.vtx;
            changed = editSubList(ctx, &vtx.vertexBufs, "Vertex Buffers", "+ VBuf", "VBuf", 700, &.{ "access", "stage" }, alpha) or changed;
            changed = editSubList(ctx, &vtx.vertexAttribs, "Vertex Attribs", "+ Attrib", null, 800, &.{}, alpha) or changed;
        }
        if (pass.graphics()) |gfx| {
            changed = editSubList(ctx, &gfx.colorAtts, "Color Atts", "+ Color", "Color", 500, &.{}, alpha) or changed;
            var hasDepth = gfx.depthStencilAtt != null;
            if (zgui.checkbox("Depth / Stencil##ds", .{ .v = &hasDepth })) {
                gfx.depthStencilAtt = if (hasDepth) .{} else null;
                changed = true;
            }
            if (gfx.depthStencilAtt) |*ds| {
                zgui.indent(.{});
                defer zgui.unindent(.{});
                if (ds.access == .ReadOnly) {
                    changed = UiKit.editFields(&st.text, ds, &.{"clear"}) or changed;
                } else if (UiKit.editFields(&st.text, ds, &.{})) {
                    if (ds.access == .ReadOnly) ds.clear = null;
                    changed = true;
                }
            }
            const ov = UiKit.overrideCount(RenderState, &gfx.renderState);
            if (if (ov > 0) UiKit.treeNodeFmt("RenderState  ({d} override{s})###rs", .{ ov, if (ov == 1) "" else "s" }) else zgui.treeNode("RenderState###rs")) {
                defer zgui.treePop();
                if (ov > 0 and zgui.smallButton("Reset RenderState##rsr")) {
                    gfx.renderState = .{};
                    changed = true;
                }
                changed = UiKit.editFields(&st.text, &gfx.renderState, &.{}) or changed;
            }
        }
        if (ctx.d.cachedSlots.getConstPtrByKeySave(id)) |cs| {
            if (cs.hasError) zgui.textColored(C.err, "ERR: {s}", .{cs.errorMsg.get()});
            if (UiKit.treeNodeFmt("Cached PassSlots ({d})###slots", .{cs.slots.len})) {
                defer zgui.treePop();
                for (cs.slots.constSlice()) |*slot| {
                    zgui.textColored(if (slot.isWrite) C.warn else C.muted, "{s} | {s} | {s}#{d} [{s}]", .{ slot.name.get(), @tagName(slot.kind), @tagName(slot.key), slot.key.rawId(), if (slot.isWrite) "RW" else "R" });
                }
            }
        }
        return changed;
    }

    fn editSubList(ctx: *Ctx, list: anytype, comptime heading: []const u8, comptime addLbl: [:0]const u8, comptime namePrefix: ?[]const u8, idBase: i32, comptime skip: []const []const u8, alpha: f32) bool {
        const Item = @typeInfo(@TypeOf(list.buffer)).array.child;
        const cap = @typeInfo(@TypeOf(list.buffer)).array.len;
        if (!UiKit.treeNodeFmt("{s} ({d}/{d})###list{d}", .{ heading, list.len, cap, idBase })) return false;
        defer zgui.treePop();
        var changed = false;
        var rmIdx: ?u32 = null;
        const fh = zgui.getFrameHeight();
        for (list.slice(), 0..) |*it, i| {
            zgui.pushIntId(idBase + @as(i32, @intCast(i)));
            defer zgui.popId();
            zgui.setNextItemAllowOverlap();
            const open = if (comptime @hasField(Item, "name"))
                UiKit.treeNodeFmt("{s}###e", .{it.name.get()})
            else
                UiKit.treeNodeFmt("#{d}###e", .{i});
            const right = zgui.getItemRectMax();
            const keep = zgui.getCursorScreenPos();
            if (UiKit.iconButton("##rm", .{ right[0] - fh * 0.5, right[1] - fh * 0.5 }, fh * 0.85, .close, C.err, alpha)) rmIdx = @intCast(i);
            zgui.setCursorScreenPos(keep);
            if (open) {
                if (UiKit.editFields(&ctx.st.text, it, skip)) changed = true;
                zgui.treePop();
            }
        }
        if (rmIdx) |ri| {
            list.removeInOrder(ri);
            changed = true;
        }
        if (list.len < cap and zgui.smallButton(addLbl)) {
            var item: Item = .{};
            if (comptime namePrefix != null and @hasField(Item, "name")) {
                var nb: [spe.NAME_CAP]u8 = undefined;
                item.name.fill(std.fmt.bufPrint(&nb, "{s}_{d}", .{ namePrefix.?, list.len }) catch namePrefix.?);
            }
            if (comptime @hasField(Item, "binding") and !@hasField(Item, "location")) item.binding = @intCast(list.len);
            if (comptime @hasField(Item, "location")) item.location = @intCast(list.len);
            list.append(item) catch {};
            changed = true;
        }
        return changed;
    }

    fn drawDispatchTargetTex(ctx: *Ctx, compId: ?ic.ShaderId, target: *?ic.ShaderInputId) bool {
        UiKit.labeledRow("targetTex", target.* != null);
        var pBuf: [64]u8 = undefined;
        const prev: [:0]const u8 = if (target.*) |tid|
            (if (ctx.d.shaderInputs.getConstPtrByKeySave(tid)) |inp| (std.mem.printSentinel(&pBuf, "{s}", .{inp.name.get()}, 0) catch "?") else "<missing>")
        else
            "<none>";
        var changed = false;
        if (zgui.beginCombo("##dtex", .{ .preview_value = prev })) {
            defer zgui.endCombo();
            if (zgui.selectable("<none>", .{ .selected = target.* == null }) and target.* != null) {
                target.* = null;
                changed = true;
            }
            if (compId) |cid| if (ctx.d.shaderDefs.getConstPtrByKeySave(cid)) |sh| for (sh.inputAccesses.constSlice()) |acc| {
                if (acc.access != .tex) continue;
                const inp = ctx.d.shaderInputs.getConstPtrByKeySave(acc.inputId) orelse continue;
                var oBuf: [64]u8 = undefined;
                const optLbl = std.mem.printSentinel(&oBuf, "{s}##{d}", .{ inp.name.get(), acc.inputId.val() }, 0) catch continue;
                if (zgui.selectable(optLbl, .{ .selected = target.* == acc.inputId }) and target.* != acc.inputId) {
                    target.* = acc.inputId;
                    changed = true;
                }
            };
        }
        return changed;
    }

    // --- Bezier Wires (pre-blended flat colors, dark casing on active chain, midpoint disconnect) ---

    const WireKind = union(enum) {
        inToSh: struct { inputId: ic.ShaderInputId, shaderId: ic.ShaderId },
        shToPass: struct { shaderId: ic.ShaderId, passId: ic.PassDefId, stage: ShaderStage },
    };

    const HotWire = struct {
        hit: bool = false,
        dist: f32 = -1.0,
        kind: WireKind = undefined,
        p: [4][2]f32 = undefined,
    };

    fn drawWires(ctx: *Ctx) bool {
        const d = ctx.d;
        const st = ctx.st;
        const dl = zgui.getWindowDrawList();
        const mouse = zgui.getMousePos();
        const canHover = st.drag == null and st.splitDrag == null and ctx.hoverNext == null and !UiKit.anyPopupOpen() and
            mouse[0] >= ctx.wsMin[0] and mouse[0] <= ctx.wsMax[0] and
            mouse[1] >= ctx.wsMin[1] and mouse[1] <= ctx.wsMax[1];
        var hot = HotWire{ .dist = if (canHover) 6.0 * ctx.z else -1.0 };

        dl.pushClipRect(.{ .pmin = ctx.wsMin, .pmax = ctx.wsMax, .intersect_with_current = true });
        defer dl.popClipRect();

        // Dimmed wires first, active/chain wires on top
        for ([_]bool{ true, false }) |dimmedPass| {
            for (d.shaderDefs.getConstItems(), 0..) |*sh, si| {
                const sid = d.shaderDefs.getKeyByIndex(@intCast(si));
                if (!ctx.has(1, sid.val(), F_DRAWN)) continue;
                for (sh.inputAccesses.constSlice(), 0..) |acc, j| {
                    const inId = acc.inputId;
                    if (!ctx.has(0, inId.val(), F_DRAWN)) continue;
                    const inp = d.shaderInputs.getConstPtrByKeySave(inId) orelse continue;
                    const dimmed = isDimmed(ctx, ctx.has(0, inId.val(), F_CHAIN) and ctx.has(1, sid.val(), F_CHAIN));
                    if (dimmed != dimmedPass) continue;
                    drawWire(ctx, dl, st.outPos[0][inId.val()], st.accPos[sid.val()][j], inputColor(ctx, inp), dimmed, mouse, &hot, .{ .inToSh = .{ .inputId = inId, .shaderId = sid } });
                }
            }
            for (d.passDefs.getConstItems(), 0..) |*pass, pi| {
                const pid = d.passDefs.getKeyByIndex(@intCast(pi));
                if (!ctx.has(2, pid.val(), F_DRAWN)) continue;
                for (std.enums.values(ShaderStage)) |stage| {
                    if (pass.getShader(stage)) |sid| if (ctx.has(1, sid.val(), F_DRAWN)) if (d.shaderDefs.getConstPtrByKeySave(sid)) |sh| {
                        const dimmed = isDimmed(ctx, ctx.has(1, sid.val(), F_CHAIN) and ctx.has(2, pid.val(), F_CHAIN));
                        if (dimmed == dimmedPass) {
                            drawWire(ctx, dl, st.outPos[1][sid.val()], st.slotPos[pid.val()][@intFromEnum(stage)], stageColor(ctx, sh.stage), dimmed, mouse, &hot, .{ .shToPass = .{ .shaderId = sid, .passId = pid, .stage = stage } });
                        }
                    };
                }
            }
        }

        if (!hot.hit) return false;
        dl.addBezierCubic(.{ .p1 = hot.p[0], .p2 = hot.p[1], .p3 = hot.p[2], .p4 = hot.p[3], .col = UiKit.col(C.bg, 1.0), .thickness = 5.2 * ctx.z });
        dl.addBezierCubic(.{ .p1 = hot.p[0], .p2 = hot.p[1], .p3 = hot.p[2], .p4 = hot.p[3], .col = UiKit.col(C.text, 1.0), .thickness = 3.1 * ctx.z });
        const mid = bezier(hot.p[0], hot.p[1], hot.p[2], hot.p[3], 0.5);
        const br = 9.0 * ctx.z;
        const dx = mouse[0] - mid[0];
        const dy = mouse[1] - mid[1];
        const onBadge = dx * dx + dy * dy <= (br + 3.0) * (br + 3.0);
        dl.addCircleFilled(.{ .p = mid, .r = if (onBadge) br * 1.15 else br, .col = UiKit.col(C.err, 1.0) });
        UiKit.icon(dl, mid, br * 0.55, .close, UiKit.col(C.text, 1.0));
        if ((onBadge and zgui.isMouseClicked(.left)) or zgui.isMouseClicked(.right)) disconnectWire(ctx, hot.kind);
        return true;
    }

    fn isDimmed(ctx: *const Ctx, inChain: bool) bool {
        return ctx.anchor != null and !inChain;
    }

    fn drawWire(ctx: *const Ctx, dl: zgui.DrawList, a: [2]f32, b: [2]f32, c: [4]f32, dimmed: bool, mouse: [2]f32, hot: *HotWire, kind: WireKind) void {
        const v = &ctx.st.view;
        const dx = @max(@abs(b[0] - a[0]) * 0.5, ctx.fs);
        const p = [4][2]f32{ a, .{ a[0] + dx, a[1] }, .{ b[0] - dx, b[1] }, b };
        if (dimmed and v.wirePct <= 0.0) return;
        const flat = if (!dimmed) c else UiKit.mix(C.bg, if (v.colorDim) c else C.muted, v.wirePct / 100.0);
        if (!dimmed and ctx.anchor != null) {
            dl.addBezierCubic(.{ .p1 = p[0], .p2 = p[1], .p3 = p[2], .p4 = p[3], .col = UiKit.col(C.bg, 1.0), .thickness = 5.0 * ctx.z });
        }
        const th: f32 = if (dimmed) 1.6 else 2.5;
        dl.addBezierCubic(.{ .p1 = p[0], .p2 = p[1], .p3 = p[2], .p4 = p[3], .col = UiKit.col(flat, 1.0), .thickness = th * ctx.z });
        if (hot.dist < 0.0) return;
        const pad = 12.0 * ctx.z;
        if (mouse[0] < @min(a[0], b[0]) - pad or mouse[0] > @max(a[0], b[0]) + pad or mouse[1] < @min(a[1], b[1]) - pad or mouse[1] > @max(a[1], b[1]) + pad) return;
        var prev = a;
        for (1..17) |i| {
            const pt = bezier(p[0], p[1], p[2], p[3], @as(f32, @floatFromInt(i)) / 16.0);
            const dist = distToSegment(mouse, prev, pt);
            if (dist < hot.dist) hot.* = .{ .hit = true, .dist = dist, .kind = kind, .p = p };
            prev = pt;
        }
    }

    fn disconnectWire(ctx: *Ctx, kind: WireKind) void {
        switch (kind) {
            .inToSh => |info| {
                var tmp = (ctx.d.shaderDefs.getConstPtrByKeySave(info.shaderId) orelse return).*;
                var i: usize = tmp.inputAccesses.len;
                while (i > 0) {
                    i -= 1;
                    if (tmp.inputAccesses.buffer[i].inputId == info.inputId) tmp.inputAccesses.removeInOrder(@intCast(i));
                }
                ctx.q.append(.{ .updateShader = .{ .id = info.shaderId, .item = tmp } });
            },
            .shToPass => |info| {
                var tmp = (ctx.d.passDefs.getConstPtrByKeySave(info.passId) orelse return).*;
                if (tmp.bindShader(info.stage, null)) ctx.q.append(.{ .updatePass = .{ .id = info.passId, .item = tmp } });
            },
        }
    }

    fn bezier(a: [2]f32, p1: [2]f32, p2: [2]f32, b: [2]f32, t: f32) [2]f32 {
        const u = 1.0 - t;
        return .{
            u * u * u * a[0] + 3.0 * u * u * t * p1[0] + 3.0 * u * t * t * p2[0] + t * t * t * b[0],
            u * u * u * a[1] + 3.0 * u * u * t * p1[1] + 3.0 * u * t * t * p2[1] + t * t * t * b[1],
        };
    }

    fn distToSegment(p: [2]f32, a: [2]f32, b: [2]f32) f32 {
        const abx = b[0] - a[0];
        const aby = b[1] - a[1];
        const len2 = abx * abx + aby * aby;
        const t = if (len2 > 0.0001) std.math.clamp(((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / len2, 0.0, 1.0) else 0.0;
        const dx = a[0] + abx * t - p[0];
        const dy = a[1] + aby * t - p[1];
        return @sqrt(dx * dx + dy * dy);
    }

    // --- Colors, Linking & Helpers ---

    fn inputColor(ctx: *const Ctx, inp: *const spe.ShaderInput) [4]f32 {
        return UiKit.saturate(INPUT_COLORS.get(std.meta.activeTag(inp.spec)), ctx.st.view.saturationPct / 100.0);
    }

    fn stageColor(ctx: *const Ctx, stage: ShaderStage) [4]f32 {
        return UiKit.saturate(STAGE_COLORS.get(stage), ctx.st.view.saturationPct / 100.0);
    }

    fn passColor(ctx: *const Ctx, pass: *const spe.PassDefinition) [4]f32 {
        return UiKit.saturate(PASS_COLORS.get(std.meta.activeTag(pass.exec)), ctx.st.view.saturationPct / 100.0);
    }

    fn canLink(d: *const Data, a: Ref, b: Ref) bool {
        if (a == .input and b == .shader) return Sys.canLinkInputToShader(d, a.input, b.shader);
        if (a == .shader and b == .input) return Sys.canLinkInputToShader(d, b.input, a.shader);
        if (a == .shader and b == .pass) return Sys.canLinkShaderToPass(d, a.shader, b.pass);
        if (a == .pass and b == .shader) return Sys.canLinkShaderToPass(d, b.shader, a.pass);
        return false;
    }

    fn applyLink(ctx: *Ctx, a: Ref, b: Ref) void {
        if (!canLink(ctx.d, a, b)) return;
        const left = if (a.col() < b.col()) a else b;
        const right = if (a.col() < b.col()) b else a;
        switch (left) {
            .input => |inId| {
                var tmp = ctx.d.shaderDefs.getConstPtrByKey(right.shader).*;
                tmp.inputAccesses.append(Sys.defaultAccessForInput(inId, ctx.d.shaderInputs.getConstPtrByKey(inId).spec)) catch return;
                ctx.q.append(.{ .updateShader = .{ .id = right.shader, .item = tmp } });
            },
            .shader => |sid| {
                var tmp = ctx.d.passDefs.getConstPtrByKey(right.pass).*;
                if (tmp.bindShader(ctx.d.shaderDefs.getConstPtrByKey(sid).stage, sid)) ctx.q.append(.{ .updatePass = .{ .id = right.pass, .item = tmp } });
            },
            .pass => {},
        }
    }

    fn cardSubtitle(comptime kind: Kind, item: anytype, buf: *[48]u8) []const u8 {
        return switch (kind) {
            .input => switch (item.spec) {
                .uniformBuf, .storageBuf => |*b| b.slangType.get(),
                .tex => |t| std.fmt.bufPrint(buf, "{s} {s}", .{ @tagName(t.dim), @tagName(t.elem) }) catch "",
            },
            .shader => blk: {
                const path = item.shaderFilePath.get();
                var i: usize = path.len;
                while (i > 0) {
                    i -= 1;
                    if (path[i] == '/' or path[i] == '\\') break :blk path[i + 1 ..];
                }
                break :blk path;
            },
            .pass => blk: {
                const ind: []const u8 = if (item.indirectBufConst() != null) " ind" else if (item.exec == .vertex and item.exec.vertex.mode == .indexed) " idx" else "";
                if (item.graphicsConst()) |g| break :blk std.fmt.bufPrint(buf, "{d}C{s}{s}", .{ g.colorAtts.len, if (g.depthStencilAtt != null) "+D" else "", ind }) catch "";
                break :blk if (ind.len > 0) "indirect" else "direct";
            },
        };
    }

    fn refExists(d: *const Data, r: Ref) bool {
        return switch (r) {
            inline else => |id, tag| Sys.mapConst(d, tag).isKeyUsed(id),
        };
    }

    fn refName(d: *const Data, r: Ref) []const u8 {
        return switch (r) {
            inline else => |id, tag| if (Sys.mapConst(d, tag).getConstPtrByKeySave(id)) |x| x.name.get() else "?",
        };
    }
};
