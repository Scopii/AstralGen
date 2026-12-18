const RenderNodeRing = @import("../../renderCompiler/RenderCompilerData.zig").RenderCompilerData.RenderNodeRing;
const VertexAttribute = @import("../types/pass/VertexAttribute.zig").VertexAttribute;
const VertexBufferUse = @import("../types/pass/VertexBufferUse.zig").VertexBufUse;
const IndexBufUse = @import("../types/pass/IndexBufferUse.zig").IndexBufUse;
const ClearColor = @import("../types/pass/AttachmentUse.zig").ClearColor;
const RenderState = @import("../types/pass/RenderState.zig").RenderState;
const BarrierMask = @import("../types/pass/RenderNode.zig").BarrierMask;
const FixedList = @import("../../.structures/FixedList.zig").FixedList;
const Swapchain = @import("../types/base/Swapchain.zig").Swapchain;
const ShaderId = @import("../../.configs/idConfig.zig").ShaderId;
const SwapchainMan = @import("SwapchainMan.zig").SwapchainMan;
const Texture = @import("../types/res/Texture.zig").Texture;
const ResourceMan = @import("ResourceMan.zig").ResourceMan;
const Buffer = @import("../types/res/Buffer.zig").Buffer;
const ShaderManager = @import("ShaderMan.zig").ShaderMan;
const rc = @import("../../.configs/renderConfig.zig");
const sc = @import("../../.configs/shaderConfig.zig");
const Cmd = @import("../types/base/Cmd.zig").Cmd;
const CmdManager = @import("CmdMan.zig").CmdMan;
const Context = @import("Context.zig").Context;
const vk = @import("../../.modules/vk.zig").c;
const vhF = @import("../help/Functions.zig");
const vhE = @import("../help/Enums.zig");
const vhT = @import("../help/Types.zig");
const Allocator = std.mem.Allocator;
const std = @import("std");

pub const CmdState = struct {
    outputWidth: ?u32 = null,
    outputHeight: ?u32 = null,
    //
    shaderIds: FixedList(ShaderId, 3) = .{},
    //
    pushDataLen: u32 = 0,
    pushData: [128]u8 = @splat(0),
    //
    renderState: RenderState = .{},
    //
    colorAtts: FixedList(vk.VkRenderingAttachmentInfo, 8) = .{},
    depthAtt: ?vk.VkRenderingAttachmentInfo = null,
    stencilAtt: ?vk.VkRenderingAttachmentInfo = null,
    //
    indexBuffer: ?IndexBufUse = null,
    vertexBuffers: FixedList(VertexBufferUse, 4) = .{},
    vertexAttributes: FixedList(VertexAttribute, 16) = .{},
};

