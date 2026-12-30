const builtin = @import("builtin");
const zgui = @import("zgui");
const ig = @import("c");
const std = @import("std");

// Shared Studio Theme + Stateless Drawing Primitives + ID-Safe Comptime Property Editor
// Intentionally decoupled from domain systems, ID pools, and ZON serialization.

pub const FONT_SIZE: f32 = 16;

pub const C = struct {
    pub const bg = rgb(0x0E1015);
    pub const panel = rgb(0x141820);
    pub const card = rgb(0x1B202B);
    pub const cardBody = rgb(0x141821);
    pub const cardHover = rgb(0x262E3E);
    pub const frame = rgb(0x11141B);
    pub const frameHover = rgb(0x191E29);
    pub const border = rgb(0x2E3647);
    pub const text = rgb(0xEAEFF7);
    pub const muted = rgb(0x94A0B6);
    pub const dim = rgb(0x636E83);
    pub const primary = rgb(0x3B82F6);
    pub const ok = rgb(0x4ADE80);
    pub const warn = rgb(0xFACC15);
    pub const err = rgb(0xF87171);
};

pub fn rgb(comptime hex: u24) [4]f32 {
    return .{ @as(f32, @floatFromInt(hex >> 16)) / 255.0, @as(f32, @floatFromInt((hex >> 8) & 0xFF)) / 255.0, @as(f32, @floatFromInt(hex & 0xFF)) / 255.0, 1.0 };
}

pub fn mix(a: [4]f32, b: [4]f32, t: f32) [4]f32 {
    return .{ a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, 1.0 };
}

// s = 0 gray, 1 unchanged, > 1 more saturated (pushed away from luma)
pub fn saturate(c: [4]f32, s: f32) [4]f32 {
    const l = c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114;
    return .{ std.math.clamp(l + (c[0] - l) * s, 0, 1), std.math.clamp(l + (c[1] - l) * s, 0, 1), std.math.clamp(l + (c[2] - l) * s, 0, 1), c[3] };
}

// Pre-blended opaque color against bg (dimming with zero alpha overlap hotspots)
pub fn col(c: [4]f32, alpha: f32) u32 {
    return zgui.colorConvertFloat4ToU32(mix(C.bg, c, alpha));
}

pub fn applyTheme() void {
    const s = zgui.getStyle();
    s.setColorsBuiltin(.dark);
    s.window_padding = .{ 8, 8 };
    s.frame_padding = .{ 8, 4 };
    s.item_spacing = .{ 6, 5 };
    s.item_inner_spacing = .{ 5, 4 };
    s.indent_spacing = 14;
    s.scrollbar_size = 10;
    s.grab_min_size = 10;
    s.window_rounding = 0;
    s.child_rounding = 6;
    s.frame_rounding = 4;
    s.popup_rounding = 5;
    s.grab_rounding = 3;
    s.scrollbar_rounding = 6;
    s.window_border_size = 0;
    s.child_border_size = 1;
    s.frame_border_size = 1;
    s.popup_border_size = 1;
    // Engine samples atlas with tex.Load (no filtering): AA through vertex alpha
    s.anti_aliased_lines = true;
    s.anti_aliased_lines_use_tex = false;
    s.anti_aliased_fill = true;
    s.circle_tessellation_max_error = 0.10;
    s.curve_tessellation_tol = 0.50;

    const colors = [_]struct { zgui.StyleCol, [4]f32 }{
        .{ .text, C.text },                        .{ .text_disabled, C.dim },                    .{ .window_bg, C.bg },
        .{ .child_bg, .{ 0, 0, 0, 0 } },           .{ .popup_bg, C.card },                        .{ .border, C.border },
        .{ .frame_bg, C.frame },                   .{ .frame_bg_hovered, C.frameHover },          .{ .frame_bg_active, C.cardHover },
        .{ .scrollbar_bg, C.bg },                  .{ .scrollbar_grab, mix(C.bg, C.text, 0.14) }, .{ .scrollbar_grab_hovered, mix(C.bg, C.text, 0.26) },
        .{ .check_mark, C.primary },               .{ .slider_grab, C.primary },                  .{ .slider_grab_active, C.primary },
        .{ .button, C.card },                      .{ .button_hovered, C.cardHover },             .{ .button_active, mix(C.card, C.primary, 0.3) },
        .{ .header, mix(C.card, C.primary, 0.2) }, .{ .header_hovered, C.cardHover },             .{ .header_active, mix(C.card, C.primary, 0.35) },
        .{ .separator, C.border },                 .{ .tab, C.panel },                            .{ .tab_hovered, C.cardHover },
        .{ .tab_selected, C.card },                .{ .tab_selected_overline, C.primary },        .{ .text_selected_bg, .{ 0.23, 0.51, 0.96, 0.35 } },
        .{ .nav_cursor, C.primary },               .{ .title_bg, C.panel },                       .{ .title_bg_active, C.panel },
    };
    for (colors) |c| s.setColor(c[0], c[1]);
}

