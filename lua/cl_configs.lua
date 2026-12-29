OPTIMIZER_CONFIG = {
    Enabled   = true,

    Language = "en",

    Gamemode = "sandbox",
    --- Gamemode = "darkrp",
    --- Gamemode = "terrortown",
    --- Gamemode = "prop_hunt",
    --- Gamemode = "murder",
    --- Gamemode = "all",

    TestCommand  = "testoptimizer", --- 1: Enable the test system / 2: Freeze the test system / 0: Disable
    Command      = "optimizer", --- 1: Enable the system / 0: Disable
    MenuCommand  = "ns_menuoptimizer",
    DebugCommand = "optimizer_debug", --- 1: Enable the hidden props counter / 0: Disable

    Level     = 3, --- (recommended / on a scale of 1 to 5)

    Frustum      = true,
    HideShadows  = true,
    PlayerToggle = true,
    TestMode     = true,
    TestBoxes    = true,
    Debug        = true,
    SeeFromCamera = false, --- Set to “false” for multiplayer games

    MenuGroups   = {"superadmin"},
    TestGroups   = {"superadmin", "admin"},

    FreezeOnDrop  = false,
    NoCollideHeld = false,

    AutoFreeze = false,
    FreezeTime = 30,
    AutoClean  = false,
    CleanTime  = 10,

    NameDistance   = 1500,
    ScreenDistance = 1500,
    ScreenClasses  = {
        sammyservers_textscreen = true,
        textscreen = true,
    },

    TestRotateSpeed  = 60,
    TestLockMovement = false,

    Occlusion = true,
    Fade      = true,
    FadeBand  = 0.2,

    Classes = {
        prop_physics = true,
        prop_physics_multiplayer = true,
        prop_dynamic = true,
        prop_dynamic_override = true,
        prop_sphere = true,
        prop_ragdoll = false,
    },

    IgnoreModels = {
        --- ["models/props_c17/oildrum001.mdl"] = true,
    },
}