pub const CmdRecorder = struct {
    alloc: Allocator,
    gpi: vk.VkDevice,
    cmdMan: CmdManager,
    imgBarriers: std.ArrayList(vk.VkImageMemoryBarrier2),
    bufBarriers: std.ArrayList(vk.VkBufferMemoryBarrier2),
    memBarrier: ?vk.VkMemoryBarrier2 = null,
    useGpuTimers: bool = false,
    useGpuStats: bool = false,

    state: CmdState = .{}, // Per Pass State

    timestampPeriod: f32,

    pub fn init(alloc: Allocator, context: *const Context) !CmdRecorder {
        var props: vk.VkPhysicalDeviceProperties = undefined;
        vk.vkGetPhysicalDeviceProperties(context.gpu, &props);

        return .{
            .alloc = alloc,
            .gpi = context.gpi,
            .cmdMan = try CmdManager.init(alloc, context, rc.MAX_IN_FLIGHT),
            .imgBarriers = try std.ArrayList(vk.VkImageMemoryBarrier2).initCapacity(alloc, rc.MAX_PASS_ATTRIBUTES),
            .bufBarriers = try std.ArrayList(vk.VkBufferMemoryBarrier2).initCapacity(alloc, rc.MAX_PASS_ATTRIBUTES),
            .timestampPeriod = props.limits.timestampPeriod,
        };
    }

    pub fn deinit(self: *CmdRecorder) void {
        self.imgBarriers.deinit(self.alloc);
        self.bufBarriers.deinit(self.alloc);
        self.cmdMan.deinit();
    }

    pub fn toggleGpuProfiling(self: *CmdRecorder) void {
        if (rc.GPU_TIMERS == true) {
            if (self.useGpuTimers == true) self.useGpuTimers = false else self.useGpuTimers = true;
        }
        if (rc.GPU_STATS == true) {
            if (self.useGpuStats == true) self.useGpuStats = false else self.useGpuStats = true;
        }
    }

    pub fn recordFrame(self: *CmdRecorder, renderNodes: *const RenderNodeRing, flightId: u8, frame: u64, swapMan: *SwapchainMan, resMan: *ResourceMan, shaderMan: *ShaderManager, _: bool, pushData: []const u8) !*Cmd {
        var cmd = try self.cmdMan.getCmd(flightId);

        try cmd.printLastTimeResults(self.gpi, self.timestampPeriod);
        try cmd.printLastStatsResults(self.gpi);

        try cmd.begin(flightId, frame);

        try self.recordNodes(cmd, renderNodes, resMan, shaderMan, swapMan, pushData);

        try cmd.end();
        return cmd;
    }

    fn recordTransfers(_: *CmdRecorder, cmd: *Cmd, resMan: *ResourceMan) !void {
        var resUpdater = &resMan.updater;
        const stagingBuf = resUpdater.getStagingBuffer(cmd.flightId);

        const fullTransfers = resUpdater.getFullUpdates(cmd.flightId);
        if (fullTransfers.len != 0) {
            const timeId = cmd.startTimer(.None, "Full Transfers", .Other);

            for (fullTransfers) |transfer| {
                const buffer = try resMan.getBuf(transfer.dstResId);
                cmd.copyBuffer(stagingBuf, transfer, buffer.handle);
            }
            cmd.endTimer(.AllCmds, timeId);
        }

        const partialTransfers = resUpdater.getSegmentUpdates(cmd.flightId);
        if (partialTransfers.len != 0) {
            const timeId = cmd.startTimer(.None, "Partial Transfers", .Other);

            for (partialTransfers) |transfer| {
                const buffer = try resMan.getBuf(transfer.dstResId);
                cmd.copyBuffer(stagingBuf, transfer, buffer.handle);
            }
            cmd.endTimer(.AllCmds, timeId);
        }

        // textures
        const texTransfers = resUpdater.getTexUpdates(cmd.flightId);
        if (texTransfers.len != 0) {
            const timeId = cmd.startTimer(.None, "Texture Transfers", .Other);

            for (texTransfers) |transfer| {
                const tex = try resMan.getTex(transfer.dstTexId);
                cmd.copyBufferToImage(stagingBuf, tex.img, vk.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, transfer.width, transfer.height, transfer.srcOffset);
            }
            cmd.endTimer(.AllCmds, timeId);
        }

        resUpdater.resetUpdates(cmd.flightId);
    }

    fn stageTextureBarrier(self: *CmdRecorder, img: vk.VkImage, typ: vhE.TexTyp, mask: BarrierMask, oldLayout: vhE.ImageLayout, newLayout: vhE.ImageLayout) !void {
        try self.imgBarriers.append(self.alloc, makeImageBarrier(img, typ, mask, oldLayout, newLayout));
    }

    fn stageMemBarrier(self: *CmdRecorder, mask: BarrierMask) !void {
        self.memBarrier = vk.VkMemoryBarrier2{
            .sType = vk.VK_STRUCTURE_TYPE_MEMORY_BARRIER_2,
            .srcStageMask = mask.srcStage,
            .srcAccessMask = mask.srcAccess,
            .dstStageMask = mask.dstStage,
            .dstAccessMask = mask.dstAccess,
        };
    }

    fn stageBufferBarrier(self: *CmdRecorder, buf: *const Buffer, mask: BarrierMask) !void {
        try self.bufBarriers.append(self.alloc, makeBarrier(buf.handle, mask));
    }

    fn recordNodes(self: *CmdRecorder, cmd: *Cmd, renderNodes: *const RenderNodeRing, resMan: *ResourceMan, shaderMan: *ShaderManager, swapMan: *SwapchainMan, pushData: []const u8) !void {
        for (0..renderNodes.length()) |nodeIndex| {
            const renderNode = renderNodes.get(@intCast(nodeIndex));
            switch (renderNode) {
                .passPrint => {},
                .compositePrint => {},
                .uiPrint => {},

                .recordCmdSetup => {
                    if (self.useGpuTimers == true and cmd.frame % rc.GPU_QUERY_INTERVAL == 0) try cmd.enableTimeQuerys(self.gpi) else cmd.disableTimeQuerys(self.gpi);
                    cmd.resetTimeQuerys();

                    if (self.useGpuStats == true and cmd.frame % rc.GPU_QUERY_INTERVAL == 0) try cmd.enableStatsQuerys(self.gpi) else cmd.disableStatsQuerys(self.gpi);
                    cmd.resetStatsQuerys();

                    cmd.bindDescriptorHeap(resMan.descMan.descHeap.gpuAddress, resMan.descMan.descHeap.size, resMan.descMan.driverReservedSize);
                    cmd.bindSamplerHeap(resMan.descMan.samplerHeap.gpuAddress, resMan.descMan.samplerHeap.size, resMan.descMan.samplerReservedSize);
                },

                .recordTransfers => try self.recordTransfers(cmd, resMan),

                // Graph Commands
                .clearBuffer => |clearBufId| {
                    const buffer: *const Buffer = try resMan.getBuf(clearBufId);
                    cmd.fillBuffer(buffer.handle, 0, vk.VK_WHOLE_SIZE, 0);
                },
                .clearTexture => |clearTexId| {
                    const texture: *const Texture = try resMan.getTex(clearTexId);
                    switch (texture.typ) {
                        .Color16, .Color8, .Swapchain => cmd.clearColorImage(texture.img, 0.0, 0.0, 0.0, 0.0), // Maybe alpha should be 1 ??
                        .Depth32, .Stencil8 => cmd.clearDepthImage(texture.img, 0.0, 0.0),
                    }
                },

                // Profiling Commands
                .startTimer => |startTimer| {
                    try cmd.startTimerWithId(startTimer.pipeStage, startTimer.name.get(), startTimer.typ, startTimer.queryId);
                },
                .endTimer => |endTimer| {
                    cmd.endTimer(endTimer.pipeStage, endTimer.queryId);
                },
                .startStats => |startStats| {
                    cmd.startStatistics(startStats.get());
                },
                .endStats => {
                    cmd.endStatistics();
                },

                // Barrier Commands
                .memBarrier => |memBarrier| {
                    try self.stageMemBarrier(memBarrier.mask);
                },
                .bufBarrier => |bufBarrier| {
                    const buf = try resMan.getBuf(bufBarrier.bufId);
                    try self.stageBufferBarrier(buf, bufBarrier.mask);
                },
                .texBarrier => |texBarrier| {
                    const tex = try resMan.getTex(texBarrier.texId);
                    try self.stageTextureBarrier(tex.img, tex.typ, texBarrier.mask, texBarrier.oldLayout, texBarrier.newLayout);
                },

                .swapchainBarrier => |swapBarrier| {
                    const targetIndex = swapMan.getTargetIndex(swapBarrier.windowId) orelse {
                        std.debug.print("swapchainTargetBarrier: no swapchain target for window {}\n", .{swapBarrier.windowId.val()});
                        return error.NoSwapchainTarget;
                    };
                    const swapchain = swapMan.getTargetByIndex(targetIndex);
                    const targetTex = swapchain.getCurTexture();
                    try self.stageTextureBarrier(targetTex.img, targetTex.typ, swapBarrier.mask, swapBarrier.oldLayout, swapBarrier.newLayout);
                },
                .bakeBarriers => {
                    try self.bakeBarriers(cmd, "Bake Barriers");
                },

                // Pass Commands
                .setShader => |shaderId| {
                    self.state.shaderIds.append(shaderId) catch return error.CmdStateShaderIdFull;
                },
                .bindShaders => {
                    const shaders = shaderMan.getShaders(self.state.shaderIds.constSlice());
                    cmd.bindShaders(shaders[0..self.state.shaderIds.constSlice().len]);
                },
                .setPushData => |pushInf| {
                    std.debug.assert(pushInf.len <= 128);
                    std.debug.assert(pushInf.offset + pushInf.len <= 128);

                    const destSlice = self.state.pushData[pushInf.offset .. pushInf.offset + pushInf.len];
                    const srcSlice = pushData[pushInf.startIndex .. pushInf.startIndex + pushInf.len];

                    @memcpy(destSlice, srcSlice);
                    self.state.pushDataLen = @max(self.state.pushDataLen, pushInf.len + pushInf.offset);
                },
                .setPushDataBufDesc => |push| {
                    std.debug.assert(push.size <= 128);
                    std.debug.assert(push.offset + push.size <= 128);

                    const bufDesc = try resMan.getBufDescriptor(push.bufId);
                    const src = std.mem.asBytes(&bufDesc)[0..push.size]; // desc is u32

                    @memcpy(self.state.pushData[push.offset..][0..push.size], src);
                    self.state.pushDataLen = @max(self.state.pushDataLen, push.size + push.offset);
                },
                .setPushDataTexDesc => |push| {
                    std.debug.assert(push.size <= 128);
                    std.debug.assert(push.offset + push.size <= 128);

                    const texDesc = try resMan.getTexDescriptor(push.texId, push.descTyp);
                    const src = std.mem.asBytes(&texDesc)[0..push.size]; // desc is u32

                    @memcpy(self.state.pushData[push.offset..][0..push.size], src);
                    self.state.pushDataLen = @max(self.state.pushDataLen, push.size + push.offset);
                },
                .setPushDataOutputExtent => |push| {
                    const width: u32 = self.state.outputWidth orelse 0;
                    const height: u32 = self.state.outputHeight orelse 0;
                    @memcpy(self.state.pushData[push.offset..][0..4], std.mem.asBytes(&width));
                    @memcpy(self.state.pushData[push.offset + 4 ..][0..4], std.mem.asBytes(&height));
                    self.state.pushDataLen = @max(self.state.pushDataLen, push.offset + 8);
                },
                .bindPushData => {
                    // cmd.setPushData(&self.state.pushData, self.state.pushDataLen, 0);
                    cmd.setPushData(&self.state.pushData, @sizeOf([128]u8), 0); // CURRENTLY USING FULL 128 BYTES!
                },

                .dispatch => |dispatch| {
                    cmd.dispatch(dispatch.groupX, dispatch.groupY, dispatch.groupZ);
                },
                .dispatchOutputTex => |dispatchImg| {
                    const tex = try resMan.getTex(dispatchImg.texId);
                    const extent = tex.extent;
                    cmd.dispatch(
                        @divCeil(extent.width, dispatchImg.groupX),
                        @divCeil(extent.height, dispatchImg.groupY),
                        @divCeil(extent.depth, dispatchImg.groupZ),
                    );
                },
                .dispatchIndirect => |dispatchIndirect| {
                    const buffer = try resMan.getBuf(dispatchIndirect.indirectBufId);
                    cmd.dispatchIndirect(buffer.handle, dispatchIndirect.indirectBufOffset);
                },

                .setOutputExtentSwapchain => |output| {
                    const targetIndex = swapMan.getTargetIndex(output) orelse {
                        std.debug.print("beginRenderingSwapchain: no swapchain target for window {}\n", .{output.val()});
                        return error.NoSwapchainTarget;
                    };
                    const swapchain = swapMan.getTargetByIndex(targetIndex);
                    const targetTex = swapchain.getCurTexture();
                    if (self.state.outputWidth == null) self.state.outputWidth = targetTex.extent.width else return error.CmdStateOutputWidthAlreadySet;
                    if (self.state.outputHeight == null) self.state.outputHeight = targetTex.extent.height else return error.CmdStateOutputHeightAlreadySet;
                },
                .setOutputExtent => |output| {
                    if (output) |outputTexId| {
                        const tex = try resMan.getTex(outputTexId);
                        if (self.state.outputWidth == null) self.state.outputWidth = tex.extent.width else return error.CmdStateOutputWidthAlreadySet;
                        if (self.state.outputHeight == null) self.state.outputHeight = tex.extent.height else return error.CmdStateOutputHeightAlreadySet;
                    }
                },

                .beginRendering => {
                    const outputWidth = self.state.outputWidth orelse return error.CmdStateOutputWidthMissing;
                    const outputHeight = self.state.outputHeight orelse return error.CmdStateOutputHeightMissing;
                    const depthAtt = if (self.state.depthAtt) |*depthAtt| depthAtt else null;
                    const stencilAtt = if (self.state.stencilAtt) |*stencilAtt| stencilAtt else null;
                    cmd.beginRendering(outputWidth, outputHeight, self.state.colorAtts.constSlice(), depthAtt, stencilAtt);
                },

                .setViewportFromOutput => {
                    cmd.setViewport(0, 0, @floatFromInt(self.state.outputWidth orelse 0), @floatFromInt(self.state.outputHeight orelse 0));
                },
                .setScissorFromOutput => {
                    cmd.setScissor(0, 0, self.state.outputWidth orelse 0, self.state.outputHeight orelse 0);
                },
                .setViewportFromTex => |texViewport| {
                    const tex = try resMan.getTex(texViewport);
                    cmd.setViewport(0, 0, @floatFromInt(tex.extent.width), @floatFromInt(tex.extent.height));
                },
                .setScissorFromTex => |texScissor| {
                    const tex = try resMan.getTex(texScissor);
                    cmd.setScissor(0, 0, tex.extent.width, tex.extent.height);
                },
                .setViewport => |viewport| {
                    cmd.setViewport(viewport.x, viewport.y, viewport.width, viewport.height);
                },
                .setScissor => |scissor| {
                    cmd.setScissor(scissor.x, scissor.y, scissor.width, scissor.height);
                },
                .setRenderStateUnion => |state| {
                    switch (state) {
                        inline else => |val, tag| @field(self.state.renderState, @tagName(tag)) = val,
                    }
                },
                .bindRenderState => {
                    cmd.updateRenderState(self.state.renderState);
                },

                .setColorAttSwapchain => |swapchainAtt| {
                    const targetIndex = swapMan.getTargetIndex(swapchainAtt.windowId) orelse {
                        std.debug.print("beginRenderingSwapchain: no swapchain target for window {}\n", .{swapchainAtt.windowId.val()});
                        return error.NoSwapchainTarget;
                    };
                    const swapchain = swapMan.getTargetByIndex(targetIndex);
                    const targetTex = swapchain.getCurTexture();
                    const colorAtt = try createColorAtt(targetTex.view, targetTex.typ, if (swapchainAtt.firstUse) rc.INITIAL_SWAPCHAIN_COLOR else null);

                    self.state.colorAtts.append(colorAtt) catch return error.CmdStateColorAttsFull;
                },
                .setColorAtt => |setColorAtt| {
                    const tex = try resMan.getTex(setColorAtt.texId);
                    const colorAtt = try createColorAtt(tex.view, tex.typ, setColorAtt.clear);

                    self.state.colorAtts.append(colorAtt) catch return error.CmdStateColorAttsFull;
                },
                .setDepthStencilAtt => |depthStencil| {
                    const tex = try resMan.getTex(depthStencil.texId);

                    switch (tex.typ) {
                        .Depth32 => {
                            const depthAtt = try createDepthAtt(tex.view, tex.typ, if (depthStencil.clear) |clear| clear.depth else null);
                            if (self.state.depthAtt == null) self.state.depthAtt = depthAtt else return error.CmdStateDepthAttAlreadySet;
                        },
                        .Stencil8 => {
                            const stencilAtt = try createStencilAtt(tex.view, tex.typ, if (depthStencil.clear) |clear| clear.stencil else null);
                            if (self.state.stencilAtt == null) self.state.stencilAtt = stencilAtt else return error.CmdStateStencilAttAlreadySet;
                        },
                        .Color16, .Color8, .Swapchain => return error.DepthStencilAttTextureHasWrongFormat,
                    }
                },

                .setIndexBuf => |indexBuf| {
                    if (self.state.indexBuffer == null) self.state.indexBuffer = indexBuf else return error.CmdIndexBufAlreadySet;
                },
                .setVertexBuf => |vertBuf| {
                    self.state.vertexBuffers.append(vertBuf) catch return error.CmdStateVertexBuffersFull;
                },
                .setVertexAttrib => |attrib| {
                    self.state.vertexAttributes.append(attrib) catch return error.CmdStateVertexAttributesFull;
                },
                .bindIndexInput => {
                    if (self.state.indexBuffer) |indexBuffer| {
                        const buffer = try resMan.getBuf(indexBuffer.buf);
                        cmd.bindIndexBuffer(buffer.handle, 0, indexBuffer.indexType);
                    }
                },
                .bindVertexInput => {
                    if (self.state.vertexBuffers.len == 0) {
                        cmd.setVertexInput(null, null);
                    } else {
                        var bindingDescs: [4]vk.VkVertexInputBindingDescription2EXT = undefined;
                        for (self.state.vertexBuffers.constSlice(), 0..) |vbUse, i| {
                            bindingDescs[i] = .{
                                .sType = vk.VK_STRUCTURE_TYPE_VERTEX_INPUT_BINDING_DESCRIPTION_2_EXT,
                                .binding = vbUse.binding,
                                .stride = vbUse.stride,
                                .inputRate = vbUse.inputRate,
                                .divisor = 1,
                            };
                        }
                        var attrDescs: [16]vk.VkVertexInputAttributeDescription2EXT = undefined;
                        for (self.state.vertexAttributes.constSlice(), 0..) |attr, i| {
                            attrDescs[i] = .{
                                .sType = vk.VK_STRUCTURE_TYPE_VERTEX_INPUT_ATTRIBUTE_DESCRIPTION_2_EXT,
                                .location = attr.location,
                                .binding = attr.binding,
                                .format = attr.format,
                                .offset = attr.offset,
                            };
                        }
                        cmd.setVertexInput(bindingDescs[0..self.state.vertexBuffers.len], attrDescs[0..self.state.vertexAttributes.len]);

                        var bufHandles: [4]vk.VkBuffer = undefined;
                        var bufOffsets: [4]vk.VkDeviceSize = @splat(0);

                        for (self.state.vertexBuffers.constSlice(), 0..) |vbUse, i| {
                            bufHandles[i] = (try resMan.getBuf(vbUse.buf)).handle;
                        }
                        cmd.bindVertexBuffers(0, bufHandles[0..self.state.vertexBuffers.len], bufOffsets[0..self.state.vertexBuffers.len]);
                    }
                },

                .drawVertex => |drawVertex| {
                    cmd.draw(drawVertex.vertexCount, drawVertex.instanceCount, drawVertex.firstVertex, drawVertex.firstInstance);
                },
                .drawVertexIndexed => |drawIndexed| {
                    cmd.drawIndexed(drawIndexed.indexCount, drawIndexed.instanceCount, drawIndexed.firstIndex, drawIndexed.vertexOffset, drawIndexed.firstInstance);
                },
                .drawTaskOrMesh => |drawTaskOrMesh| {
                    cmd.drawMeshTasks(drawTaskOrMesh.groupX, drawTaskOrMesh.groupY, drawTaskOrMesh.groupZ);
                },
                .drawTaskOrMeshIndirect => |drawTasksOrMeshIndirect| {
                    const buffer = try resMan.getBuf(drawTasksOrMeshIndirect.indirectBufId);
                    cmd.drawMeshTasksIndirect(buffer.handle, drawTasksOrMeshIndirect.bufOffset, drawTasksOrMeshIndirect.drawCount, drawTasksOrMeshIndirect.stride);
                },

                .endRendering => {
                    cmd.endRendering();
                },

                .resetState => {
                    self.state = .{};
                },
            }
        }
    }

    fn bakeBarriers(self: *CmdRecorder, cmd: *Cmd, name: []const u8) !void {
        const imgBarrierCount = self.imgBarriers.items.len;
        const bufBarrierCount = self.bufBarriers.items.len;
        const hasMemBarrier = self.memBarrier != null;

        if (imgBarrierCount != 0 or bufBarrierCount != 0 or hasMemBarrier) {
            if (rc.BARRIER_DEBUG) std.debug.print("BakeBarriers: {} Img, {} Buf, {} Mem {s}\n", .{ imgBarrierCount, bufBarrierCount, @intFromBool(hasMemBarrier), name });

            if (self.memBarrier) |memBarrier| {
                try cmd.bakeBarriers(self.imgBarriers.items, self.bufBarriers.items, &.{memBarrier});
                self.memBarrier = null;
            } else {
                try cmd.bakeBarriers(self.imgBarriers.items, self.bufBarriers.items, &.{});
            }

            self.imgBarriers.clearRetainingCapacity();
            self.bufBarriers.clearRetainingCapacity();
        } else if (rc.BARRIER_DEBUG) std.debug.print("BakeBarriers: Skipped because none are staged! ({s})\n", .{name});
    }
};