// Semibold UI font, oversampled and snapped for the unfiltered atlas
pub fn loadFont(io: std.Io, size: f32) void {
    const paths: []const [:0]const u8 = if (builtin.os.tag == .windows)
        &.{ "C:/Windows/Fonts/seguisb.ttf", "C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf" }
    else
        &.{ "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" };
    var cfg = zgui.FontConfig.init();
    cfg.size_pixels = size;
    cfg.oversample_h = 2;
    cfg.oversample_v = 2;
    cfg.pixel_snap_h = true;
    cfg.pixel_snap_v = true;
    cfg.glyph_offset = .{ 0, -1.5 };
    cfg.rasterizer_multiply = 1.12;
    for (paths) |p| {
        std.Io.Dir.accessAbsolute(io, p, .{}) catch continue;
        _ = zgui.io.addFontFromFileWithConfig(p, size, cfg, null);
        return;
    }
    _ = zgui.io.addFontDefault(null);
}

// Draw List Channels: content first, background after measuring, merged into one draw command
pub fn channelsSplit(n: c_int) void {
    ig.igui_dl_channels_split(n);
}
pub fn channel(i: c_int) void {
    ig.igui_dl_channels_set_current(i);
}
pub fn channelsMerge() void {
    ig.igui_dl_channels_merge();
}

// Drawing Primitives (CPU-clipped text: no scissor change, no extra draw command)
pub fn clippedText(dl: zgui.DrawList, pos: [2]f32, maxX: f32, text: []const u8, c: u32) void {
    textSized(dl, pos, maxX, text, c, zgui.getFontSize());
}

pub fn textSized(dl: zgui.DrawList, pos: [2]f32, maxX: f32, text: []const u8, c: u32, size: f32) void {
    if (maxX <= pos[0] + 1.0 or text.len == 0) return;
    const clip = [1][4]f32{.{ pos[0], pos[1] - size, maxX, pos[1] + size * 2 }};
    dl.addTextExtendedUnformatted(pos, c, text, .{ .font = null, .font_size = size, .cpu_fine_clip_rect = &clip });
}

pub fn pillWidth(text: []const u8) f32 {
    return @round(zgui.calcTextSize(text, .{})[0] * 0.76 + @round(zgui.getFontSize() * 0.76) * 0.75);
}

// Two-tone pill, returns width
pub fn pill(dl: zgui.DrawList, pos: [2]f32, h: f32, text: []const u8, accent: [4]f32, alpha: f32) f32 {
    const fs = @round(zgui.getFontSize() * 0.76);
    const w = pillWidth(text);
    dl.addRectFilled(.{ .pmin = pos, .pmax = .{ pos[0] + w, pos[1] + h }, .col = col(mix(C.card, accent, 0.40), alpha), .rounding = 3 });
    dl.addRectFilled(.{ .pmin = .{ pos[0] + 1, pos[1] + 1 }, .pmax = .{ pos[0] + w - 1, pos[1] + h - 1 }, .col = col(mix(C.card, accent, 0.14), alpha), .rounding = 2 });
    textSized(dl, .{ pos[0] + fs * 0.375, @round(pos[1] + (h - fs) * 0.5) }, pos[0] + w, text, col(accent, alpha), fs);
    return w;
}

pub fn socket(dl: zgui.DrawList, p: [2]f32, r: f32, c: [4]f32, filled: bool, hot: bool, alpha: f32) void {
    const dr = if (hot) r * 1.25 else r;
    if (hot) dl.addCircleFilled(.{ .p = p, .r = dr + 3, .col = col(mix(C.bg, C.ok, 0.36), alpha) });
    if (filled) {
        dl.addCircleFilled(.{ .p = p, .r = dr + 1.4, .col = col(C.card, alpha) });
        dl.addCircleFilled(.{ .p = p, .r = dr, .col = col(c, alpha) });
    } else {
        dl.addCircleFilled(.{ .p = p, .r = dr, .col = col(c, alpha) });
        dl.addCircleFilled(.{ .p = p, .r = @max(1.2, dr - @max(1.5, r * 0.36)), .col = col(C.card, alpha) });
    }
}

