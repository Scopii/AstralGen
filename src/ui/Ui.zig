const RenderAssignerQueue = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const UiNode = @import("../render/types/pass/RenderNode.zig").UiNode;
const TexPassId = @import("../renderGraph/components.zig").TexPassId;
const FixedList = @import("../.structures/FixedList.zig").FixedList;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const EngineData = @import("../EngineData.zig").EngineData;
const Window = @import("../window/Window.zig").Window;
const rc = @import("../.configs/renderConfig.zig");
const zgui = @import("zgui");
const std = @import("std");
const ig = @import("c");

extern fn ImGui_ImplSDL3_InitForVulkan(window: *const anyopaque) bool;
extern fn ImGui_ImplSDL3_Shutdown() void;

pub const UiData = struct {
    pub const UiNodes = FixedList(UiNode, 64);
    pub const UiDraws = FixedList(UiNode.UiDraw, 1024);
    pub const UiWindow = struct { context: *anyopaque, hostOpen: bool = false, useTabs: bool = false, tabBarOpen: bool = false };

    uiWindows: LinkedMap(UiWindow, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOWS + 32) = .{},
    initialized: bool = false,
    baseContext: ?*anyopaque = null,
    fontAtlas: ?*anyopaque = null,
    contexts: LinkedMap(*anyopaque, rc.MAX_WINDOWS, u32, rc.MAX_WINDOWS + 32) = .{},

    uiNodes: UiNodes = .{},
    uiDraws: UiDraws = .{},
};