fn createColorAtt(view: vk.VkImageView, typ: vhE.TexTyp, clearColor: ?ClearColor) !vk.VkRenderingAttachmentInfo {
    switch (typ) {
        .Depth32, .Stencil8 => return error.ColorAttTextureHasWrongFormat,
        .Color16, .Color8, .Swapchain => {},
    }

    const clearValue = if (clearColor) |clear| vk.VkClearValue{ .color = .{ .float32 = .{ clear.R, clear.G, clear.B, clear.A } } } else undefined;

    return vk.VkRenderingAttachmentInfo{
        .sType = vk.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
        .imageView = view,
        .imageLayout = vk.VK_IMAGE_LAYOUT_ATTACHMENT_OPTIMAL,
        .loadOp = if (clearColor != null) vk.VK_ATTACHMENT_LOAD_OP_CLEAR else vk.VK_ATTACHMENT_LOAD_OP_LOAD,
        .storeOp = vk.VK_ATTACHMENT_STORE_OP_STORE,
        .clearValue = clearValue,
    };
}

fn createDepthAtt(view: vk.VkImageView, typ: vhE.TexTyp, depthClear: ?f32) !vk.VkRenderingAttachmentInfo {
    switch (typ) {
        .Depth32 => {},
        .Color16, .Color8, .Swapchain, .Stencil8 => return error.DepthAttTextureHasWrongFormat,
    }

    const clearValue = if (depthClear) |clear| vk.VkClearValue{ .depthStencil = .{ .depth = clear, .stencil = 0 } } else undefined;

    return vk.VkRenderingAttachmentInfo{
        .sType = vk.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
        .imageView = view,
        .imageLayout = vk.VK_IMAGE_LAYOUT_ATTACHMENT_OPTIMAL,
        .loadOp = if (depthClear != null) vk.VK_ATTACHMENT_LOAD_OP_CLEAR else vk.VK_ATTACHMENT_LOAD_OP_LOAD,
        .storeOp = vk.VK_ATTACHMENT_STORE_OP_STORE,
        .clearValue = clearValue,
    };
}