pub const Icon = enum { right, down, up, close };

pub fn icon(dl: zgui.DrawList, c: [2]f32, s: f32, kind: Icon, color: u32) void {
    switch (kind) {
        .right => dl.addTriangleFilled(.{ .p1 = .{ c[0] - s * 0.6, c[1] - s }, .p2 = .{ c[0] + s * 0.85, c[1] }, .p3 = .{ c[0] - s * 0.6, c[1] + s }, .col = color }),
        .down => dl.addTriangleFilled(.{ .p1 = .{ c[0] - s, c[1] - s * 0.6 }, .p2 = .{ c[0] + s, c[1] - s * 0.6 }, .p3 = .{ c[0], c[1] + s * 0.85 }, .col = color }),
        .up => dl.addTriangleFilled(.{ .p1 = .{ c[0] - s, c[1] + s * 0.6 }, .p2 = .{ c[0] + s, c[1] + s * 0.6 }, .p3 = .{ c[0], c[1] - s * 0.85 }, .col = color }),
        .close => {
            const d = s * 0.82;
            const th = @max(1.3, s * 0.34);
            dl.addLine(.{ .p1 = .{ c[0] - d, c[1] - d }, .p2 = .{ c[0] + d, c[1] + d }, .col = color, .thickness = th });
            dl.addLine(.{ .p1 = .{ c[0] + d, c[1] - d }, .p2 = .{ c[0] - d, c[1] + d }, .col = color, .thickness = th });
        },
    }
}

// Square icon button centered on `c`, hover fill stays inside the square
pub fn iconButton(id: [:0]const u8, c: [2]f32, size: f32, kind: Icon, hoverCol: [4]f32, alpha: f32) bool {
    const h = @round(size * 0.5);
    zgui.setCursorScreenPos(.{ c[0] - h, c[1] - h });
    const clicked = zgui.invisibleButton(id, .{ .w = h * 2, .h = h * 2 });
    const hot = zgui.isItemHovered(.{}) and !anyPopupOpen();
    const dl = zgui.getWindowDrawList();
    if (hot) dl.addRectFilled(.{ .pmin = .{ c[0] - h, c[1] - h }, .pmax = .{ c[0] + h, c[1] + h }, .col = col(C.cardHover, alpha), .rounding = 3 });
    icon(dl, c, size * 0.3, kind, col(if (hot) hoverCol else C.muted, alpha));
    return clicked;
}

// Rounded rect outline walked as a closed polyline and emitted as dashes
pub fn dashedRect(dl: zgui.DrawList, pmin: [2]f32, pmax: [2]f32, r: f32, c: u32, th: f32, dash: f32) void {
    var pts: [28][2]f32 = undefined;
    const centers = [4][2]f32{ .{ pmax[0] - r, pmin[1] + r }, .{ pmax[0] - r, pmax[1] - r }, .{ pmin[0] + r, pmax[1] - r }, .{ pmin[0] + r, pmin[1] + r } };
    for (centers, 0..) |cc, ci| for (0..7) |s| {
        const a = (@as(f32, @floatFromInt(ci)) - 1 + @as(f32, @floatFromInt(s)) / 6) * std.math.pi / 2;
        pts[ci * 7 + s] = .{ cc[0] + @cos(a) * r, cc[1] + @sin(a) * r };
    };
    var on = true;
    var left = dash;
    for (0..pts.len) |i| {
        var a = pts[i];
        const b = pts[(i + 1) % pts.len];
        var segLen = @sqrt((b[0] - a[0]) * (b[0] - a[0]) + (b[1] - a[1]) * (b[1] - a[1]));
        while (segLen > 0.001) {
            const step = @min(left, segLen);
            const t = step / segLen;
            const m = [2]f32{ a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t };
            if (on) dl.addLine(.{ .p1 = a, .p2 = m, .col = c, .thickness = th });
            a = m;
            segLen -= step;
            left -= step;
            if (left <= 0.001) {
                on = !on;
                left = if (on) dash else dash * 0.6;
            }
        }
    }
}

