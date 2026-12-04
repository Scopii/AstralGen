const ShaderDef = @import("../shader/ShaderDef.zig").ShaderDef;

// Shader Compilation
pub const SHADER_ENSURE_FILE = true;
pub const SHADER_HOTLOAD = true;
pub const SHADER_LAUNCH_COMPILE_ALL = false;
pub const SHADER_COMPILE_FIRST_USE = false;
pub const SHADER_MAX = 64;
// Paths
pub const ROOT_PATH: []const u8 = "../..";
pub const SHADER_PATH: []const u8 = "src/.assets/passes";
pub const SPRV_PATH: []const u8 = "zig-out/shaders";

// Shaders
// pub const cullTestComp = ShaderDef.init(20, .comp, "cullTest/comp.slang", "cullTestComp.spv");
// pub const cullTestMesh = ShaderDef.init(22, .meshNoTask, "cullTest/mesh.slang", "cullTestMesh.spv");
// pub const cullTestFrag = ShaderDef.init(24, .frag, "cullTest/frag.slang", "cullTestFrag.spv");

pub const quantComp = ShaderDef.init(.comp, "quant/comp.slang", "quantComp.spv");
pub const quantGrid = ShaderDef.init(.meshNoTask, "quant/mesh.slang", "quantMesh.spv");
pub const quantPlane = ShaderDef.init(.meshNoTask, "quant/mesh2.slang", "quantMesh2.spv");
pub const frustumMesh = ShaderDef.init(.meshNoTask, "quant/frustumMesh.slang", "frustumMesh.spv");
pub const quantFrag = ShaderDef.init(.frag, "quant/frag.slang", "quantFrag.spv");

pub const editorGridMesh = ShaderDef.init(.meshNoTask, "editorGrid/mesh.slang", "editorGridMesh.spv");
pub const editorGridFrag = ShaderDef.init(.frag, "editorGrid/frag.slang", "editorGridFrag.spv");

pub const t1Comp = ShaderDef.init(.comp, "compTest/comp.slang", "t1Comp.spv");

pub const imguiVert = ShaderDef.init(.vert, "Imgui/vertex.slang", "imguiVertex.spv");
pub const imguiFrag = ShaderDef.init(.frag, "Imgui/frag.slang", "imguiFrag.spv");

pub const depthViewComp = ShaderDef.init(.comp, "depthView/reverseZcomp.slang", "depthViewComp.spv");
pub const compositeVert = ShaderDef.init(.vert, "composite/vert.slang", "compositeVert.spv");
pub const compositeFrag = ShaderDef.init(.frag, "composite/frag.slang", "compositeFrag.spv");

pub const SHADER_DEFINITIONS: []const ShaderDef = &.{
    // cullTestComp,
    // cullTestMesh,
    // cullTestFrag,

    quantComp,
    quantGrid,
    quantPlane,
    frustumMesh,
    quantFrag,

    editorGridMesh,
    editorGridFrag,

    t1Comp,

    imguiVert,
    imguiFrag,

    depthViewComp,
    compositeVert,
    compositeFrag,
};

// OLD PASSES //

// pub const t1Comp = ShaderInf.init(0, .comp, "compTest/comp.slang", "t1Comp.spv");

// pub const t2Vert = ShaderInf.init(1, .vert, "grapTest/vert.slang", "t2Vert.spv");
// pub const t2Frag = ShaderInf.init(2, .frag, "grapTest/frag.slang", "t2Frag.spv");

// pub const t3Mesh = ShaderInf.init(3, .meshNoTask, "meshTest/mesh.slang", "t3Mesh.spv");
// pub const t3Frag = ShaderInf.init(4, .frag, "meshTest/frag.slang", "t3Frag.spv");

// pub const t4Task = ShaderInf.init(5, .task, "taskTest/task.slang", "t4Task.spv");
// pub const t4Mesh = ShaderInf.init(6, .mesh, "taskTest/mesh.slang", "t4Mesh.spv");
// pub const t4Frag = ShaderInf.init(7, .frag, "taskTest/frag.slang", "t4Frag.spv");

// pub const gridTask = ShaderInf.init(8, .task, "gridTest/task.slang", "gridTask.spv");
// pub const gridMesh = ShaderInf.init(9, .mesh, "gridTest/mesh.slang", "gridMesh.spv");
// pub const gridFrag = ShaderInf.init(10, .frag, "gridTest/frag.slang", "gridFrag.spv");

// pub const indirectComp = ShaderInf.init(11, .comp, "indirectTest/comp.slang", "indirectComp.spv");
// pub const indirectTask = ShaderInf.init(12, .task, "indirectTest/task.slang", "indirectTask.spv");
// pub const indirectMesh = ShaderInf.init(13, .mesh, "indirectTest/mesh.slang", "indirectMesh.spv");
// pub const indirectFrag = ShaderInf.init(14, .frag, "indirectTest/frag.slang", "indirectFrag.spv");

// pub const shadersToCompile: []const ShaderInf = &.{
//     // t1Comp,
//     // t2Vert,
//     // t2Frag,
//     // t3Mesh,
//     // t3Frag,
//     // t4Task,
//     // t4Mesh,
//     // t4Frag,
//     // gridTask,
//     // gridMesh,
//     // gridFrag,
//     // indirectComp,
//     // indirectTask,
//     // indirectMesh,
//     // indirectFrag,
// };