pub const UiSys = struct {
    pub fn init(ui: *UiData, memoryMan: *MemoryManager) !void {
        zgui.init(memoryMan.getAllocator());
        ui.baseContext = ig.igui_get_current_context();
        zgui.io.setBackendFlags(.{ .renderer_has_textures = true, .renderer_has_vtx_offset = true });

        // Force Atlas with Dummy Frame:
        zgui.io.setDisplaySize(1.0, 1.0);
        // zgui.io.setDeltaTime(1.0 / 60.0);
        zgui.newFrame();
        zgui.render();
        ui.fontAtlas = ig.igui_get_font_atlas();
        ui.initialized = true;
    }

    pub fn beginUiFrame(ui: *UiData, data: *const EngineData) !void {
        ui.uiNodes.clear();
        ui.uiDraws.clear();
        if (!ui.initialized or !data.window.uiActive) return;

        const deltaTime: f32 = @as(f32, @floatFromInt(data.time.deltaTime)) * 1e-9;

        for (data.window.activeWindows.constSlice()) |*window| {
            // Create or Select Context
            if (!ui.uiWindows.isKeyUsed(window.id)) {
                const context = ig.igui_create_context(@ptrCast(ui.fontAtlas));
                ui.uiWindows.upsert(window.id, .{ .context = @ptrCast(context) });
                ig.igui_set_current_context(@ptrCast(context));
                if (!ImGui_ImplSDL3_InitForVulkan(window.handle)) unreachable;
                zgui.io.setBackendFlags(.{ .renderer_has_textures = true, .renderer_has_vtx_offset = true });
            } else selectWindow(ui, window);

            const width: f32 = @floatFromInt(window.extent.width);
            const height: f32 = @floatFromInt(window.extent.height);
            zgui.io.setDisplaySize(width, height);
            zgui.io.setDeltaTime(deltaTime);
            zgui.newFrame();

            // Count Tabbed UIs (Demo is standalone)
            var tabTags = window.uiTag;
            tabTags.DemoUi = false;

            // const tabbedCount = @popCount(@as(u6, @bitCast(tabTags)));
            const tabbedCount = @popCount(@as(@Int(.unsigned, @bitSizeOf(Window.UiTags)), @bitCast(tabTags)));

            const uiWindow = ui.uiWindows.getPtrByKey(window.id);
            uiWindow.hostOpen = tabbedCount > 0;
            uiWindow.useTabs = tabbedCount > 1;
            uiWindow.tabBarOpen = false;
            if (!uiWindow.hostOpen) continue;

            // Host Window
            zgui.setNextWindowPos(.{ .x = 0.0, .y = 0.0 });
            zgui.setNextWindowSize(.{ .w = width, .h = height });
            zgui.pushStyleVar2f(.{ .idx = .window_padding, .v = .{ 0.0, 0.0 } });
            zgui.pushStyleVar1f(.{ .idx = .window_border_size, .v = 0.0 });

            const hostFlags: zgui.WindowFlags = .{ .no_move = true, .no_resize = true, .no_background = window.viewIds.len > 0, .no_title_bar = true };
            const open = zgui.begin(window.name.getCString(), .{ .flags = hostFlags });
            zgui.popStyleVar(.{ .count = 2 }); // Read at begin, popped so standalone windows don't inherit

            // Tab Styles stay pushed until endFrames
            zgui.pushStyleVar1f(.{ .idx = .tab_rounding, .v = 0.0 });
            zgui.pushStyleVar1f(.{ .idx = .tab_bar_border_size, .v = 0.0 });
            zgui.pushStyleColor4f(.{ .idx = .tab, .c = .{ 0.12, 0.13, 0.16, 1.0 } });
            zgui.pushStyleColor4f(.{ .idx = .tab_hovered, .c = .{ 0.24, 0.27, 0.34, 1.0 } });
            zgui.pushStyleColor4f(.{ .idx = .tab_selected, .c = .{ 0.20, 0.23, 0.30, 1.0 } });

            if (open and uiWindow.useTabs) {
                const barPos = zgui.getCursorScreenPos();
                const barH = zgui.getFrameHeight();
                zgui.getWindowDrawList().addRectFilled(.{
                    .pmin = barPos,
                    .pmax = .{ barPos[0] + width, barPos[1] + barH },
                    .col = zgui.colorConvertFloat4ToU32(.{ 0.08, 0.09, 0.11, 0.85 }),
                });
                uiWindow.tabBarOpen = zgui.beginTabBar("##WindowTabs", .{});
            }
        }
    }

    pub fn endUiFrame(ui: *UiData, data: *const EngineData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        if (!ui.initialized or !data.window.uiActive) return;

        for (data.window.activeWindows.constSlice()) |*window| {
            selectWindow(ui, window);
            const uiWindow = ui.uiWindows.getConstPtrByKey(window.id);

            if (uiWindow.tabBarOpen) zgui.endTabBar();
            if (uiWindow.hostOpen) {
                zgui.popStyleColor(.{ .count = 3 });
                zgui.popStyleVar(.{ .count = 2 });
                zgui.end();
            }
            zgui.render();
        }
        try processTextures(ui, assignerQueue, memoryMan);
        try extractDrawData(ui, data, assignerQueue, memoryMan);
    }

    pub fn beginTab(ui: *const UiData, window: *const Window, name: [:0]const u8) bool {
        const uiWindow = ui.uiWindows.getConstPtrByKey(window.id);
        if (uiWindow.tabBarOpen) return zgui.beginTabItem(name, .{});
        return !uiWindow.useTabs; // Single UI draws directly into host
    }

    pub fn endTab(ui: *const UiData, window: *const Window) void {
        if (ui.uiWindows.getConstPtrByKey(window.id).tabBarOpen) zgui.endTabItem();
    }

    pub fn selectWindow(ui: *const UiData, window: *const Window) void {
        ig.igui_set_current_context(@ptrCast(ui.uiWindows.getByKey(window.id).context));
    }

    fn processTextures(ui: *UiData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        if (ui.uiWindows.getLen() == 0) return; // at least one window context to access shared atlas

        ig.igui_set_current_context(@ptrCast(ui.uiWindows.getConstItems()[0].context));
        const texData = zgui.io.getFontsTexRef().tex_data orelse {
            std.debug.print("UI: texData is null\n", .{});
            return;
        };

        switch (texData.status) {
            .want_create, .want_updates => {
                // null check — atlas not baked yet (newFrame not called yet)
                if (texData.width == 0 or texData.height == 0) return;

                const width = texData.width;
                const height = texData.height;
                const pixelCount: usize = @intCast(width * height);
                const arena = memoryMan.getGlobalArena();

                const pixelBytes: []const u8 = blk: {
                    const bpp = texData.bytes_per_pixel;
                    if (bpp == 4) {
                        break :blk texData.pixels[0 .. pixelCount * 4];
                    } else if (bpp == 1) {
                        const expanded = try arena.alloc([4]u8, pixelCount);
                        for (0..pixelCount) |p| expanded[p] = .{ 255, 255, 255, texData.pixels[p] };
                        break :blk std.mem.sliceAsBytes(expanded);
                    } else return;
                };

                try assignerQueue.append(.{ .updateTexture = .{
                    .texName = try .string("ImguiFontTex"),
                    .data = pixelBytes,
                    .newExtent = .{ .width = @intCast(width), .height = @intCast(height), .depth = 1 },
                } });

                // texData.tex_id = @enumFromInt(@as(u64, rc.ImguiFontTex.val())); // Why was this needed before??

                texData.status = .ok;
            },
            .want_destroy => texData.status = .destroyed,
            .ok => {},
            else => {},
        }
    }

    fn extractDrawData(ui: *UiData, data: *const EngineData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        const arena = memoryMan.getGlobalArena();

        var totalVtxBytes: u32 = 0;
        var totalIdxBytes: u32 = 0;

        for (data.window.activeWindows.constSlice()) |*window| {
            selectWindow(ui, window);

            const drawData = zgui.getDrawData();
            totalVtxBytes += @intCast(drawData.total_vtx_count * @sizeOf(zgui.DrawVert));
            totalIdxBytes += @intCast(drawData.total_idx_count * @sizeOf(zgui.DrawIdx));
        }
        if (totalVtxBytes == 0 or totalIdxBytes == 0) return;

        const vtxBuffer = try arena.alloc(u8, totalVtxBytes);
        const idxBuffer = try arena.alloc(u8, totalIdxBytes);
        var vtxCursor: u32 = 0;
        var idxCursor: u32 = 0;
        var globalVtxOffset: i32 = 0;
        var globalIdxOffset: u32 = 0;

        for (data.window.activeWindows.constSlice()) |*window| {
            const firstDrawIndex = ui.uiDraws.len;
            selectWindow(ui, window);

            const drawData = zgui.getDrawData();
            if (drawData.total_vtx_count == 0) continue;

            for (drawData.cmd_lists.items[0..@intCast(drawData.cmd_lists_count)]) |cmdList| {
                const vtxData = cmdList.getVertexBuffer();
                const idxData = cmdList.getIndexBuffer();

                @memcpy(vtxBuffer[vtxCursor .. vtxCursor + vtxData.len * @sizeOf(zgui.DrawVert)], std.mem.sliceAsBytes(vtxData));
                @memcpy(idxBuffer[idxCursor .. idxCursor + idxData.len * @sizeOf(zgui.DrawIdx)], std.mem.sliceAsBytes(idxData));

                for (cmdList.getCmdBuffer()) |pcmd| {
                    if (pcmd.user_callback != null) continue;

                    // const rawId = @intFromEnum(pcmd.texture_ref.tex_id);
                    // const texPassId: TexPassId = if (rawId == 0) rc.ImguiFontTex else TexPassId.id(@as(u16, @intCast(rawId)));

                    const uiDraw = UiNode.UiDraw{
                        .drawTex = try .string("ImguiFontTex"), // texPassId
                        .clipRect = pcmd.clip_rect,
                        .vtxOffset = globalVtxOffset + @as(i32, @intCast(pcmd.vtx_offset)),
                        .idxOffset = globalIdxOffset + pcmd.idx_offset,
                        .elemCount = pcmd.elem_count,
                    };
                    ui.uiDraws.append(uiDraw) catch return error.UiDrawsFull;
                }

                vtxCursor += @intCast(vtxData.len * @sizeOf(zgui.DrawVert));
                idxCursor += @intCast(idxData.len * @sizeOf(zgui.DrawIdx));
                globalIdxOffset += @intCast(idxData.len);
                globalVtxOffset += @intCast(vtxData.len);
            }

            const lastDrawIndex = ui.uiDraws.len;

            ui.uiNodes.append(UiNode{
                .name = try .string(window.name.get()),
                .windowId = window.id,
                .displayPos = drawData.display_pos,
                .displaySize = drawData.display_size,
                .imguiVB = try .string("ImguiVB"),
                .imguiIB = try .string("ImguiIB"),
                .firstDrawIndex = @intCast(firstDrawIndex),
                .lastDrawIndex = @intCast(lastDrawIndex),
            }) catch return error.UiNodesFull;
        }

        try assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string("ImguiVB"), .data = vtxBuffer } });
        try assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string("ImguiIB"), .data = idxBuffer } });
    }

    pub fn deinit(ui: *UiData) void {
        if (!ui.initialized) return;

        for (ui.uiWindows.getItems()) |uiWindow| {
            ig.igui_set_current_context(@ptrCast(uiWindow.context));
            ImGui_ImplSDL3_Shutdown();
            ig.igui_destroy_context(@ptrCast(uiWindow.context));
        }
        ui.uiWindows.clear();
        ig.igui_set_current_context(@ptrCast(ui.baseContext));
        zgui.deinit();
        ui.initialized = false;
    }
};