pub fn accentButton(label: [:0]const u8, active: bool, accent: [4]f32) bool {
    const c = [_][4]f32{ if (active) mix(C.card, accent, 0.24) else C.card, if (active) mix(C.card, accent, 0.34) else C.cardHover, if (active) accent else C.border, if (active) accent else C.text };
    zgui.pushStyleColor4f(.{ .idx = .button, .c = c[0] });
    zgui.pushStyleColor4f(.{ .idx = .button_hovered, .c = c[1] });
    zgui.pushStyleColor4f(.{ .idx = .border, .c = c[2] });
    zgui.pushStyleColor4f(.{ .idx = .text, .c = c[3] });
    defer zgui.popStyleColor(.{ .count = 4 });
    return zgui.button(label, .{});
}

pub fn anyPopupOpen() bool {
    return zgui.isPopupOpen("", zgui.PopupFlags.any_popup);
}

pub fn enumCombo(label: [:0]const u8, ptr: anytype) bool {
    const E = @TypeOf(ptr.*);
    if (!zgui.beginCombo(label, .{ .preview_value = @tagName(ptr.*) })) return false;
    defer zgui.endCombo();
    for (std.enums.values(E)) |v| if (zgui.selectable(@tagName(v), .{ .selected = v == ptr.* }) and v != ptr.*) {
        ptr.* = v;
        return true;
    };
    return false;
}

// Local text buffer commits only on deactivation or `commit` (avoids firing queue updates every keystroke)
pub const TextState = struct { id: zgui.Ident = 0, commit: bool = false, buf: [128:0]u8 = @splat(0) };

pub fn textField(st: *TextState, label: [:0]const u8, str: anytype) bool {
    const cap = comptime @typeInfo(@TypeOf(str.content)).array.len - 1;
    comptime std.debug.assert(cap <= 128);
    const id = zgui.getStrIdZ(label);
    const cur = str.get();
    var tmp: [128:0]u8 = @splat(0);
    @memcpy(tmp[0..cur.len], cur);
    const buf = if (st.id == id) &st.buf else &tmp;
    _ = zgui.inputText(label, .{ .buf = buf[0..cap :0] });
    if (zgui.isItemActivated()) {
        st.id = id;
        st.buf = tmp;
    }
    if (st.id != id) return false;
    const done = !zgui.isItemActive();
    if (done) st.id = 0;
    const text = std.mem.sliceTo(&st.buf, 0);
    if (!st.commit and !(done and zgui.isItemDeactivatedAfterEdit())) return false;
    if (std.mem.eql(u8, text, cur)) return false;
    str.fill(text);
    return true;
}

// Display text may change while the id after ### stays stable
pub fn treeNodeFmt(comptime fmt: []const u8, args: anytype) bool {
    var buf: [96]u8 = undefined;
    return zgui.treeNode(std.mem.printSentinel(&buf, fmt, args, 0) catch "...###overflow");
}

// Label in a value column aligned across rows (pushed right if label is wider)
pub fn labeledRow(label: []const u8, highlight: bool) void {
    zgui.alignTextToFramePadding();
    zgui.textColored(if (highlight) C.warn else C.muted, "{s}", .{label});
    zgui.sameLine(.{ .offset_from_start_x = @max(zgui.getFontSize() * 7.2, zgui.getItemRectMax()[0] - zgui.getWindowPos()[0] + zgui.getFontSize() * 0.5) });
}

// --- ID-Safe Comptime Property Editor ---
// Skips non-exhaustive IDs, optionals of IDs, FixedLists, and unions; never mutates ID pools.
// Reads defaults via Zig 0.17.1 field_attrs[i].defaultValue(F); groups fooX/Y/Z(/W) and x/y/z(/w) scalars;
// uses native zgui.colorEdit4 for RGBA and zgui.dragScalarN for 2-4 scalar vectors.

fn isString(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @hasField(T, "content") and @hasField(T, "len") and @hasDecl(T, "fill");
}

fn isList(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @hasField(T, "buffer") and @hasField(T, "len") and @hasDecl(T, "constSlice");
}

fn isId(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .@"enum" => |e| e.mode == .nonexhaustive,
        .optional => |o| isId(o.child),
        else => false,
    };
}

fn isScalar(comptime T: type) bool {
    return @typeInfo(T) == .int or @typeInfo(T) == .float;
}

