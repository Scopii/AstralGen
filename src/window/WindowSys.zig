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
const UiData = @import("../ui/UiData.zig").UiData;
const ig = @cImport(@cInclude("imgui_ctx.h"));
const sdl = @import("../.modules/sdl.zig").c;
const vk = @import("../.modules/vk.zig").c;
const zgui = @import("zgui");
const std = @import("std");
const SDL_KEY_MAX = @import("../input/InputSys.zig").SDL_KEY_MAX;

pub const WindowSys = struct {
    pub fn init(windowState: *WindowData) !void {
        if (sdl.SDL_Init(sdl.SDL_INIT_VIDEO) != true) {
            std.log.err("SDL_Init failed: {s}\n", .{sdl.SDL_GetError()});
            return error.SdlInitFailed;
        }

        const windowProps = sdl.SDL_CreateProperties();
        if (windowProps == 0) {
            std.log.err("SDL_CreateProperties failed: {s}\n", .{sdl.SDL_GetError()});
            return error.WindowInitFailed;
        }
        windowState.windowProps = windowProps;
    }

    pub fn deinit(windowData: *WindowData) void {
        for (windowData.windows.getItems()) |*win| win.deinit();
        sdl.SDL_DestroyProperties(windowData.windowProps);
        sdl.SDL_Quit();
    }

    pub fn showPresentedWindows(windowData: *WindowData, rendererOutQueue: *RendererOutQueue) void {
        for (rendererOutQueue.get()) |event| {
            switch (event) {
                .framePresentedForWindow => |windowId| {
                    const hiddenWindow = windowData.windows.getPtrByKey(windowId.val());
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

    pub fn update(windowData: *WindowData, inputData: *const InputData, windowQueue: *WindowQueue, rendererQueue: *RendererQueue) !void {
        for (windowQueue.get()) |windowEvent| {
            switch (windowEvent) {
                .addWindow => |inf| try addWindow(windowData, inf.title.getCString(), inf.w, inf.h, inf.x, inf.y, inf.resize, inf.viewIds.constSlice()),
            }
        }
        windowQueue.clear();

        try if (inputData.toggleFullscreen) toggleMainFullscreen(windowData);
        if (inputData.toggleImgui) toogleUiMode(windowData);

        const changedWindows = getChangedWindows(windowData);
        for (changedWindows) |changedWindow| {
            try rendererQueue.append(.{ .updateWindowState = changedWindow });
        }

        cleanupChangesWindows(windowData);
    }

    pub fn updateActiveWindows(windowData: *WindowData) !void {
        windowData.activeWindows.clear();
        for (windowData.windows.getConstItems()) |*window| {
            if (window.state == .active) try windowData.activeWindows.append(window.*);
        }
    }

    fn addWindow(windowData: *WindowData, title: [:0]const u8, w: c_int, h: c_int, x: c_int, y: c_int, resize: bool, viewIds: []const ViewportId) !void {
        const props = windowData.windowProps;
        const flags = sdl.SDL_WINDOW_VULKAN | sdl.SDL_WINDOW_RESIZABLE | sdl.SDL_WINDOW_HIDDEN | sdl.SDL_WINDOW_TRANSPARENT; // | sdl.SDL_WINDOW_BORDERLESS
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_FLAGS_NUMBER, @intCast(flags));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_X_NUMBER, @intCast(x));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_Y_NUMBER, @intCast(y));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_WIDTH_NUMBER, @intCast(w));
        _ = sdl.SDL_SetNumberProperty(props, sdl.SDL_PROP_WINDOW_CREATE_HEIGHT_NUMBER, @intCast(h));
        _ = sdl.SDL_SetStringProperty(props, sdl.SDL_PROP_WINDOW_CREATE_TITLE_STRING, title.ptr);

        const window = try Window.init(props, vk.VkExtent2D{ .width = @intCast(w), .height = @intCast(h) }, resize, viewIds, title[0..title.len]);
        window.minimize();

        // window.setRelativeMouseMode(false);
        const windowIdVal = window.id.val();
        windowData.windows.upsert(windowIdVal, window);

        try windowData.changedWindows.append(windowData.windows.getByKey(windowIdVal));
        windowData.openWindows += 1;
        windowData.mainWindow = windowData.windows.getPtrByKey(windowIdVal);
        std.debug.print("Window ID {} created\n", .{windowIdVal});
    }

    pub fn showErrorBox(title: [:0]const u8, message: [:0]const u8) void {
        _ = sdl.SDL_ShowSimpleMessageBox(sdl.SDL_MESSAGEBOX_ERROR, title.ptr, message.ptr, null);
    }

    fn getChangedWindows(windowData: *WindowData) []Window {
        return windowData.changedWindows.slice();
    }

    fn cleanupChangesWindows(windowData: *WindowData) void {
        for (windowData.changedWindows.slice()) |tempWindow| {
            const actualWindow = windowData.windows.getPtrByKey(tempWindow.id.val());

            switch (tempWindow.state) {
                .needDelete => destroyWindow(windowData, actualWindow.id),
                .needUpdate, .needCreation => actualWindow.state = .active,
                .needActive => actualWindow.state = .active,
                .needInactive => actualWindow.state = .inactive,
                else => std.debug.print("WindowManager: Window {} State {s} should not need cleanup\n", .{ tempWindow.id.val(), @tagName(tempWindow.state) }),
            }
        }
        windowData.changedWindows.clear();
    }

    fn toogleUiMode(windowData: *WindowData) void {
        if (windowData.uiActive == true) windowData.uiActive = false else windowData.uiActive = true;
        if (windowData.mainWindow) |window| window.setRelativeMouseMode(!windowData.uiActive);
        std.debug.print("WindowSys: UI Toggle {}\n", .{windowData.uiActive});
    }

    pub fn pollEvents(windowData: *WindowData, uiData: *const UiData, inputQueue: *InputQueue) !void {
        var event: sdl.SDL_Event = undefined;

        if (windowData.openWindows == 0) {
            if (sdl.SDL_WaitEvent(&event)) { // On pause wait for an event and process
                try processEvent(windowData, inputQueue, &event);
                if (windowData.uiActive == true) processGuiEvent(windowData, uiData, getEventWindowId(&event), &event);
            }
            while (sdl.SDL_PollEvent(&event)) { // drain remaining events
                try processEvent(windowData, inputQueue, &event);
                if (windowData.uiActive == true) processGuiEvent(windowData, uiData, getEventWindowId(&event), &event);
            }
        } else {
            while (sdl.SDL_PollEvent(&event)) { // When active process all events in queue
                try processEvent(windowData, inputQueue, &event);
                if (windowData.uiActive == true) processGuiEvent(windowData, uiData, getEventWindowId(&event), &event);
            }
        }
    }

    fn processGuiEvent(windowData: *const WindowData, uiData: *const UiData, windowId: u32, event: *const sdl.SDL_Event) void {
        if (!uiData.initialized or !uiData.contexts.isKeyUsed(windowId)) return;

        var targetId = windowId;
        if (windowId == 0) { // Global Events pushed to main Window? (Are they actually?)
            if (windowData.mainWindow) |mainWindow| {
                targetId = mainWindow.id.val();
            } else return;
        }

        if (!uiData.contexts.isKeyValid(targetId) or !uiData.contexts.isKeyUsed(targetId)) return;

        const ctx = uiData.contexts.getByKey(targetId);
        ig.igui_set_current_context(@ptrCast(ctx));
        _ = zgui.backend.processEvent(event);
    }

    fn getEventWindowId(event: *sdl.SDL_Event) u32 {
        return switch (event.type) {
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
            else => 0,
        };
    }

    fn destroyWindow(windowData: *WindowData, windowId: WindowId) void {
        const window = windowData.windows.getByKey(windowId.val());
        window.deinit();
        windowData.windows.remove(windowId.val());
    }

    fn toggleMainFullscreen(windowData: *WindowData) !void {
        if (windowData.mainWindow) |window| {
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

    fn processWindowEvent(windowData: *WindowData, event: *sdl.SDL_Event) !void {
        const id = event.window.windowID;

        if (!windowData.windows.isKeyUsed(id)) return;

        var window = windowData.windows.getPtrByKey(id);

        switch (event.type) {
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST => {
                std.debug.print("Main Window Lost\n", .{});
                window.setRelativeMouseMode(false);
                windowData.mainWindow = null;
                return; // Should not append window changes?
            },
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED => {
                std.debug.print("Main Window Set\n", .{});
                // const shouldBeRelative = if (self.uiActive == true) window.relativeMouse else false;
                window.setRelativeMouseMode(!windowData.uiActive);
                windowData.mainWindow = window;
                return; // Should not append window changes?
            },
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED => { // Signaled for every pixel change if CPU isnt blocked
                std.debug.print("Window Pixel changed! \n", .{});
                return; // Should not append window changes?
            },
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED => {
                if (window.getState() == .active) windowData.openWindows -= 1;
                window.hide();
                window.setState(.needDelete);
            },
            sdl.SDL_EVENT_WINDOW_MINIMIZED, sdl.SDL_EVENT_WINDOW_OCCLUDED => {
                windowData.openWindows -= 1;
                window.setState(.needInactive);
            },
            sdl.SDL_EVENT_WINDOW_RESTORED, sdl.SDL_EVENT_WINDOW_EXPOSED => {
                if (window.getState() == .active) return;
                windowData.openWindows += 1;
                window.setState(.needActive);
            },
            sdl.SDL_EVENT_WINDOW_RESIZED => {
                window.extent = window.getPixelExtent();
                window.setState(.needUpdate);
            },
            else => {
                std.debug.print("Window Event {} could not be processed! \n", .{event.type});
                return;
            },
        }
        try windowData.changedWindows.append(window.*);
        std.debug.print("State of Window {} now {s}\n", .{ id, @tagName(window.state) });
    }

    fn processEvent(windowData: *WindowData, inputQueue: *InputQueue, event: *sdl.SDL_Event) !void {
        switch (event.type) {
            sdl.SDL_EVENT_QUIT => {
                windowData.appExit = true;
            },
            sdl.SDL_EVENT_WINDOW_FOCUS_LOST,
            sdl.SDL_EVENT_WINDOW_FOCUS_GAINED,
            sdl.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED,
            sdl.SDL_EVENT_WINDOW_CLOSE_REQUESTED,
            sdl.SDL_EVENT_WINDOW_MINIMIZED,
            sdl.SDL_EVENT_WINDOW_RESTORED,
            sdl.SDL_EVENT_WINDOW_RESIZED,
            => try processWindowEvent(windowData, event),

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
