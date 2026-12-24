const RenderAssignerQueue = @import("../renderAssigner/RenderAssignerQueue.zig").RenderAssignerQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const ViewportGpuData = @import("ViewportTypes.zig").ViewportGpuData;
const LinkedMap = @import("../.structures/LinkedMap.zig").LinkedMap;
const WindowData = @import("../window/WindowData.zig").WindowData;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const KeyPool = @import("../.structures/KeyPool.zig").KeyPool;
const EngineData = @import("../EngineData.zig").EngineData;
const Viewport = @import("ViewportTypes.zig").Viewport;
const rc = @import("../.configs/renderConfig.zig");
const std = @import("std");

pub const ViewportData = struct {
    updateCounter: u64 = 0,
    viewportPool: KeyPool(u8, rc.MAX_VIEWPORTS) = .{},
    viewports: LinkedMap(Viewport, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    dirtyViewports: LinkedMap(void, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    activeViewportIds: LinkedMap(ViewportId, rc.MAX_VIEWPORTS, ViewportId, rc.MAX_VIEWPORTS) = .{},
    selectedViewportId: ?ViewportId = null,
};

pub const ViewportSys = struct {
    pub fn update(self: *ViewportData, windowData: *const WindowData, assignerQueue: *RenderAssignerQueue, memoryMan: *MemoryManager) !void {
        self.selectedViewportId = null;

        if (windowData.mainWindowId) |windowId| {
            const mainWindow = windowData.windows.getConstPtrByKey(windowId);

            if (mainWindow.viewIds.constSlice().len > 0) {
                self.selectedViewportId = mainWindow.viewIds.constSlice()[0]; // ONLY TAKES FIRST!
            }
        }

        self.activeViewportIds.clear();

        for (windowData.activeWindows.constSlice()) |window| {
            for (window.viewIds.constSlice()) |viewId| {
                if (self.activeViewportIds.isKeyUsed(viewId) == false) {
                    self.activeViewportIds.insert(viewId, viewId);
                }
            }
        }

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
