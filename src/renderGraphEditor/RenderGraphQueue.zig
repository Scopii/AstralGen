const FixedList = @import("../.structures/FixedList.zig").FixedList;
const rgt = @import("RenderGraphTypes.zig");
const rc = @import("../.configs/renderConfig.zig");
const ic = @import("../.configs/idConfig.zig");

pub const RenderGraphQueue = struct {
    events: FixedList(Event, rc.RENDER_GRAPH_QUEUE_MAX) = .{},

    // Permanent overflow check active in all build modes (never drop mutations silently).
    pub fn append(self: *RenderGraphQueue, event: Event) void {
        self.events.append(event) catch @panic("RenderGraphQueue overflow: exceeded rc.RENDER_GRAPH_QUEUE_MAX");
    }

    pub fn get(self: *const RenderGraphQueue) []const Event {
        return self.events.constSlice();
    }

    pub fn clear(self: *RenderGraphQueue) void {
        self.events.clear();
    }

    pub const Event = union(enum) {
        createBuf: struct { id: ic.BufVirtualId, item: rgt.BufferDef },
        updateBuf: struct { id: ic.BufVirtualId, item: rgt.BufferDef },
        deleteBuf: ic.BufVirtualId,

        createTex: struct { id: ic.TexVirtualId, item: rgt.TextureDef },
        updateTex: struct { id: ic.TexVirtualId, item: rgt.TextureDef },
        deleteTex: ic.TexVirtualId,

        createCamera: struct { id: ic.CameraId, item: rgt.CameraNode },
        updateCamera: struct { id: ic.CameraId, item: rgt.CameraNode },
        deleteCamera: ic.CameraId,

        createPass: struct { id: ic.PassId, item: rgt.PassNode },
        updatePass: struct { id: ic.PassId, item: rgt.PassNode },
        deletePass: ic.PassId,

        updateWindow: struct { id: ic.WindowId, item: rgt.WindowNode },

        stripInvalidLinks: ic.PassId,
    };
};
