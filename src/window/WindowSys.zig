const RendererOutQueue = @import("../render/RendererOutQueue.zig").RendererOutQueue;
const RendererQueue = @import("../render/RendererQueue.zig").RendererQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const InputQueue = @import("../input/InputQueue.zig").InputQueue;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const InputData = @import("../input/InputData.zig").InputData;
const WindowQueue = @import("WindowQueue.zig").WindowQueue;
const KeyEvent = @import("../input/InputSys.zig").KeyEvent;
const InputSys = @import("../input/InputSys.zig").InputSys;
const WindowData = @import("WindowData.zig").WindowData;
const Window = @import("../window/Window.zig").Window;
const UiData = @import("../ui/Ui.zig").UiData;
const sdl = @import("../.modules/sdl.zig").c;
const vk = @import("../.modules/vk.zig").c;
const std = @import("std");
const ig = @import("c");
const SDL_KEY_MAX = @import("../input/InputData.zig").InputData.SDL_KEY_MAX;

extern fn ImGui_ImplSDL3_ProcessEvent(event: *const anyopaque) bool;

pub const WindowSys = struct {
    pub fn init(self: *WindowData) !void {
        if (sdl.SDL_Init(sdl.SDL_INIT_VIDEO) != true) {
            std.log.err("SDL_Init failed: {s}\n", .{sdl.SDL_GetError()});
            return error.SdlInitFailed;
        }

        const windowProps = sdl.SDL_CreateProperties();
        if (windowProps == 0) {
            std.log.err("SDL_CreateProperties failed: {s}\n", .{sdl.SDL_GetError()});
            return error.WindowInitFailed;
        }
        self.windowProps = windowProps;
    }

    pub fn deinit(self: *WindowData) void {
        for (self.windows.getItems()) |*win| win.deinit();
        sdl.SDL_DestroyProperties(self.windowProps);
        sdl.SDL_Quit();
    }

    pub fn showPresentedWindows(self: *WindowData, rendererOutQueue: *RendererOutQueue) void {
        for (rendererOutQueue.get()) |event| {
            switch (event) {
                .framePresentedForWindow => |windowId| {
                    const hiddenWindow = self.windows.getPtrByKey(windowId);
                    hiddenWindow.show();
                    hiddenWindow.setOpacity(1.0);

                    if ((sdl.SDL_GetWindowFlags(hiddenWindow.handle) & sdl.SDL_WINDOW_MINIMIZED) != 0) {
                        hiddenWindow.restore();
                    }
                },
            }
        }
        rendererOutQueue.clear();
    }

    pub fn update(self: *WindowData, inputData: *const InputData, windowQueue: *WindowQueue, rendererQueue: *RendererQueue) !void {
        for (windowQueue.get()) |windowEvent| {
            switch (windowEvent) {
                .addWindow => |inf| try addWindow(self, inf.title.getCString(), inf.w, inf.h, inf.x, inf.y, inf.resize, inf.viewIds.constSlice(), inf.uiTags),
                .addDefaultWindow => try addWindow(self, "title", 1280, 720, 500, 500, true, &.{}, .{}),
                .deleteWindow => |inf| self.windows.getPtrByKey(inf.id).setState(.needDelete),
                .setUiTag => |inf| self.windows.getPtrByKey(inf.id).uiTag.set(inf.uiTag, inf.val),
                .setHeight => |inf| self.windows.getPtrByKey(inf.id).setHeight(inf.height),
                .setWidth => |inf| self.windows.getPtrByKey(inf.id).setWidth(inf.width),
                .setX => |inf| self.windows.getPtrByKey(inf.id).setX(inf.x),
                .setY => |inf| self.windows.getPtrByKey(inf.id).setY(inf.y),
                .setOpacity => |inf| self.windows.getPtrByKey(inf.id).setOpacity(inf.opacity),
                .setTitle => |inf| self.windows.getPtrByKey(inf.id).setTitle(inf.title),
                .setBordered => |inf| self.windows.getPtrByKey(inf.id).setBordered(inf.val),
                .setAllowResize => |inf| self.windows.getPtrByKey(inf.id).setAllowResize(inf.val),
                .setRelativeMouse => |inf| self.windows.getPtrByKey(inf.id).setRelativeMouseMode(inf.val),
                .appendViewport => |inf| try self.windows.getPtrByKey(inf.id).viewIds.append(inf.viewId),
                .removeViewport => |inf| self.windows.getPtrByKey(inf.id).viewIds.removeInOrder(inf.index),
                .swapViewports => |inf| self.windows.getPtrByKey(inf.id).viewIds.swap(inf.index1, inf.index2),
            }
        }
        windowQueue.clear();

        try if (inputData.toggleFullscreen) toggleMainFullscreen(self);
        if (inputData.toggleImgui) toogleUiMode(self);

        for (self.changedWindows.constSlice()) |changedWindow| {
            try rendererQueue.append(.{ .updateWindowState = changedWindow });
        }

        cleanupChangesWindows(self);
    }

    pub fn updateActiveWindows(self: *WindowData) !void {
        self.activeWindows.clear();
        for (self.windows.getConstItems()) |*window| {
            if (window.state == .active) try self.activeWindows.append(window.*);
        }
    }

    fn addWindow(self: *WindowData, title: [:0]const u8, w: c_int, h: c_int, x: c_int, y: c_int, resize: bool, viewIds: []const ViewportId, uiTags: Window.UiTags) !void {
        const props = self.windowProps;
        const flags = sdl.SDL_WINDOW_VULKAN | sdl.SDL_WINDOW_RESIZABLE | sdl.SDL_WINDOW_HIDDEN | sdl.SDL_WINDOW_TRANSPARENT; // | sdl.SDL_WINDOW_BORDERLESS
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_FLAGS_NUMBER, @intCast(flags));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_X_NUMBER, @intCast(x));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_Y_NUMBER, @intCast(y));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_WIDTH_NUMBER, @intCast(w));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_HEIGHT_NUMBER, @intCast(h));
        _ = sdl.SDL_SetStringProperty(props, sdl.SDL_PROP_WINDOW_CREATE_TITLE_STRING, title.ptr);

        const window = try Window.init(props, Window.WindowExtent{ .width = @intCast(w), .height = @intCast(h) }, resize, viewIds, title[0..title.len], uiTags);
        window.minimize();

        // window.setRelativeMouseMode(false);
        self.windows.upsert(window.id, window);

        try self.changedWindows.append(self.windows.getByKey(window.id));
        self.openWindows += 1;
        self.mainWindowId = window.id;
        std.debug.print("Window ID {} created\n", .{window.id});

        self.updateCounter += 1;
    }

    pub fn showErrorBox(title: [:0]const u8, message: [:0]const u8) void {
        _ = sdl.SDL_ShowSimpleMessageBox(sdl.SDL_MESSAGEBOX_ERROR, title.ptr, message.ptr, null);
    }

    fn cleanupChangesWindows(self: *WindowData) void {
        for (self.changedWindows.slice()) |tempWindow| {
            const actualWindow = self.windows.getPtrByKey(tempWindow.id);

            switch (tempWindow.state) {
                .needDelete => destroyWindow(self, actualWindow.id),
                .needUpdate, .needCreation => actualWindow.state = .active,
                .needActive => actualWindow.state = .active,
                .needInactive => actualWindow.state = .inactive,
                else => std.debug.print("WindowManager: Window {} State {s} should not need cleanup\n", .{ tempWindow.id.val(), @tagName(tempWindow.state) }),
            }
        }
        self.changedWindows.clear();
    }

    fn toogleUiMode(self: *WindowData) void {
        if (self.uiActive == true) self.uiActive = false else self.uiActive = true;
        if (self.mainWindowId) |windowId| self.windows.getPtrByKey(windowId).setRelativeMouseMode(!self.uiActive);
        std.debug.print("WindowSys: UI Toggle {}\n", .{self.uiActive});
    }

    pub fn pollEvents(self: *WindowData, uiData: *const UiData, inputQueue: *InputQueue) !void {
        var event: sdl.SDL_Event = undefined;

        if (self.openWindows == 0) {
            if (sdl.SDL_WaitEvent(&event)) { // On pause wait for an event and process
                try processEvent(self, inputQueue, &event);
                if (self.uiActive == true) processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
            while (sdl.SDL_PollEvent(&event)) { // drain remaining events
                try processEvent(self, inputQueue, &event);
                if (self.uiActive == true) processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
        } else {
            while (sdl.SDL_PollEvent(&event)) { // When active process all events in queue
                try processEvent(self, inputQueue, &event);
                if (self.uiActive == true) processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
        }
    }

    fn processGuiEvent(self: *const WindowData, uiData: *const UiData, windowId: ?WindowId, event: *const sdl.SDL_Event) void {
        if (!uiData.initialized) return;

        var targetId = windowId orelse if (self.mainWindowId) |mainWindow| mainWindow else return;

        if (windowId == null) { // Global Events pushed to main Window? (Are they actually?)
            if (self.mainWindowId) |mainWindow| {
                targetId = mainWindow;
            } else return;
        }

        if (!uiData.uiWindows.isKeyValid(targetId) or !uiData.uiWindows.isKeyUsed(targetId)) return;

        const ctx = uiData.uiWindows.getByKey(targetId).context;
        ig.igui_set_current_context(@ptrCast(ctx));
        _ = ImGui_ImplSDL3_ProcessEvent(event);
    }

    fn getEventWindowId(event: *sdl.SDL_Event) ?WindowId {
        return switch (event.type) {
            sdl.SDL_EVENT_MOUSE_BUTTON_DOWN, sdl.SDL_EVENT_MOUSE_BUTTON_UP => .id(event.button.windowID),
            sdl.SDL_EVENT_MOUSE_MOTION => .id(event.motion.windowID),
            sdl.SDL_EVENT_MOUSE_WHEEL => .id(event.wheel.windowID),
            sdl.SDL_EVENT_KEY_DOWN, sdl.SDL_EVENT_KEY_UP => .id(event.key.windowID),
            sdl.SDL_EVENT_TEXT_INPUT => .id(event.text.windowID),

            sdl.SDL_EVENT_WINDOW_FOCUS_LOST,
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED,
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED,
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED,
            sdl.SDL_EVENT_WINDOW_MINIMIZED,
            sdl.SDL_EVENT_WINDOW_RESTORED,
            sdl.SDL_EVENT_WINDOW_RESIZED,
            => .id(event.window.windowID),
            else => null,
        };
    }

    fn destroyWindow(self: *WindowData, windowId: WindowId) void {
        const window = self.windows.getByKey(windowId);
        window.deinit();
        self.windows.remove(windowId);

        self.updateCounter += 1;
    }

    fn toggleMainFullscreen(self: *WindowData) !void {
        if (self.mainWindowId) |windowId| {
            const window = self.windows.getPtrByKey(windowId);
            window.setOpacity(0);
            // window.hide();

            if (window.isFullscreen() == false) {
                // window.setBordered(false);
                window.setFullscreenBorderless(true);
                std.debug.print("MAIN FULLSCREEN ON\n", .{});
            } else {
                window.setFullscreenBorderless(false);
                // window.setBordered(true);
                std.debug.print("MAIN FULLSCREEN OFF\n", .{});
            }
        }
    }

    fn processWindowEvent(self: *WindowData, event: *sdl.SDL_Event) !void {
        const id = event.window.windowID;
        const windowId: WindowId = .id(id);

        if (!self.windows.isKeyUsed(windowId)) return;

        var window = self.windows.getPtrByKey(windowId);

        switch (event.type) {
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST => {
                std.debug.print("Main Window Lost\n", .{});
                window.setRelativeMouseMode(false);
                self.mainWindowId = null;
                return; // Should not append window changes?
            },
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED => {
                std.debug.print("Main Window Set\n", .{});
                // const shouldBeRelative = if (self.uiActive == true) window.relativeMouse else false;
                window.setRelativeMouseMode(!self.uiActive);
                self.mainWindowId = windowId;
                return; // Should not append window changes?
            },
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED => { // (alternative) sdl.SDL_EVENT_WINDOW_RESIZED
                self.updateCounter += 1;

                const newExtent = window.getPixelExtent();
                if (window.extent.height == newExtent.height and window.extent.width == newExtent.width) return;
                if (window.state != .active or window.extent.width == 0 or window.extent.height == 0) return;

                window.extent = newExtent;
                window.setState(.needUpdate);
            },
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED => {
                if (window.getState() == .active) self.openWindows -= 1;
                window.hide();
                window.setState(.needDelete);
                self.mainWindowId = null;
            },
            sdl.SDL_EVENT_WINDOW_MINIMIZED, sdl.SDL_EVENT_WINDOW_OCCLUDED => {
                self.updateCounter += 1;

                self.openWindows -= 1;
                window.setState(.needInactive);
            },
            sdl.SDL_EVENT_WINDOW_RESTORED, sdl.SDL_EVENT_WINDOW_EXPOSED => {
                self.updateCounter += 1;

                if (window.getState() == .active) return;
                self.openWindows += 1;
                window.setState(.needActive);
            },
            else => {
                std.debug.print("Window Event {} could not be processed! \n", .{event.type});
                return;
            },
        }
        try self.changedWindows.append(window.*);
        std.debug.print("State of Window {} now {s}\n", .{ id, @tagName(window.state) });
    }

    fn processEvent(self: *WindowData, inputQueue: *InputQueue, event: *sdl.SDL_Event) !void {
        switch (event.type) {
            sdl.SDL_EVENT_QUIT => {
                self.appExit = true;
            },
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST,
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED,
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED,
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED,
            sdl.SDL_EVENT_WINDOW_MINIMIZED,
            sdl.SDL_EVENT_WINDOW_RESTORED,
            sdl.SDL_EVENT_WINDOW_RESIZED,
            => try processWindowEvent(self, event),

            // Route to InputSys
            sdl.SDL_EVENT_MOUSE_BUTTON_DOWN,
            sdl.SDL_EVENT_MOUSE_BUTTON_UP,
            sdl.SDL_EVENT_KEY_DOWN,
            sdl.SDL_EVENT_KEY_UP,
            => processKeyEvent(inputQueue, event),

            sdl.SDL_EVENT_MOUSE_MOTION,
            => processMouseEvent(inputQueue, event),
            else => {},
        }
    }

    fn processKeyEvent(inputQueue: *InputQueue, event: *const sdl.SDL_Event) void {
        var keyEvent: KeyEvent = undefined;

        switch (event.type) {
            sdl.SDL_EVENT_MOUSE_BUTTON_DOWN => keyEvent = .{ .key = @as(c_uint, event.button.button) + SDL_KEY_MAX, .event = .pressed },
            sdl.SDL_EVENT_MOUSE_BUTTON_UP => keyEvent = .{ .key = @as(c_uint, event.button.button) + SDL_KEY_MAX, .event = .released },
            sdl.SDL_EVENT_KEY_DOWN => keyEvent = .{ .key = event.key.scancode, .event = .pressed },
            sdl.SDL_EVENT_KEY_UP => keyEvent = .{ .key = event.key.scancode, .event = .released },
            else => {
                std.debug.print("Key Event {} could not be processed! \n", .{event.type});
                return;
            },
        }
        inputQueue.append(.{ .keyEvent = keyEvent });
    }

    fn processMouseEvent(inputQueue: *InputQueue, event: *const sdl.SDL_Event) void {
        inputQueue.append(.{ .mouseMove = .{ .x = event.motion.xrel, .y = event.motion.yrel } });
    }
};
