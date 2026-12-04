const AlignedShaderData = @import("../../../shader/ShaderData.zig").AlignedShaderData;
const ShaderDef = @import("../../../shader/ShaderDef.zig").ShaderDef;
const ResourceMan = @import("../../sys/ResourceMan.zig").ResourceMan;
const SpecData = @import("../../help/Types.zig").SpecData;
const vkFn = @import("../../../.modules/vk.zig").vkFn;
const vk = @import("../../../.modules/vk.zig").c;
const vhF = @import("../../help/Functions.zig");
const vhE = @import("../../help/Enums.zig");

pub const Shader = struct {
    handle: vk.VkShaderEXT,
    stage: vhE.ShaderStage,

    pub fn init(gpi: vk.VkDevice, shaderDef: ShaderDef, data: AlignedShaderData, resMan: *const ResourceMan) !Shader {
        const stageEnum = shaderDef.typ;
        const vkStage = vhF.getShaderBit(stageEnum);

        var flags: vk.VkShaderCreateFlagsEXT = vk.VK_SHADER_CREATE_DESCRIPTOR_HEAP_BIT_EXT;
        if (stageEnum == .meshNoTask) flags |= vk.VK_SHADER_CREATE_NO_TASK_SHADER_BIT_EXT;

        const nextStage: vk.VkShaderStageFlagBits = switch (stageEnum) {
            .vert, .meshWithTask, .meshNoTask => vk.VK_SHADER_STAGE_FRAGMENT_BIT,
            .task => vk.VK_SHADER_STAGE_MESH_BIT_EXT,
            else => 0,
        };

        var entries = [_]vk.VkSpecializationMapEntry{
            .{ .constantID = 0, .offset = @offsetOf(SpecData, "threadX"), .size = @sizeOf(u32) },
            .{ .constantID = 1, .offset = @offsetOf(SpecData, "threadY"), .size = @sizeOf(u32) },
            .{ .constantID = 2, .offset = @offsetOf(SpecData, "threadZ"), .size = @sizeOf(u32) },
        };

        const specData = SpecData{ .threadX = 8, .threadY = 8, .threadZ = 1 };

        const specInf = vk.VkSpecializationInfo{
            .mapEntryCount = entries.len,
            .pMapEntries = &entries,
            .dataSize = @sizeOf(SpecData),
            .pData = &specData,
        };

        const resourceMapping = vk.VkDescriptorSetAndBindingMappingEXT{
            .sType = vk.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_AND_BINDING_MAPPING_EXT,
            .descriptorSet = 0, // all resources
            .firstBinding = 0,
            .bindingCount = 1,
            .resourceMask = vk.VK_SPIRV_RESOURCE_TYPE_SAMPLED_IMAGE_BIT_EXT |
                vk.VK_SPIRV_RESOURCE_TYPE_READ_WRITE_IMAGE_BIT_EXT |
                vk.VK_SPIRV_RESOURCE_TYPE_UNIFORM_BUFFER_BIT_EXT |
                vk.VK_SPIRV_RESOURCE_TYPE_READ_WRITE_STORAGE_BUFFER_BIT_EXT |
                vk.VK_SPIRV_RESOURCE_TYPE_READ_ONLY_STORAGE_BUFFER_BIT_EXT,
            .source = vk.VK_DESCRIPTOR_MAPPING_SOURCE_HEAP_WITH_CONSTANT_OFFSET_EXT,
            .sourceData = .{
                .constantOffset = .{
                    .heapOffset = @intCast(resMan.descMan.startOffset),
                    .heapArrayStride = @intCast(resMan.descMan.descStride),
                    .pEmbeddedSampler = null,
                    .samplerHeapOffset = 0,
                    .samplerHeapArrayStride = 0,
                },
            },
        };

        const samplerMapping = vk.VkDescriptorSetAndBindingMappingEXT{
            .sType = vk.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_AND_BINDING_MAPPING_EXT,
            .descriptorSet = 1, // samplers
            .firstBinding = 0,
            .bindingCount = 1,
            .resourceMask = vk.VK_SPIRV_RESOURCE_TYPE_SAMPLER_BIT_EXT,
            .source = vk.VK_DESCRIPTOR_MAPPING_SOURCE_HEAP_WITH_CONSTANT_OFFSET_EXT,
            .sourceData = .{
                .constantOffset = .{
                    .heapOffset = @intCast(resMan.descMan.samplerStartOffset),
                    .heapArrayStride = @intCast(resMan.descMan.samplerStride),
                    .pEmbeddedSampler = null,
                    .samplerHeapOffset = 0,
                    .samplerHeapArrayStride = 0,
                },
            },
        };

        const mappings = [_]vk.VkDescriptorSetAndBindingMappingEXT{ resourceMapping, samplerMapping };

        const mappingInf = vk.VkShaderDescriptorSetAndBindingMappingInfoEXT{
            .sType = vk.VK_STRUCTURE_TYPE_SHADER_DESCRIPTOR_SET_AND_BINDING_MAPPING_INFO_EXT,
            .mappingCount = 2,
            .pMappings = &mappings,
        };

        const shaderInf = vk.VkShaderCreateInfoEXT{
            .sType = vk.VK_STRUCTURE_TYPE_SHADER_CREATE_INFO_EXT,
            .pNext = &mappingInf,
            .flags = flags,
            .stage = vkStage,
            .nextStage = nextStage,
            .codeType = vk.VK_SHADER_CODE_TYPE_SPIRV_EXT,
            .codeSize = data.len,
            .pCode = @ptrCast(data.ptr),
            .pName = "main",
            .setLayoutCount = 0,
            .pSetLayouts = null,
            .pushConstantRangeCount = 0,
            .pPushConstantRanges = null,
            .pSpecializationInfo = &specInf,
        };
        var handle: vk.VkShaderEXT = undefined;
        try vhF.check(vkFn.vkCreateShadersEXT.?(gpi, 1, &shaderInf, null, &handle), "Shader Creation Failed");

        return .{
            .handle = handle,
            .stage = stageEnum,
        };
    }

    pub fn deinit(self: *Shader, gpi: vk.VkDevice) void {
        vkFn.vkDestroyShaderEXT.?(gpi, self.handle, null);
    }
};
