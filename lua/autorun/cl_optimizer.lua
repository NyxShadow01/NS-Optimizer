if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("cl_configs.lua")
    return
end

include("cl_configs.lua")

local CFG = OPTIMIZER_CONFIG

local LEVELS = {
    { Margin = 3,  Near = 0, Interval = 0.03, FadeScale = 40,  FadeMin = 1000, FadeMax = 10000 },
    { Margin = 8,  Near = 0, Interval = 0.04, FadeScale = 60,  FadeMin = 1500, FadeMax = 15000 },
    { Margin = 15, Near = 0, Interval = 0.06, FadeScale = 80,  FadeMin = 2500, FadeMax = 20000 },
    { Margin = 25, Near = 0, Interval = 0.08, FadeScale = 110, FadeMin = 3500, FadeMax = 30000 },
    { Margin = 35, Near = 0, Interval = 0.10, FadeScale = 140, FadeMin = 5000, FadeMax = 40000 },
}

local function ApplyLevel()
    local level = math.Clamp(math.Round(tonumber(CFG.Level) or 3), 1, #LEVELS)
    for key, value in pairs(LEVELS[level]) do CFG[key] = value end
end

ApplyLevel()

local cvOn     = CreateClientConVar(CFG.Command or "optimizer", "1", true, false)
local cvDebug  = CreateClientConVar(CFG.DebugCommand or "optimizer_debug", "0", true, false)

local FADE_BAND = math.Clamp(CFG.FadeBand, 0.05, 1)

local alpha, fading = {}, {}

local CLASSES = CFG.Classes
local NEAR = CFG.Near

local tracked, hidden, count = {}, {}, 0
local nextScan, nextCheck, cursor = 0, 0, 0
local eyePos, eyeAng, eyeFov

local function Empty() end

local function Faded(self, flags)
    render.SetBlend(alpha[self] or 1)
    self:DrawModel(flags)
    render.SetBlend(1)
end

local function StopFade(ent)
    if not fading[ent] then return end
    fading[ent], alpha[ent] = nil, nil
    if IsValid(ent) and ent.RenderOverride == Faded then ent.RenderOverride = nil end
end

local function Fade(ent, a)
    if not fading[ent] then
        if ent.RenderOverride then return end
        ent.RenderOverride = Faded
        fading[ent] = true
    end
    alpha[ent] = a
end

local function FadeAlpha(radius, dist)
    if not CFG.Fade then return 1 end
    local minD = CFG.FadeMin
    local far = math.Clamp(radius * CFG.FadeScale, minD, math.max(minD, CFG.FadeMax))
    return math.Clamp((far - (dist - radius)) / (far * FADE_BAND), 0, 1)
end

local function Hide(ent)
    StopFade(ent)
    if hidden[ent] or ent.RenderOverride then return end
    ent.RenderOverride = Empty
    local hadShadow = CFG.HideShadows and not ent:IsEffectActive(EF_NOSHADOW)
    if hadShadow then
        ent:DrawShadow(false)
        ent:DestroyShadow()
    end
    hidden[ent] = hadShadow and "shadow" or true
    count = count + 1
end

local function Show(ent)
    if not hidden[ent] then return end
    local hadShadow = hidden[ent] == "shadow"
    hidden[ent] = nil
    count = count - 1
    if not IsValid(ent) then return end
    if ent.RenderOverride == Empty then ent.RenderOverride = nil end
    if hadShadow then
        ent:DrawShadow(true)
        ent:CreateShadow()
        ent:MarkShadowAsDirty()
    end
end

local function ShowAll()
    for ent in pairs(hidden) do Show(ent) end
    for ent in pairs(fading) do StopFade(ent) end
end

local cvTest = CreateClientConVar(CFG.TestCommand or "testoptimizer", "0", false, false)
local frozen -- vue figée (test 2)

local function Tangents(fov)
    local margin = math.rad(math.Clamp(CFG.Margin, 0, 45))
    local v = math.tan(math.rad(fov) / 2) * 0.75
    local h = v * ScrW() / ScrH()
    local max = math.rad(85)
    return math.tan(math.min(math.atan(h) + margin, max)), math.tan(math.min(math.atan(v) + margin, max))
end

local function Allowed()
    local ply = LocalPlayer()
    return IsValid(ply) and table.HasValue(CFG.TestGroups or { "superadmin" }, ply:GetUserGroup())
end

local function TestLevel()
    if not (CFG.TestMode and Allowed()) then return 0 end
    return cvTest:GetInt()
end

local function Reference()
    local mode = TestLevel()
    if mode <= 0 then
        frozen = nil
        local ply = LocalPlayer()
        if CFG.SeeFromCamera and IsValid(ply) and GetViewEntity() ~= ply then
            return ply:EyePos(), ply:EyeAngles(), ply:GetFOV()
        end
        return eyePos, eyeAng, eyeFov
    end
    local ply = LocalPlayer()
    if mode == 2 then
        frozen = frozen or { ply:EyePos(), ply:EyeAngles(), ply:GetFOV(), ply:GetPos() }
        return frozen[1], frozen[2], frozen[3]
    end
    frozen = nil
    return ply:EyePos(), ply:EyeAngles(), ply:GetFOV()
end

local occ = setmetatable({}, { __mode = "k" })
local result = {}
local trace = { mask = MASK_OPAQUE, output = result, filter = function() return false end }

local function CanSee(from, to)
    trace.start, trace.endpos = from, to
    util.TraceLine(trace)
    return result.Fraction >= 1 or result.HitPos:DistToSqr(to) < 16
end

local function NotBehindWall(ent, from, now)
    local cache = occ[ent]
    if cache and now < cache.expires then return cache.visible end
    local visible = CanSee(from, ent:WorldSpaceCenter())
    if not visible then
        local a, b = ent:OBBMins(), ent:OBBMaxs()
        for i = 0, 7 do
            local corner = Vector(i % 2 == 0 and a.x or b.x, math.floor(i / 2) % 2 == 0 and a.y or b.y, i < 4 and a.z or b.z)
            if CanSee(from, ent:LocalToWorld(corner)) then visible = true break end
        end
    end
    occ[ent] = { visible = visible, expires = now + 0.12 + math.Rand(0, 0.08) }
    return visible
end

hook.Add("RenderScene", "Optimizer_View", function(pos, ang, fov)
    eyePos, eyeAng, eyeFov = pos, ang, fov
end)

local function GoodGamemode()
    local wanted = string.lower(CFG.Gamemode or "all")
    return wanted == "all" or wanted == string.lower(engine.ActiveGamemode())
end

hook.Add("InitPostEntity", "Optimizer_Gamemode", function()
    if GoodGamemode() then return end
    print("[NS Optimizer] " .. OPTIMIZER_Text("inactive") .. " : " .. engine.ActiveGamemode())
end)

hook.Add("Think", "Optimizer", function()
    if not CFG.Enabled or not GoodGamemode() or (CFG.PlayerToggle and not cvOn:GetBool()) then
        ShowAll()
        return
    end
    if not eyePos then return end

    local now = RealTime()

    if now >= nextScan then
        nextScan = now + 1
        tracked = {}
        for _, ent in ipairs(ents.GetAll()) do
            if CLASSES[ent:GetClass()] and not CFG.IgnoreModels[string.lower(ent:GetModel() or "")] then tracked[#tracked + 1] = ent end
        end
        for ent in pairs(hidden) do
            if not IsValid(ent) then Show(ent) end
        end
        for ent in pairs(fading) do
            if not IsValid(ent) then StopFade(ent) end
        end
    end


    local pos, ang, fov = Reference()
    local tanH, tanV = Tangents(fov)
    local padH, padV = math.sqrt(1 + tanH * tanH), math.sqrt(1 + tanV * tanV)
    local forward, right, up = ang:Forward(), ang:Right(), ang:Up()

    local batch = math.min(#tracked, math.max(10, math.ceil(#tracked * FrameTime() / CFG.Interval)))
    for _ = 1, batch do
        cursor = cursor % #tracked + 1
        local ent = tracked[cursor]
        if IsValid(ent) and not ent:IsDormant() then
            local v = ent:WorldSpaceCenter() - pos
            local radius = ent:BoundingRadius()
            local distSqr = v:LengthSqr()
            local visible = distSqr <= (radius + NEAR) ^ 2

            if not visible then
                visible = true
                if CFG.Frustum then
                    local x = v:Dot(forward)
                    visible = x > -radius
                        and math.abs(v:Dot(right)) <= x * tanH + radius * padH
                        and math.abs(v:Dot(up)) <= x * tanV + radius * padV
                end
                if visible and CFG.Occlusion then visible = NotBehindWall(ent, pos, now) end
            end

            local a = visible and FadeAlpha(radius, math.sqrt(distSqr)) or 0
            if a <= 0 then
                Hide(ent)
            else
                Show(ent)
                if a < 1 then Fade(ent, a) else StopFade(ent) end
            end
        end
    end
end)

hook.Add("HUDPaint", "Optimizer_Debug", function()
    if not (CFG.Debug and cvDebug:GetBool() and Allowed()) then return end
    draw.SimpleTextOutlined("NS Optimizer | " .. OPTIMIZER_Text("hidden") .. " : " .. count .. " / " .. #tracked,
        "DermaLarge", 20, 20, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
end)

local PARTS = {
    { { 0, 0, 72, 2, 2 }, { 0, 0, 70, 4.5, 4 }, { 0, 0, 66, 5.5, 5 }, { 0, 0, 62, 4.5, 4 }, { 0, 0, 60, 2.5, 2.5 } },
    { { 0, 0, 60, 2.5, 2.5 }, { 0, 0, 57, 2.5, 2.5 } },
    { { 0, 0, 57, 4, 9 }, { 0, 0, 52, 6, 11 }, { 0, 0, 44, 4.5, 8 }, { 0, 0, 36, 5, 9 }, { 0, 0, 32, 4.5, 8 } },
}
for _, s in ipairs({ -1, 1 }) do
    PARTS[#PARTS + 1] = { { 0, 11 * s, 55, 3, 3 }, { 0, 13.5 * s, 44, 2.3, 2.3 }, { 1, 14.5 * s, 34, 1.8, 1.8 }, { 2, 15 * s, 29, 2, 1.5 } }
    PARTS[#PARTS + 1] = { { 0, 4.5 * s, 34, 4, 4 }, { 0.5, 5 * s, 18, 3, 3 }, { 0, 5.5 * s, 4, 2, 2 }, { 0, 5.5 * s, 0, 2.5, 2.5 } }
    PARTS[#PARTS + 1] = { { 0, 5.5 * s, 4, 2, 2 }, { 7, 5.5 * s, 1, 1, 2.5 } }
end

local SEGMENTS = 8

local function DrawPerson(feet, yaw)
    local angle = Angle(0, yaw, 0)
    local line = Color(150, 255, 165, 255)
    local function World(x, y, z)
        local offset = Vector(x, y, z)
        offset:Rotate(angle)
        return feet + offset
    end
    render.SetColorMaterial()
    for _, part in ipairs(PARTS) do
        local previous
        for _, slice in ipairs(part) do
            local ring = {}
            for i = 1, SEGMENTS do
                local turn = math.rad((i - 1) * 360 / SEGMENTS)
                ring[i] = World(slice[1] + math.cos(turn) * slice[4], slice[2] + math.sin(turn) * slice[5], slice[3])
            end
            for i = 1, SEGMENTS do
                render.DrawLine(ring[i], ring[i % SEGMENTS + 1], line, true)
                if previous then
                    render.DrawLine(previous[i], ring[i], line, true)
                end
            end
            previous = ring
        end
    end
end

hook.Add("PostDrawTranslucentRenderables", "Optimizer_Test", function(depth, skybox)
    if depth or skybox or TestLevel() <= 0 or not eyePos then return end
    local pos, ang, fov = Reference()
    local tanH, tanV = Tangents(fov)
    local forward, right, up = ang:Forward(), ang:Right() * tanH, ang:Up() * tanV
    local accent, green = Color(93, 165, 100), Color(0, 255, 90)

    local function Hit(x, y)
        local dir = (forward + right * x + up * y):GetNormalized()
        trace.start, trace.endpos = pos, pos + dir * 4000
        util.TraceLine(trace)
        return result.HitPos + result.HitNormal
    end

    local sides = { { -1, 1, 1, 1 }, { 1, 1, 1, -1 }, { 1, -1, -1, -1 }, { -1, -1, -1, 1 } }
    render.SetColorMaterial()
    for _, side in ipairs(sides) do
        local last = Hit(side[1], side[2])
        render.DrawLine(pos, last, accent, true)
        for i = 1, 16 do
            local point = Hit(Lerp(i / 16, side[1], side[3]), Lerp(i / 16, side[2], side[4]))
            render.DrawLine(last, point, accent, true)
            last = point
        end
    end

    if TestLevel() == 1 then
        render.DrawWireframeBox(pos, Angle(0, ang.y, 0), Vector(-16, -16, -64), Vector(16, 16, 8), green, true)
    elseif frozen then
        DrawPerson(frozen[4], frozen[2].y)
    end
end)

function OPTIMIZER_ApplySettings(data)
    ShowAll()
    for key, value in pairs(data) do
        if key == "Classes" then
            table.Empty(CFG.Classes)
            for class, enabled in pairs(value) do CFG.Classes[class] = enabled end
        else
            CFG[key] = value
        end
    end
    ApplyLevel()
    FADE_BAND = math.Clamp(CFG.FadeBand, 0.05, 1)
    table.Empty(occ)
    tracked = {}
    nextScan, nextCheck = 0, 0
end

local ROTATE_KEYS = { [KEY_PAD_2] = true, [KEY_PAD_4] = true, [KEY_PAD_6] = true, [KEY_PAD_8] = true }

local function Rotating()
    return TestLevel() == 2 and frozen ~= nil
end

local function Down(key)
    return input.IsKeyDown(key) and 1 or 0
end

hook.Add("Think", "Optimizer_Rotate", function()
    if not Rotating() then return end
    if gui.IsConsoleVisible() or gui.IsGameUIVisible() or LocalPlayer():IsTyping() or vgui.GetKeyboardFocus() then return end
    local step = (CFG.TestRotateSpeed or 60) * RealFrameTime()
    local ang = frozen[2]
    ang.y = math.NormalizeAngle(ang.y + (Down(KEY_PAD_4) - Down(KEY_PAD_6)) * step)
    ang.p = math.Clamp(ang.p + (Down(KEY_PAD_2) - Down(KEY_PAD_8)) * step, -89, 89)
end)

hook.Add("PlayerBindPress", "Optimizer_Rotate", function(_, _, _, code)
    if code and ROTATE_KEYS[code] and Rotating() then return true end
end)

hook.Add("StartCommand", "Optimizer_Rotate", function(_, cmd)
    if not CFG.TestLockMovement or not Rotating() then return end
    cmd:ClearMovement()
    cmd:ClearButtons()
end)

hook.Add("PreDrawHalos", "Optimizer_Outline", function()
    if TestLevel() <= 0 then return end
    if CFG.TestBoxes == false then return end
    local visible = {}
    for _, ent in ipairs(tracked) do
        if IsValid(ent) and not ent:IsDormant() and not hidden[ent] then visible[#visible + 1] = ent end
    end
    halo.Add(visible, Color(93, 165, 100), 2, 2, 1, true, true)
end)

hook.Add("ShutDown", "Optimizer_Restore", ShowAll)




