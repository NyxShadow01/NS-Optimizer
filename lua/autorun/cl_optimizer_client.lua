if SERVER then
    AddCSLuaFile()
    return
end

local TWEAKS = {
    shadows = {},
    sky = { r_3dsky = "0" },
    postfx = { mat_motion_blur_enabled = "0", pp_bloom = "0", pp_dof = "0", pp_sobel = "0", pp_toytown = "0", pp_sharpen = "0" },
    details = { cl_detaildist = "0", cl_detailfade = "0" },
    debris = { r_decals = "0", cl_phys_props_max = "0", r_drawflecks = "0", r_drawmodeldecals = "0" },
    multicore = { gmod_mcore_test = "1", mat_queue_mode = "-1", cl_threaded_bone_setup = "1" },
}

OPTIMIZER_CLIENT = {}

local enabled = {}
for name in pairs(TWEAKS) do
    enabled[name] = CreateClientConVar("optimizer_cl_" .. name, "0", true, false)
end
local nameDist = CreateClientConVar("optimizer_cl_namedist", tostring(OPTIMIZER_CONFIG.NameDistance or 1500), true, false)
local screenDist = CreateClientConVar("optimizer_cl_screendist", tostring(OPTIMIZER_CONFIG.ScreenDistance or 1500), true, false)

local function Run(command, value)
    if IsConCommandBlocked(command) then
        print("[NS Optimizer] " .. command .. " : blocked")
        return
    end
    RunConsoleCommand(command, value)
end

local function Apply(name)
    for command, value in pairs(TWEAKS[name]) do
        local cvar = GetConVar(command)
        if cvar then
            local key = "optimizer_old_" .. command
            if enabled[name]:GetBool() then
                if not cookie.GetString(key) then cookie.Set(key, cvar:GetString()) end
                Run(command, value)
            elseif cookie.GetString(key) then
                Run(command, cookie.GetString(key))
                cookie.Delete(key)
            end
        end
    end
end

local noShadow = {}

local shadowsOff = false

local function Shadows()
    local off = enabled.shadows:GetBool()
    if off ~= shadowsOff and render.SetShadowsDisabled then
        shadowsOff = off
        render.SetShadowsDisabled(off)
    end
    if enabled.shadows:GetBool() then
        for _, ent in ipairs(ents.GetAll()) do
            if noShadow[ent] or not ent:IsEffectActive(EF_NOSHADOW) then
                noShadow[ent] = true
                ent:DrawShadow(false)
                ent:DestroyShadow()
            end
        end
    else
        for ent in pairs(noShadow) do
            if IsValid(ent) then
                ent:DrawShadow(true)
                ent:CreateShadow()
                ent:MarkShadowAsDirty()
            end
            noShadow[ent] = nil
        end
    end
end

timer.Create("Optimizer_Shadows", 0.5, 0, Shadows)

timer.Create("Optimizer_Decals", 0.1, 0, function()
    if not enabled.debris:GetBool() or not IsValid(LocalPlayer()) then return end
    if not IsConCommandBlocked("r_cleardecals") then LocalPlayer():ConCommand("r_cleardecals") end
end)

timer.Create("Optimizer_Debris", 5, 0, function()
    if enabled.debris:GetBool() then game.RemoveRagdolls() end
end)