fn isInlineStruct(comptime T: type) bool {
    if (@typeInfo(T) != .@"struct" or isString(T) or isList(T)) return false;
    const s = @typeInfo(T).@"struct";
    if (s.field_names.len < 2 or s.field_names.len > 4 or !isScalar(s.field_types[0])) return false;
    for (s.field_types) |F| if (F != s.field_types[0]) return false;
    return true;
}

fn isSkipped(comptime skip: []const []const u8, comptime name: []const u8) bool {
    inline for (skip) |s| if (std.mem.eql(u8, s, name)) return true;
    return false;
}

fn vecLen(comptime T: type, comptime i: usize) usize {
    const s = @typeInfo(T).@"struct";
    const f = s.field_names[i];
    if (!isScalar(s.field_types[i])) return 1;
    if (f.len == 1 and f[0] == 'x') {
        var n: usize = 1;
        while (n < 4 and i + n < s.field_names.len and s.field_types[i + n] == s.field_types[i] and std.mem.eql(u8, s.field_names[i + n], "yzw"[n - 1 .. n])) n += 1;
        return n;
    }
    if (f.len < 2 or f[f.len - 1] != 'X') return 1;
    var n: usize = 1;
    while (n < 4 and i + n < s.field_names.len and s.field_types[i + n] == s.field_types[i] and std.mem.eql(u8, s.field_names[i + n], f[0 .. f.len - 1] ++ [1]u8{"YZW"[n - 1]})) n += 1;
    return n;
}

// Plain values compare safely with std.meta.eql (Strings/FixedLists carry undefined bytes past len)
fn isPlain(comptime T: type) bool {
    if (isString(T) or isList(T)) return false;
    const fields: []const type = switch (@typeInfo(T)) {
        .@"struct" => |s| s.field_types,
        .@"union" => |u| u.field_types,
        .optional => |o| return isPlain(o.child),
        .bool, .int, .float, .@"enum" => return true,
        else => return false,
    };
    for (fields) |F| if (!isPlain(F)) return false;
    return true;
}

fn fieldDefault(comptime T: type, comptime parentDef: ?T, comptime i: usize) ?@typeInfo(T).@"struct".field_types[i] {
    const s = @typeInfo(T).@"struct";
    const F = s.field_types[i];
    if (!isPlain(F)) return null;
    if (parentDef) |pd| return @field(pd, s.field_names[i]);
    return s.field_attrs[i].defaultValue(F);
}

fn isOverride(comptime T: type, ptr: *const T, comptime parentDef: ?T, comptime i: usize) bool {
    const s = @typeInfo(T).@"struct";
    const F = s.field_types[i];
    if (comptime !isPlain(F)) return false;
    const def = comptime fieldDefault(T, parentDef, i);
    return if (def) |dv| !std.meta.eql(@field(ptr, s.field_names[i]), dv) else false;
}

fn isVecOverride(comptime T: type, ptr: *const T, comptime parentDef: ?T, comptime first: usize, comptime n: usize) bool {
    inline for (0..n) |c| if (isOverride(T, ptr, parentDef, first + c)) return true;
    return false;
}

pub fn overrideCount(comptime T: type, ptr: *const T) usize {
    return overrideCountDef(T, ptr, null);
}

fn overrideCountDef(comptime T: type, ptr: *const T, comptime parentDef: ?T) usize {
    const s = @typeInfo(T).@"struct";
    var n: usize = 0;
    inline for (0..s.field_names.len) |i| {
        const F = s.field_types[i];
        if (comptime !isId(F) and !isList(F) and @typeInfo(F) != .@"union") {
            n += @intFromBool(isOverride(T, ptr, parentDef, i));
        }
    }
    return n;
}

pub fn editFields(st: *TextState, ptr: anytype, comptime skip: []const []const u8) bool {
    return editFieldsDef(@TypeOf(ptr.*), st, ptr, null, skip);
}

