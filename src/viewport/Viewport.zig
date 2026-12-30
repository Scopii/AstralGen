const RenderAssignerQueue = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const ViewportGpuData = @import("ViewportTypes.zig").ViewportGpuData;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const WindowData = @import("../window/WindowData.zig").WindowData;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const ViewportQueue = @import("ViewportQueue.zig").ViewportQueue;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const InputData = @import("../input/InputData.zig").InputData;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const EngineData = @import("../EngineData.zig").EngineData;
const Viewport = @import("ViewportTypes.zig").Viewport;
const Window = @import("../window/Window.zig").Window;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const ViewportData = struct {
    updateCounter: u64 = 0,
    viewportPool: KeyPool(u8, rc.MAX_VIEWPORTS) = .{},
    viewports: LinkedMap(Viewport, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    dirtyViewports: LinkedMap(void, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    activeViewportIds: LinkedMap(ViewportId, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    windowSelectedViewports: LinkedMap(ViewportId, rc.MAX_WINDOWS, WindowId, rc.MAX_WINDOW_KEYSPACE) = .{},
    selectedViewportId: ?ViewportId = null,

    pub fn getWindowSelectedViewport(self: *const ViewportData, window: *const Window) ?ViewportId {
        const views = window.viewIds.constSlice();
        if (views.len == 0) return null;

        if (self.windowSelectedViewports.isKeyValid(window.id) and self.windowSelectedViewports.isKeyUsed(window.id)) {
            const saved = self.windowSelectedViewports.getByKey(window.id);
            if (self.viewports.isKeyValid(saved) and self.viewports.isKeyUsed(saved)) {
                for (views) |vid| if (vid == saved) return saved;
            }
        }

        const first = views[0];
        if (self.viewports.isKeyValid(first) and self.viewports.isKeyUsed(first)) return first;
        return null;
    }
};

pub const ViewportSys = struct {
    pub fn update(self: *ViewportData, viewportQueue: *ViewportQueue, windowData: *const WindowData, inputData: *const InputData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        // Consume Queue
        for (viewportQueue.get()) |event| {
            switch (event) {
                .createDefault => _ = try addViewport(self, .{}),
                .removeViewport => |inf| self.viewports.remove(inf.id),
                .setName => |inf| self.viewports.getPtrByKey(inf.id).name = inf.name,
                .setAreaX => |inf| self.viewports.getPtrByKey(inf.id).areaX = inf.areaX,
                .setAreaY => |inf| self.viewports.getPtrByKey(inf.id).areaY = inf.areaY,
                .setAreaWidth => |inf| self.viewports.getPtrByKey(inf.id).areaWidth = inf.areaWidth,
                .setAreaHeight => |inf| self.viewports.getPtrByKey(inf.id).areaHeight = inf.areaHeight,
                .setRenderCam => |inf| self.viewports.getPtrByKey(inf.id).renderCamId = inf.camId,
                .setViewCam => |inf| self.viewports.getPtrByKey(inf.id).viewCamId = inf.camId,
                .setOpacity => |inf| self.viewports.getPtrByKey(inf.id).opacity = inf.opacity,
                .appendOutputTuple => |inf| try self.viewports.getPtrByKey(inf.id).outputTuples.append(inf.outputTuple),
                .removeOutputTuple => |inf| self.viewports.getPtrByKey(inf.id).outputTuples.removeInOrder(inf.index),
                .swapOutputTuple => |inf| self.viewports.getPtrByKey(inf.id).outputTuples.swap(inf.index1, inf.index2),
            }
        }
        viewportQueue.clear();

        // Sweep closed windows from per-window viewport selections
        var wi: u32 = self.windowSelectedViewports.getLen();
        while (wi > 0) {
            wi -= 1;
            const wid = self.windowSelectedViewports.getKeyByIndex(wi);
            if (!windowData.windows.isKeyValid(wid) or !windowData.windows.isKeyUsed(wid)) {
                self.windowSelectedViewports.removeIndex(wi);
            }
        }

        // Update & Assign Selected Viewport (click hit-testing uses logical SDL window coordinates)
        self.selectedViewportId = null;

        if (windowData.getFocusedWindow()) |focusedWindow| {
            if (inputData.viewportSelectClick and inputData.mouseWindowId == focusedWindow.id) {
                if (hitTestWindowViewport(self, focusedWindow, inputData.cursorX, inputData.cursorY)) |hitId| {
                    if (self.windowSelectedViewports.isKeyValid(focusedWindow.id)) {
                        self.windowSelectedViewports.upsert(focusedWindow.id, hitId);
                    }
                }
            }
            self.selectedViewportId = self.getWindowSelectedViewport(focusedWindow);
        }

        // Filter Active Viewports
        self.activeViewportIds.clear();

        for (windowData.activeWindows.constSlice()) |window| {
            for (window.viewIds.constSlice()) |viewId| {
                if (self.activeViewportIds.isKeyUsed(viewId) == false) {
                    self.activeViewportIds.insert(viewId, viewId);
                }
            }
        }

        // Update GPU Buffer
        if (self.dirtyViewports.getLen() > 0) {
            const arena = memoryMan.getGlobalArena();
            const updatePtr = try arena.alloc(ViewportGpuData, rc.MAX_VIEWPORTS);

            for (self.viewports.getConstItems(), 0..) |viewport, i| {
                const viewportGpuData = ViewportGpuData{
                    .areaX = viewport.areaX,
                    .areaY = viewport.areaY,
                    .areaHeight = viewport.areaHeight,
                    .areaWidth = viewport.areaWidth,
                    .opacity = viewport.opacity,
                };
                updatePtr[i] = viewportGpuData;
            }

            // Send the packed array to the Renderer Queue
            try assignerQueue.append(.{ .updateBuffer = .{ .bufName = try .string("ViewportSB"), .data = std.mem.sliceAsBytes(updatePtr) } });

            self.dirtyViewports.clear();
        }
    }

    fn hitTestWindowViewport(self: *const ViewportData, window: *const Window, cursorX: f32, cursorY: f32) ?ViewportId {
        const logical = window.getExtent();
        if (logical.width <= 0 or logical.height <= 0) return null;
        const nx = cursorX / @as(f32, @floatFromInt(logical.width));
        const ny = cursorY / @as(f32, @floatFromInt(logical.height));
        if (nx < 0.0 or nx > 1.0 or ny < 0.0 or ny > 1.0) return null;

        // Reverse order so topmost viewport wins if viewports overlap
        const views = window.viewIds.constSlice();
        var i: usize = views.len;
        while (i > 0) {
            i -= 1;
            const vid = views[i];
            if (!self.viewports.isKeyValid(vid) or !self.viewports.isKeyUsed(vid)) continue;
            const vp = self.viewports.getConstPtrByKey(vid);
            if (nx >= vp.areaX and nx <= vp.areaX + vp.areaWidth and ny >= vp.areaY and ny <= vp.areaY + vp.areaHeight) {
                return vid;
            }
        }
        return null;
    }

    pub fn addViewport(self: *ViewportData, viewport: Viewport) !ViewportId {
        const key = self.viewportPool.tryReserveKey() orelse return error.NoFreeViewportId;
        const viewId: ViewportId = .id(key);

        self.viewports.upsert(viewId, viewport);
        self.dirtyViewports.upsert(viewId, {});
        self.updateCounter += 1;

        return viewId;
    }

    pub fn removeViewport(self: *ViewportData, viewId: ViewportId) !void {
        self.viewports.remove(viewId);
        if (self.dirtyViewports.isKeyUsed(viewId)) self.dirtyViewports.remove(viewId, {});
        self.viewportPool.freeKey(viewId.val());

        self.updateCounter += 1;
    }
};