local function Verify()
    local refused = {}
    for name, commands in pairs(TWEAKS) do
        if enabled[name]:GetBool() then
            for command, value in pairs(commands) do
                local cvar = GetConVar(command)
                if not cvar or cvar:GetFloat() ~= tonumber(value) then refused[#refused + 1] = command end
            end
        end
    end
    if #refused > 0 then
        chat.AddText(Color(230, 70, 70), "[NS Optimizer] " .. OPTIMIZER_Text("blocked") .. " : " .. table.concat(refused, ", "))
    end
end

hook.Add("ShutDown", "Optimizer_ClientRestore", function()
    if shadowsOff then render.SetShadowsDisabled(false) end
    for name, commands in pairs(TWEAKS) do
        for command in pairs(commands) do
            local key = "optimizer_old_" .. command
            local old = cookie.GetString(key)
            if old then
                Run(command, old)
                cookie.Delete(key)
            end
        end
    end
end)

function OPTIMIZER_CLIENT.Get(name)
    return enabled[name]:GetBool()
end

function OPTIMIZER_CLIENT.Set(values, names, screens)
    for name, value in pairs(values) do
        enabled[name]:SetBool(value)
    end
    nameDist:SetInt(names)
    screenDist:SetInt(screens)
    timer.Simple(0, function()
        for name in pairs(TWEAKS) do Apply(name) end
        Shadows()
        timer.Simple(1, Verify)
    end)
end

function OPTIMIZER_CLIENT.Distances()
    return nameDist:GetInt(), screenDist:GetInt()
end

function OPTIMIZER_CLIENT.Risk()
    local score = 0
    for _, addon in ipairs(engine.GetAddons()) do
        if addon.mounted then
            score = score + 0.05
            local title = string.lower(addon.title or "")
            for _, word in ipairs({ "portal", "mirror", "stormfox", "atmos", "pac3", "rtx", "seamless", "gshader", "lighting" }) do
                if string.find(title, word, 1, true) then
                    score = score + 3
                    break
                end
            end
        end
    end
    local hooks = hook.GetTable()
    for _, event in ipairs({ "RenderScene", "PreRender", "PostDrawOpaqueRenderables", "PostDrawTranslucentRenderables", "RenderScreenspaceEffects" }) do
        score = score + table.Count(hooks[event] or {}) * 0.3
    end
    if score >= 15 then return "high" end
    if score >= 6 then return "medium" end
    return "low"
end

hook.Add("PostProcessPermitted", "Optimizer_PostFX", function()
    if enabled.postfx:GetBool() then return false end
end)

local function TooFar(ent, distance)
    return distance > 0 and ent:GetPos():DistToSqr(EyePos()) > distance * distance
end

hook.Add("HUDDrawTargetID", "Optimizer_Names", function()
    local target = LocalPlayer():GetEyeTrace().Entity
    if IsValid(target) and target:IsPlayer() and TooFar(target, nameDist:GetInt()) then return false end
end)

local function Empty() end
local screens = {}

timer.Create("Optimizer_Screens", 0.25, 0, function()
    local distance = screenDist:GetInt()
    for _, ent in ipairs(ents.GetAll()) do
        if (OPTIMIZER_CONFIG.ScreenClasses or {})[ent:GetClass()] then
            if TooFar(ent, distance) then
                if not ent.RenderOverride then
                    ent.RenderOverride = Empty
                    screens[ent] = true
                end
            elseif screens[ent] then
                ent.RenderOverride = nil
                screens[ent] = nil
            end
        end
    end
end)

hook.Add("InitPostEntity", "Optimizer_Client", function()
    for name in pairs(TWEAKS) do
        if enabled[name]:GetBool() then Apply(name) end
    end
    timer.Simple(3, Verify)
    for _, command in ipairs({ "mat_picmip", "mat_forceaniso" }) do
        local old = cookie.GetString("optimizer_old_" .. command)
        if old then
            Run(command, old)
            cookie.Delete("optimizer_old_" .. command)
        end
    end

    local meta = FindMetaTable("Player")
    local draw = meta.drawPlayerInfo
    if draw then
        meta.drawPlayerInfo = function(ply, ...)
            if TooFar(ply, nameDist:GetInt()) then return end
            return draw(ply, ...)
        end
    end

    timer.Create("Optimizer_FPS", 10, 0, function()
        net.Start("optimizer_fps")
        net.WriteUInt(math.Clamp(math.Round(1 / math.max(RealFrameTime(), 0.001)), 0, 1023), 10)
        net.SendToServer()
    end)
end)