fn createStencilAtt(view: vk.VkImageView, typ: vhE.TexTyp, stencilClear: ?u32) !vk.VkRenderingAttachmentInfo {
    switch (typ) {
        .Stencil8 => {},
        .Color16, .Color8, .Swapchain, .Depth32 => return error.StencilAttTextureHasWrongFormat,
    }

    const clearValue = if (stencilClear) |clear| vk.VkClearValue{ .depthStencil = .{ .depth = 0, .stencil = clear } } else undefined;

    return vk.VkRenderingAttachmentInfo{
        .sType = vk.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
        .imageView = view,
        .imageLayout = vk.VK_IMAGE_LAYOUT_ATTACHMENT_OPTIMAL,
        .loadOp = if (stencilClear != null) vk.VK_ATTACHMENT_LOAD_OP_CLEAR else vk.VK_ATTACHMENT_LOAD_OP_LOAD,
        .storeOp = vk.VK_ATTACHMENT_STORE_OP_STORE,
        .clearValue = clearValue,
    };
}

fn makeImageBarrier(img: vk.VkImage, typ: vhE.TexTyp, mask: BarrierMask, oldLayout: vhE.ImageLayout, newLayout: vhE.ImageLayout) vk.VkImageMemoryBarrier2 {
    const subRange = vhF.createSubresourceRange(typ.getImageAspectFlags(), 0, 1, 0, 1);

    const barrier = vk.VkImageMemoryBarrier2{
        .sType = vk.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
        .srcStageMask = mask.srcStage,
        .srcAccessMask = mask.srcAccess,
        .dstStageMask = mask.dstStage,
        .dstAccessMask = mask.dstAccess,
        .oldLayout = oldLayout.toVkFlag(),
        .newLayout = newLayout.toVkFlag(),
        .srcQueueFamilyIndex = vk.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = vk.VK_QUEUE_FAMILY_IGNORED,
        .image = img,
        .subresourceRange = subRange,
    };
    return barrier;
}

pub fn makeBarrier(buf: vk.VkBuffer, mask: BarrierMask) vk.VkBufferMemoryBarrier2 {
    const barrier = vk.VkBufferMemoryBarrier2{
        .sType = vk.VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER_2,
        .srcStageMask = mask.srcStage,
        .srcAccessMask = mask.srcAccess,
        .dstStageMask = mask.dstStage,
        .dstAccessMask = mask.dstAccess,
        .srcQueueFamilyIndex = vk.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = vk.VK_QUEUE_FAMILY_IGNORED,
        .buffer = buf,
        .offset = 0,
        .size = vk.VK_WHOLE_SIZE, // whole Buffer
    };
    return barrier;
}
