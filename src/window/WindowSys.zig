const RendererOutQueue = @import("../render/RendererOutQueue.zig").RendererOutQueue;
const RendererQueue = @import("../render/RendererQueue.zig").RendererQueue;
const MemoryManager = @import("../core/MemoryManager.zig").MemoryManager;
const ViewportId = @import("../.configs/idConfig.zig").ViewportId;
const InputQueue = @import("../input/InputQueue.zig").InputQueue;
const TexPassId = @import("../.configs/idConfig.zig").TexPassId;
const WindowId = @import("../.configs/idConfig.zig").WindowId;
const InputData = @import("../input/InputData.zig").InputData;
const WindowQueue = @import("WindowQueue.zig").WindowQueue;
const ModMask = @import("../input/InputQueue.zig").ModMask;
const WindowData = @import("WindowData.zig").WindowData;
const Window = @import("../window/Window.zig").Window;
const UiData = @import("../ui/Ui.zig").UiData;
const sdl = @import("../.modules/sdl.zig").c;
const vk = @import("../.modules/vk.zig").c;
const std = @import("std");
const ig = @import("c");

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
                .addWindow => |inf| try addWindow(self, inf.title.getCString(), inf.kind, inf.w, inf.h, inf.x, inf.y, inf.resize, inf.viewIds.constSlice(), inf.uiTags),
                .addDefaultWindow => try addWindow(self, "title", .render, 1280, 720, 500, 500, true, &.{}, .{}),
                .deleteWindow => |inf| self.windows.getPtrByKey(inf.id).setState(.needDelete),
                .setUiTag => |inf| {
                    const win = self.windows.getPtrByKey(inf.id);
                    win.uiTag.set(inf.uiTag, inf.val);
                    win.syncModeInvariants();
                },
                .setHeight => |inf| self.windows.getPtrByKey(inf.id).setHeight(inf.height),
                .setWidth => |inf| self.windows.getPtrByKey(inf.id).setWidth(inf.width),
                .setX => |inf| self.windows.getPtrByKey(inf.id).setX(inf.x),
                .setY => |inf| self.windows.getPtrByKey(inf.id).setY(inf.y),
                .setOpacity => |inf| self.windows.getPtrByKey(inf.id).setOpacity(inf.opacity),
                .setTitle => |inf| self.windows.getPtrByKey(inf.id).setTitle(inf.title),
                .setBordered => |inf| self.windows.getPtrByKey(inf.id).setBordered(inf.val),
                .setAllowResize => |inf| self.windows.getPtrByKey(inf.id).setAllowResize(inf.val),
                .setRelativeMouse => |inf| self.windows.getPtrByKey(inf.id).setRelativeMouseMode(inf.val),
                .setUiVisible => |inf| self.windows.getPtrByKey(inf.id).setUiVisible(inf.val),
                .setViewportCaptured => |inf| {
                    const win = self.windows.getPtrByKey(inf.id);
                    win.setViewportCaptured(inf.val and self.focusedWindowId == inf.id);
                },
                .appendViewport => |inf| {
                    const win = self.windows.getPtrByKey(inf.id);
                    std.debug.assert(win.isRender());
                    if (!win.isRender()) continue;
                    try win.viewIds.append(inf.viewId);
                    win.syncModeInvariants();
                },
                .removeViewport => |inf| {
                    const win = self.windows.getPtrByKey(inf.id);
                    win.viewIds.removeInOrder(inf.index);
                    win.syncModeInvariants();
                },
                .swapViewports => |inf| self.windows.getPtrByKey(inf.id).viewIds.swap(inf.index1, inf.index2),
            }
        }
        windowQueue.clear();

        if (inputData.hasAction(.toggleFullscreen)) toggleFocusedFullscreen(self);
        if (inputData.hasAction(.toggleImgui)) toggleFocusedUiOverlay(self);
        if (self.getFocusedWindowPtr()) |win| {
            if (inputData.viewportHoldCaptureStart) {
                win.rmbCaptured = true;
                win.setViewportCaptured(true);
            } else if (win.rmbCaptured and !inputData.viewportHoldCaptureActive) {
                win.rmbCaptured = false;
                win.setViewportCaptured(false);
            }
        }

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

    fn addWindow(self: *WindowData, title: [:0]const u8, kind: Window.Kind, w: c_int, h: c_int, x: c_int, y: c_int, resize: bool, viewIds: []const ViewportId, uiTags: Window.UiTags) !void {
        const props = self.windowProps;
        const flags = sdl.SDL_WINDOW_VULKAN | sdl.SDL_WINDOW_RESIZABLE | sdl.SDL_WINDOW_HIDDEN | sdl.SDL_WINDOW_TRANSPARENT; // | sdl.SDL_WINDOW_BORDERLESS
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_FLAGS_NUMBER, @intCast(flags));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_X_NUMBER, @intCast(x));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_Y_NUMBER, @intCast(y));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_WIDTH_NUMBER, @intCast(w));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_HEIGHT_NUMBER, @intCast(h));
        _ = sdl.SDL_SetStringProperty(props, sdl.SDL_PROP_WINDOW_CREATE_TITLE_STRING, title.ptr);

        const window = try Window.init(props, Window.WindowExtent{ .width = @intCast(w), .height = @intCast(h) }, resize, kind, viewIds, title[0..title.len], uiTags);
        window.minimize();

        self.windows.upsert(window.id, window);

        try self.changedWindows.append(self.windows.getByKey(window.id));
        self.openWindows += 1;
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

    fn toggleFocusedUiOverlay(self: *WindowData) void {
        const win = self.getFocusedWindowPtr() orelse return;
        if (win.isTool()) return;
        if (win.hasAnyUiTag()) {
            win.setUiVisible(!win.uiVisible);
            win.setViewportCaptured(!win.drawsUi());
        } else {
            win.setViewportCaptured(!win.viewportCaptured);
        }
        std.debug.print("WindowSys: Window {} UI={} Capture={}\n", .{ win.id.val(), win.uiVisible, win.viewportCaptured });
    }

    pub fn pollEvents(self: *WindowData, uiData: *const UiData, inputQueue: *InputQueue) !void {
        var event: sdl.SDL_Event = undefined;

        if (self.openWindows == 0) {
            if (sdl.SDL_WaitEvent(&event)) { // On pause wait for an event and process
                try processEvent(self, inputQueue, &event);
                processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
            while (sdl.SDL_PollEvent(&event)) { // drain remaining events
                try processEvent(self, inputQueue, &event);
                processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
        } else {
            while (sdl.SDL_PollEvent(&event)) { // When active process all events in queue
                try processEvent(self, inputQueue, &event);
                processGuiEvent(self, uiData, getEventWindowId(&event), &event);
            }
        }
    }

    fn processGuiEvent(self: *const WindowData, uiData: *const UiData, windowId: ?WindowId, event: *const sdl.SDL_Event) void {
        if (!uiData.initialized) return;
        const targetId = windowId orelse self.focusedWindowId orelse return;
        if (!self.windows.isKeyValid(targetId)) return;
        const win = self.windows.getConstPtrByKeySave(targetId) orelse return;
        if (!uiData.uiWindows.isKeyValid(targetId) or !uiData.uiWindows.isKeyUsed(targetId)) return;

        // Always forward release and focus transitions so ImGui never keeps stuck state
        const alwaysForward = switch (event.type) {
            sdl.SDL_EVENT_KEY_UP,
            sdl.SDL_EVENT_MOUSE_BUTTON_UP,
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST,
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED,
            => true,
            else => false,
        };
        if ((!win.drawsUi() or win.viewportCaptured) and !alwaysForward) return;

        const ctx = uiData.uiWindows.getByKey(targetId).context;
        ig.igui_set_current_context(@ptrCast(ctx));
        _ = ImGui_ImplSDL3_ProcessEvent(event);
    }

    fn getEventWindowId(event: *const sdl.SDL_Event) ?WindowId {
        const raw: u32 = switch (event.type) {
            sdl.SDL_EVENT_MOUSE_BUTTON_DOWN, sdl.SDL_EVENT_MOUSE_BUTTON_UP => event.button.windowID,
            sdl.SDL_EVENT_MOUSE_MOTION => event.motion.windowID,
            sdl.SDL_EVENT_MOUSE_WHEEL => event.wheel.windowID,
            sdl.SDL_EVENT_KEY_DOWN, sdl.SDL_EVENT_KEY_UP => event.key.windowID,
            sdl.SDL_EVENT_TEXT_INPUT => event.text.windowID,

            sdl.SDL_EVENT_WINDOW_FOCUS_LOST,
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED,
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED,
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED,
            sdl.SDL_EVENT_WINDOW_MINIMIZED,
            sdl.SDL_EVENT_WINDOW_RESTORED,
            sdl.SDL_EVENT_WINDOW_RESIZED,
            => event.window.windowID,
            else => return null,
        };
        return if (raw == 0) null else WindowId.id(raw);
    }

    fn destroyWindow(self: *WindowData, windowId: WindowId) void {
        const window = self.windows.getByKey(windowId);
        window.deinit();
        self.windows.remove(windowId);

        self.updateCounter += 1;
    }

    fn toggleFocusedFullscreen(self: *WindowData) void {
        const window = self.getFocusedWindowPtr() orelse return;
        window.setOpacity(0);

        if (window.isFullscreen() == false) {
            window.setFullscreenBorderless(true);
            std.debug.print("FOCUSED FULLSCREEN ON\n", .{});
        } else {
            window.setFullscreenBorderless(false);
            std.debug.print("FOCUSED FULLSCREEN OFF\n", .{});
        }
    }

    fn upsertChangedWindow(self: *WindowData, window: Window) !void {
        if (window.state == .needUpdate) {
            for (self.changedWindows.slice()) |*existing| {
                if (existing.id == window.id and existing.state == .needUpdate) {
                    existing.* = window;
                    return;
                }
            }
        }
        try self.changedWindows.append(window);
    }

    fn processWindowEvent(self: *WindowData, inputQueue: *InputQueue, event: *const sdl.SDL_Event) !void {
        const id = event.window.windowID;
        if (id == 0) return;
        const windowId: WindowId = WindowId.id(id);

        if (!self.windows.isKeyValid(windowId) or !self.windows.isKeyUsed(windowId)) return;

        const window = self.windows.getPtrByKey(windowId);

        switch (event.type) {
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST => {
                std.debug.print("Window Focus Lost {}\n", .{id});
                window.setViewportCaptured(false);
                if (self.focusedWindowId == windowId) {
                    self.focusedWindowId = null;
                    inputQueue.append(.{ .focusChanged = .{ .focusedWindowId = null } });
                }
                return;
            },
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED => {
                std.debug.print("Window Focus Gained {}\n", .{id});
                self.focusedWindowId = windowId;
                inputQueue.append(.{ .focusChanged = .{ .focusedWindowId = windowId } });
                return;
            },
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED => { // (alternative) sdl.SDL_EVENT_WINDOW_RESIZED
                const newExtent = window.getPixelExtent();
                if (newExtent.width == 0 or newExtent.height == 0) return;
                if (window.extent.height == newExtent.height and window.extent.width == newExtent.width) return;
                if (window.state != .active and window.state != .needUpdate) return;

                self.updateCounter += 1;
                window.extent = newExtent;
                window.setState(.needUpdate);
            },
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED => {
                window.setViewportCaptured(false);
                if (window.getState() == .active or window.getState() == .needUpdate) self.openWindows -= 1;
                window.hide();
                window.setState(.needDelete);
                if (self.focusedWindowId == windowId) {
                    self.focusedWindowId = null;
                    inputQueue.append(.{ .focusChanged = .{ .focusedWindowId = null } });
                }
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
        try upsertChangedWindow(self, window.*);
        std.debug.print("State of Window {} now {s}\n", .{ id, @tagName(window.state) });
    }

    fn sdlModToMask(mod: sdl.SDL_Keymod) ModMask {
        const m: u32 = @intCast(mod);
        return .{
            .ctrl = (m & @as(u32, @intCast(sdl.SDL_KMOD_CTRL))) != 0,
            .shift = (m & @as(u32, @intCast(sdl.SDL_KMOD_SHIFT))) != 0,
            .alt = (m & @as(u32, @intCast(sdl.SDL_KMOD_ALT))) != 0,
            .gui = (m & @as(u32, @intCast(sdl.SDL_KMOD_GUI))) != 0,
        };
    }

    fn processEvent(self: *WindowData, inputQueue: *InputQueue, event: *const sdl.SDL_Event) !void {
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
            => try processWindowEvent(self, inputQueue, event),

            // Unfiltered raw physical input (InputSys owns context filtering)
            sdl.SDL_EVENT_KEY_DOWN, sdl.SDL_EVENT_KEY_UP => {
                inputQueue.append(.{ .key = .{
                    .windowId = if (event.key.windowID == 0) self.focusedWindowId else WindowId.id(event.key.windowID),
                    .scancode = event.key.scancode,
                    .mods = sdlModToMask(event.key.mod),
                    .pressed = event.type == sdl.SDL_EVENT_KEY_DOWN,
                    .repeat = event.key.repeat,
                } });
            },
            sdl.SDL_EVENT_MOUSE_BUTTON_DOWN, sdl.SDL_EVENT_MOUSE_BUTTON_UP => {
                inputQueue.append(.{ .mouseButton = .{
                    .windowId = if (event.button.windowID == 0) self.focusedWindowId else WindowId.id(event.button.windowID),
                    .button = event.button.button,
                    .pressed = event.type == sdl.SDL_EVENT_MOUSE_BUTTON_DOWN,
                    .x = event.button.x,
                    .y = event.button.y,
                } });
            },
            sdl.SDL_EVENT_MOUSE_MOTION => {
                inputQueue.append(.{ .mouseMove = .{
                    .windowId = if (event.motion.windowID == 0) self.focusedWindowId else WindowId.id(event.motion.windowID),
                    .x = event.motion.x,
                    .y = event.motion.y,
                    .dx = event.motion.xrel,
                    .dy = event.motion.yrel,
                } });
            },
            sdl.SDL_EVENT_MOUSE_WHEEL => {
                inputQueue.append(.{ .mouseWheel = .{
                    .windowId = if (event.wheel.windowID == 0) self.focusedWindowId else WindowId.id(event.wheel.windowID),
                    .dx = event.wheel.x,
                    .dy = event.wheel.y,
                } });
            },
            else => {},
        }
    }
};