fn editFieldsDef(comptime T: type, st: *TextState, ptr: *T, comptime parentDef: ?T, comptime skip: []const []const u8) bool {
    const names = @typeInfo(T).@"struct".field_names;
    var changed = false;
    comptime var i: usize = 0;
    inline while (i < names.len) : (i += 1) {
        const n = comptime vecLen(T, i);
        if (comptime n > 1 and !isSkipped(skip, names[i])) {
            const lbl = comptime if (names[i].len == 1) "xyzw"[0..n] else names[i][0 .. names[i].len - 1];
            changed = editVec(T, ptr, lbl, i, n, false, isVecOverride(T, ptr, parentDef, i, n)) or changed;
            i += n - 1;
        } else {
            const F = @FieldType(T, names[i]);
            if (comptime isId(F) or isList(F) or @typeInfo(F) == .@"union" or isSkipped(skip, names[i])) continue;
            const subDef = comptime fieldDefault(T, parentDef, i);
            changed = edit(F, st, names[i], &@field(ptr, names[i]), isOverride(T, ptr, parentDef, i), subDef, skip) or changed;
        }
    }
    return changed;
}

fn edit(comptime T: type, st: *TextState, comptime label: [:0]const u8, ptr: *T, highlight: bool, comptime defVal: ?T, comptime skip: []const []const u8) bool {
    zgui.pushStrIdZ(label);
    defer zgui.popId();

    if (comptime @typeInfo(T) == .@"struct" and !isString(T) and !isInlineStruct(T)) {
        const overrides = overrideCountDef(T, ptr, defVal);
        const open = if (overrides > 0) treeNodeFmt("{s}  ({d} override{s})###t", .{ label, overrides, if (overrides == 1) "" else "s" }) else zgui.treeNode(label);
        if (!open) return false;
        defer zgui.treePop();
        return editFieldsDef(T, st, ptr, defVal, skip);
    }

    labeledRow(label, highlight);
    switch (@typeInfo(T)) {
        .optional => |o| {
            var has = ptr.* != null;
            const toggled = zgui.checkbox("##has", .{ .v = &has });
            if (toggled) ptr.* = if (has) (if (@typeInfo(o.child) == .@"struct" and !isString(o.child)) o.child{} else std.mem.zeroes(o.child)) else null;
            const v = if (ptr.*) |*v| v else return toggled;
            if (comptime @typeInfo(o.child) != .@"struct" or isString(o.child) or isInlineStruct(o.child)) {
                zgui.sameLine(.{});
                return widget(st, v) or toggled;
            }
            zgui.indent(.{});
            defer zgui.unindent(.{});
            return editFieldsDef(o.child, st, v, null, skip) or toggled;
        },
        else => return widget(st, ptr),
    }
}

fn widget(st: *TextState, ptr: anytype) bool {
    const T = @TypeOf(ptr.*);
    if (comptime isString(T)) return textField(st, "##v", ptr);
    if (comptime isInlineStruct(T)) return editVec(T, ptr, "", 0, @typeInfo(T).@"struct".field_names.len, true, false);
    return switch (@typeInfo(T)) {
        .bool => zgui.checkbox("##v", .{ .v = ptr }),
        .int, .float => zgui.dragScalar("##v", T, .{ .v = ptr, .speed = if (@typeInfo(T) == .float) 0.01 else 0.25 }),
        .@"enum" => enumCombo("##v", ptr),
        else => @compileError("UiKit.widget: unsupported type " ++ @typeName(T)),
    };
}

// n same-typed scalar fields of T starting at `first` in one row (RGBA becomes colorEdit4)
fn editVec(comptime T: type, ptr: *T, comptime label: []const u8, comptime first: usize, comptime n: usize, comptime noLabel: bool, highlight: bool) bool {
    const names = @typeInfo(T).@"struct".field_names;
    const S = @FieldType(T, names[first]);
    var v: [n]S = undefined;
    inline for (0..n) |c| v[c] = @field(ptr, names[first + c]);
    zgui.pushStrId(label);
    defer zgui.popId();
    if (!noLabel) labeledRow(label, highlight);
    const isColor = comptime S == f32 and n == 4 and
        ((std.mem.eql(u8, names[first], "R") and std.mem.eql(u8, names[first + 3], "A")) or
            (std.mem.eql(u8, names[first], "red") and std.mem.eql(u8, names[first + 3], "alpha")));
    const changed = if (isColor)
        zgui.colorEdit4("##c", .{ .col = &v })
    else
        zgui.dragScalarN("##v", [n]S, .{ .v = &v, .speed = if (@typeInfo(S) == .float) 0.01 else 0.25 });
    if (changed) inline for (0..n) |c| {
        @field(ptr, names[first + c]) = v[c];
    };
    return changed;
}
