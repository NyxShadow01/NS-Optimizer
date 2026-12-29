local BOOLS = {
    { "Enabled", "Activer le système" },
    { "Frustum", "Masquer hors du champ de vision" },
    { "Occlusion", "Masquer derrière les murs" },
    { "Fade", "Fade distance forcée" },
    { "HideShadows", "Masquer les ombres" },
    { "SeeFromCamera", "Voir la disparition depuis les caméras" },
    { "PlayerToggle", "Les joueurs peuvent désactiver le système" },
    { "TestMode", "Autoriser le mode test" },
    { "TestBoxes", "Cadres sur les props en mode test" },
    { "Debug", "Autoriser le compteur" },
}
local CLASSES = { "prop_physics", "prop_physics_multiplayer", "prop_dynamic", "prop_dynamic_override", "prop_sphere", "prop_ragdoll" }
local LOCKED = { "prop_static", "prop_detail", "worldspawn", "player", "viewmodel", "predicted_viewmodel", "gmod_hands" }
local FORBIDDEN = {}
for _, class in ipairs(LOCKED) do FORBIDDEN[class] = true end
local RISKY = { "ragdoll", "vehicle", "npc_", "weapon_", "func_", "trigger_", "gmod_sent", "lua_", "player_" }

local function ValidClass(class)
    return isstring(class) and #class <= 64 and string.match(class, "^[%w_]+$") ~= nil and not FORBIDDEN[class]
end

local function Risky(class)
    for _, word in ipairs(RISKY) do
        if string.find(class, word, 1, true) then return true end
    end
    return false
end
local GAMEMODES = { "sandbox", "darkrp", "terrortown", "prop_hunt", "murder", "all" }

local function Allowed(ply)
    return IsValid(ply) and table.HasValue(OPTIMIZER_CONFIG.MenuGroups or { "superadmin" }, ply:GetUserGroup())
end

if SERVER then
    AddCSLuaFile()
    include("cl_configs.lua")

    util.AddNetworkString("optimizer_request")
    util.AddNetworkString("optimizer_sync")
    util.AddNetworkString("optimizer_save")
    util.AddNetworkString("optimizer_reset")

    local FILE = "optimizer_config.json"
    local CFG = OPTIMIZER_CONFIG

    local function Clean(data, base)
        local out = table.Copy(base)
        if not istable(data) then return out end
        for _, row in ipairs(BOOLS) do
            if isbool(data[row[1]]) then out[row[1]] = data[row[1]] end
        end
        if isnumber(data.Level) then out.Level = math.Clamp(math.Round(data.Level), 1, 5) end
        if isnumber(data.FadeBand) then out.FadeBand = math.Clamp(data.FadeBand, 0.05, 1) end
        for _, language in ipairs(OPTIMIZER_LANGUAGES) do
            if data.Language == language[1] then out.Language = language[1] end
        end
        if table.HasValue(GAMEMODES, data.Gamemode) then out.Gamemode = data.Gamemode end
        if isbool(data.AutoFreeze) then out.AutoFreeze = data.AutoFreeze end
        if isbool(data.AutoClean) then out.AutoClean = data.AutoClean end
        if isnumber(data.FreezeTime) then out.FreezeTime = math.Clamp(math.Round(data.FreezeTime), 10, 600) end
        if isnumber(data.CleanTime) then out.CleanTime = math.Clamp(math.Round(data.CleanTime), 10, 600) end
        if isbool(data.FreezeOnDrop) then out.FreezeOnDrop = data.FreezeOnDrop end
        if isbool(data.NoCollideHeld) then out.NoCollideHeld = data.NoCollideHeld end
        if istable(data.Classes) then
            local classes, total = {}, 0
            for _, class in ipairs(CLASSES) do classes[class] = out.Classes[class] end
            for class, value in pairs(data.Classes) do
                if total < 60 and ValidClass(class) and isbool(value) then
                    classes[class] = value
                    total = total + 1
                end
            end
            out.Classes = classes
        end
        return out
    end

    local defaults = { FreezeOnDrop = CFG.FreezeOnDrop == true, NoCollideHeld = CFG.NoCollideHeld == true, AutoFreeze = CFG.AutoFreeze == true, AutoClean = CFG.AutoClean == true, FreezeTime = CFG.FreezeTime or 30, CleanTime = CFG.CleanTime or 10, Language = CFG.Language or "en", Level = CFG.Level, FadeBand = CFG.FadeBand, Gamemode = CFG.Gamemode, Classes = {} }
    for _, row in ipairs(BOOLS) do defaults[row[1]] = CFG[row[1]] == true end
    for _, class in ipairs(CLASSES) do defaults.Classes[class] = CFG.Classes[class] == true end

    local current = Clean(util.JSONToTable(file.Read(FILE, "DATA") or ""), defaults)

    local function Sync(target)
        net.Start("optimizer_sync")
        net.WriteTable(current)
        if target then net.Send(target) else net.Broadcast() end
    end

    net.Receive("optimizer_request", function(_, ply)
        if ply.OptimizerSynced then return end
        ply.OptimizerSynced = true
        Sync(ply)
    end)

    net.Receive("optimizer_save", function(_, ply)
        if not Allowed(ply) then return end
        local data = net.ReadTable()
        if not ply:IsSuperAdmin() and istable(data.Classes) then
            for class in pairs(data.Classes) do
                if current.Classes[class] == nil then data.Classes[class] = nil end
            end
        end
        current = Clean(data, current)
        file.Write(FILE, util.TableToJSON(current, true))
        Sync()
        ply:ChatPrint("[NS Optimizer] " .. OPTIMIZER_Text("saved", current.Language))
    end)

    net.Receive("optimizer_reset", function(_, ply)
        if not Allowed(ply) then return end
        file.Delete(FILE)
        current = table.Copy(defaults)
        Sync()
        ply:ChatPrint("[NS Optimizer] " .. OPTIMIZER_Text("resetdone", current.Language))
    end)

    util.AddNetworkString("optimizer_action")

    local OWNED = { "PlayerSpawnedProp", "PlayerSpawnedRagdoll", "PlayerSpawnedEffect" }
    for _, name in ipairs(OWNED) do
        hook.Add(name, "Optimizer_Owner", function(ply, _, ent)
            if IsValid(ent) then ent.OptimizerOwner = ply:SteamID64() or "0" end
        end)
    end

    local function IsProp(ent)
        if not IsValid(ent) then return false end
        local class = ent:GetClass()
        return class == "prop_physics" or class == "prop_physics_multiplayer" or class == "prop_ragdoll"
    end

    local function RestoreCollision(ent)
        if not IsValid(ent) or ent.OptimizerHeld or not ent.OptimizerGroup then return end
        local mins, maxs = ent:WorldSpaceAABB()
        for _, other in ipairs(ents.FindInBox(mins, maxs)) do
            if other:IsPlayer() and other:Alive() then
                timer.Simple(1, function() RestoreCollision(ent) end)
                return
            end
        end
        ent:SetCollisionGroup(ent.OptimizerGroup)
        ent.OptimizerGroup = nil
    end

    hook.Add("OnPhysgunPickup", "Optimizer_Held", function(_, ent)
        ent.OptimizerHeld = true
        if current.NoCollideHeld and IsProp(ent) then
            ent.OptimizerGroup = ent.OptimizerGroup or ent:GetCollisionGroup()
            ent:SetCollisionGroup(COLLISION_GROUP_WORLD)
        end
    end)

    hook.Add("PhysgunDrop", "Optimizer_Held", function(_, ent)
        ent.OptimizerHeld = nil
        if current.FreezeOnDrop and IsProp(ent) then
            timer.Simple(0, function()
                if not IsValid(ent) or ent.OptimizerHeld then return end
                for i = 0, ent:GetPhysicsObjectCount() - 1 do
                    local phys = ent:GetPhysicsObjectNum(i)
                    if IsValid(phys) then phys:EnableMotion(false) end
                end
            end)
        end
        RestoreCollision(ent)
    end)

    local actions = {}

    function actions.freeze()
        local total = 0
        for _, ent in ipairs(ents.GetAll()) do
            local class = ent:GetClass()
            if (class == "prop_physics" or class == "prop_physics_multiplayer" or class == "prop_ragdoll")
                and not ent.OptimizerHeld and not ent:IsPlayerHolding() then
                local moved = false
                for i = 0, ent:GetPhysicsObjectCount() - 1 do
                    local phys = ent:GetPhysicsObjectNum(i)
                    if IsValid(phys) and phys:IsMotionEnabled() then
                        phys:EnableMotion(false)
                        moved = true
                    end
                end
                if moved then total = total + 1 end
            end
        end
        return total
    end

    function actions.clean()
        local online = {}
        for _, ply in ipairs(player.GetAll()) do online[ply:SteamID64() or "0"] = true end
        local total = 0
        for _, ent in ipairs(ents.GetAll()) do
            if ent.OptimizerOwner and not online[ent.OptimizerOwner] then
                ent:Remove()
                total = total + 1
            end
        end
        return total
    end

    local lastFreeze, lastClean = 0, 0
    timer.Create("Optimizer_Tools", 1, 0, function()
        local now = CurTime()
        if current.AutoFreeze and now - lastFreeze >= current.FreezeTime then
            lastFreeze = now
            actions.freeze()
        end
        if current.AutoClean and now - lastClean >= current.CleanTime then
            lastClean = now
            actions.clean()
        end
    end)

    net.Receive("optimizer_action", function(_, ply)
        if not Allowed(ply) then return end
        local name = net.ReadString()
        if not actions[name] then return end
        local key = name == "freeze" and "freezenow" or "cleannow"
        ply:ChatPrint("[NS Optimizer] " .. OPTIMIZER_Text(key, current.Language) .. " : " .. actions[name]())
    end)

    util.AddNetworkString("optimizer_fps")
    util.AddNetworkString("optimizer_diag")

    local ticks, tickrate = 0, 0
    hook.Add("Tick", "Optimizer_Tick", function() ticks = ticks + 1 end)
    timer.Create("Optimizer_Tickrate", 1, 0, function() tickrate, ticks = ticks, 0 end)

    net.Receive("optimizer_fps", function(_, ply)
        ply.OptimizerFPS = net.ReadUInt(10)
    end)

    net.Receive("optimizer_diag", function(_, ply)
        if not Allowed(ply) then return end
        local all, awake, owners = ents.GetAll(), 0, {}
        for _, ent in ipairs(all) do
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) and phys:IsMotionEnabled() and not phys:IsAsleep() then awake = awake + 1 end
            if ent.OptimizerOwner then owners[ent.OptimizerOwner] = (owners[ent.OptimizerOwner] or 0) + 1 end
        end
        local players, ping, fps, counted, top = player.GetAll(), 0, 0, 0, {}
        for _, other in ipairs(players) do
            ping = ping + other:Ping()
            if other.OptimizerFPS then fps, counted = fps + other.OptimizerFPS, counted + 1 end
            local total = owners[other:SteamID64() or "0"]
            if total then top[#top + 1] = { other:Nick(), total } end
        end
        table.sort(top, function(a, b) return a[2] > b[2] end)
        net.Start("optimizer_diag")
        net.WriteTable({
            tick = tickrate .. " / " .. math.Round(1 / engine.TickInterval()),
            entities = #all,
            physics = awake,
            players = #players,
            ping = math.Round(ping / math.max(#players, 1)),
            fps = counted > 0 and math.Round(fps / counted) or "-",
            top = { top[1], top[2], top[3], top[4], top[5] },
        })
        net.Send(ply)
    end)

    return
end

local frame

local C = {
    bg = Color(24, 25, 30), head = Color(30, 31, 38), card = Color(34, 36, 44),
    hover = Color(46, 49, 60), line = Color(62, 65, 78), accent = Color(93, 165, 100),
    text = Color(236, 237, 242), muted = Color(150, 154, 170), dark = Color(20, 20, 24),
}

surface.CreateFont("Opti_Title", { font = "Roboto", size = 22, weight = 800, extended = true })
surface.CreateFont("Opti_Head", { font = "Roboto", size = 15, weight = 800, extended = true })
surface.CreateFont("Opti_Text", { font = "Roboto", size = 16, weight = 500, extended = true })

net.Receive("optimizer_sync", function()
    OPTIMIZER_ApplySettings(net.ReadTable())
end)

hook.Add("InitPostEntity", "Optimizer_Request", function()
    net.Start("optimizer_request")
    net.SendToServer()
end)

local function Text(text, font, x, y, color, ax)
    draw.SimpleText(text, font, x, y, color, ax or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function Button(parent, text, primary, click)
    local b = parent:Add("DButton")
    b:SetText("")
    b.Paint = function(s, w, h)
        local color = primary and C.accent or (s:IsHovered() and C.hover or C.card)
        draw.RoundedBox(8, 0, 0, w, h, color)
        if primary and s:IsHovered() then draw.RoundedBox(8, 0, 0, w, h, Color(255, 255, 255, 40)) end
        Text(text, "Opti_Head", w / 2, h / 2, primary and C.dark or C.text, TEXT_ALIGN_CENTER)
    end
    b.DoClick = function()
        surface.PlaySound("ui/buttonclick.wav")
        click()
    end
    return b
end

local function Card(parent, title)
    local card = parent:Add("DPanel")
    card:Dock(TOP)
    card:DockMargin(0, 0, 8, 10)
    card:DockPadding(8, 36, 8, 8)
    card:SetTall(44)
    card.Paint = function(_, w, h)
        draw.RoundedBox(10, 0, 0, w, h, C.card)
        Text(string.upper(title), "Opti_Head", 16, 19, C.accent)
    end
    function card:Row(class, tall)
        local p = self:Add(class)
        p:Dock(TOP)
        p:SetTall(tall)
        self:SetTall(self:GetTall() + tall)
        return p
    end
    return card
end

local function Toggle(card, text, value, warning)
    local row = card:Row("DButton", warning and 46 or 34)
    row:SetText("")
    row.value = value == true
    row.anim = row.value and 1 or 0
    row.Paint = function(s, w, h)
        if s:IsHovered() then draw.RoundedBox(6, 0, 0, w, h, C.hover) end
        s.anim = math.Approach(s.anim, s.value and 1 or 0, FrameTime() * 8)
        Text(text, "Opti_Text", 8, warning and 15 or h / 2, C.text)
        if warning then Text(warning, "Opti_Head", 8, 34, Color(240, 160, 40)) end
        draw.RoundedBox(10, w - 48, h / 2 - 10, 40, 20, s.value and C.accent or C.line)
        draw.RoundedBox(8, w - 46 + s.anim * 20, h / 2 - 8, 16, 16, s.value and C.dark or C.text)
    end
    row.DoClick = function(s)
        s.value = not s.value
        surface.PlaySound("ui/buttonclick.wav")
    end
    return row
end

local function Slider(card, text, min, max, decimals, value)
    local row = card:Row("DPanel", 48)
    row.value = math.Clamp(value, min, max)
    row:SetCursor("hand")
    row.Paint = function(s, w, h)
        local frac = (s.value - min) / (max - min)
        Text(text, "Opti_Text", 8, 14, C.text)
        Text(string.format("%." .. decimals .. "f", s.value), "Opti_Head", w - 8, 14, C.accent, TEXT_ALIGN_RIGHT)
        draw.RoundedBox(3, 8, 32, w - 16, 6, C.line)
        draw.RoundedBox(3, 8, 32, (w - 16) * frac, 6, C.accent)
        draw.RoundedBox(7, 8 + (w - 16) * frac - 7, 28, 14, 14, C.text)
    end
    row.OnMousePressed = function(s)
        s.drag = true
        s:MouseCapture(true)
    end
    row.OnMouseReleased = function(s)
        s.drag = false
        s:MouseCapture(false)
    end
    row.Think = function(s)
        if not s.drag then return end
        local x = s:CursorPos()
        local frac = math.Clamp((x - 8) / (s:GetWide() - 16), 0, 1)
        s.value = math.Round(min + (max - min) * frac, decimals)
    end
    return row
end

local function OpenMenu()
    local admin = Allowed(LocalPlayer())
    if IsValid(frame) then frame:Remove() end

    local CFG = OPTIMIZER_CONFIG

    frame = vgui.Create("DFrame")
    frame:SetSize(520, math.min(680, ScrH() - 60))
    frame:Center()
    frame:SetTitle("")
    frame:ShowCloseButton(false)
    frame:DockPadding(0, 0, 0, 0)
    frame:MakePopup()
    frame:SetAlpha(0)
    frame:AlphaTo(255, 0.15)
    frame.Paint = function(_, w, h)
        draw.RoundedBox(12, 0, 0, w, h, C.bg)
        draw.RoundedBoxEx(12, 0, 0, w, 56, C.head, true, true, false, false)
        surface.SetDrawColor(C.accent)
        surface.DrawRect(0, 56, w, 2)
        Text("NS Optimizer", "Opti_Title", 18, 29, C.text)
    end

    local close = Button(frame, "X", false, function() frame:Remove() end)
    close:SetPos(520 - 44, 13)
    close:SetSize(30, 30)

    local footer = frame:Add("DPanel")
    footer:Dock(BOTTOM)
    footer:SetTall(62)
    footer:DockPadding(14, 10, 14, 14)
    footer.Paint = nil

    local tabs = frame:Add("DPanel")
    tabs:Dock(TOP)
    tabs:DockMargin(14, 68, 14, 0)
    tabs:SetTall(34)
    tabs.Paint = nil

    local pages, active = {}, 1
    for i, key in ipairs({ "settings", "server", "diag", "language" }) do
        local page = frame:Add("DScrollPanel")
        page:Dock(FILL)
        page:DockMargin(14, 10, 6, 0)
        page:SetVisible(i == 1)
        local bar = page:GetVBar()
        bar:SetWide(6)
        bar:SetHideButtons(true)
        bar.Paint = nil
        bar.btnGrip.Paint = function(_, w, h) draw.RoundedBox(3, 0, 0, w, h, C.line) end
        pages[i] = page

        local tab = tabs:Add("DButton")
        tab:Dock(LEFT)
        tab:DockMargin(0, 0, 6, 0)
        tab:SetWide(118)
        tab:SetText("")
        tab.Paint = function(s, w, h)
            draw.RoundedBox(8, 0, 0, w, h, active == i and C.accent or (s:IsHovered() and C.hover or C.card))
            Text(OPTIMIZER_Text(key), "Opti_Head", w / 2, h / 2, active == i and C.dark or C.text, TEXT_ALIGN_CENTER)
        end
        tab.DoClick = function()
            active = i
            for n, other in ipairs(pages) do other:SetVisible(n == i) end
            frame:InvalidateLayout(true)
            surface.PlaySound("ui/buttonclick.wav")
        end
    end
    local scroll = pages[1]

    local boxes = {}
    local general = Card(scroll, OPTIMIZER_Text("general"))
    for _, row in ipairs(BOOLS) do boxes[row[1]] = Toggle(general, OPTIMIZER_Text(row[1]), CFG[row[1]]) end

    local settings = Card(scroll, OPTIMIZER_Text("settings"))
    local level = Slider(settings, OPTIMIZER_Text("level"), 1, 5, 0, CFG.Level)
    local band = Slider(settings, OPTIMIZER_Text("fadezone"), 0.05, 1, 2, CFG.FadeBand)

    local modes = Card(scroll, OPTIMIZER_Text("gamemode"))
    local selected = CFG.Gamemode
    local line
    for i, name in ipairs(GAMEMODES) do
        if i % 3 == 1 then
            line = modes:Row("DPanel", 36)
            line.Paint = nil
        end
        local chip = line:Add("DButton")
        chip:Dock(LEFT)
        chip:DockMargin(3, 3, 3, 3)
        chip:SetWide(152)
        chip:SetText("")
        chip.Paint = function(s, w, h)
            local on = selected == name
            draw.RoundedBox(8, 0, 0, w, h, on and C.accent or (s:IsHovered() and C.hover or C.line))
            Text(name, "Opti_Head", w / 2, h / 2, on and C.dark or C.text, TEXT_ALIGN_CENTER)
        end
        chip.DoClick = function()
            selected = name
            surface.PlaySound("ui/buttonclick.wav")
        end
    end

    local languages = Card(pages[4], OPTIMIZER_Text("language"))
    local language = CFG.Language or "en"
    local row
    for i, entry in ipairs(OPTIMIZER_LANGUAGES) do
        if i % 3 == 1 then
            row = languages:Row("DPanel", 36)
            row.Paint = nil
        end
        local chip = row:Add("DButton")
        chip:Dock(LEFT)
        chip:DockMargin(3, 3, 3, 3)
        chip:SetWide(152)
        chip:SetText("")
        chip.Paint = function(s, w, h)
            local on = language == entry[1]
            draw.RoundedBox(8, 0, 0, w, h, on and C.accent or (s:IsHovered() and C.hover or C.line))
            Text(entry[2], "Opti_Head", w / 2, h / 2, on and C.dark or C.text, TEXT_ALIGN_CENTER)
        end
        chip.DoClick = function()
            language = entry[1]
            surface.PlaySound("ui/buttonclick.wav")
        end
    end

    local types = Card(scroll, OPTIMIZER_Text("props"))
    local classes, locked = {}, {}
    local function AddLocked(class)
        if locked[class] then return end
        locked[class] = true
        local reason = (class == "prop_static" or class == "prop_detail") and "baked" or "breaks"
        local row = types:Row("DPanel", 46)
        row.Paint = function(_, w, h)
            Text(class, "Opti_Text", 8, 15, C.muted)
            Text(OPTIMIZER_Text(reason), "Opti_Head", 8, 34, C.muted)
            draw.RoundedBox(10, w - 48, h / 2 - 10, 40, 20, C.head)
            draw.RoundedBox(8, w - 46, h / 2 - 8, 16, 16, C.line)
        end
        row:SetCursor("no")
    end
    local function AddClass(class, value)
        if FORBIDDEN[class] then return AddLocked(class) end
        if classes[class] then return end
        local box = Toggle(types, class, value, Risky(class) and OPTIMIZER_Text("sensitive"))
        classes[class] = box
        if table.HasValue(CLASSES, class) then return end
        box.DoRightClick = function(s)
            classes[class] = nil
            types:SetTall(types:GetTall() - s:GetTall())
            s:Remove()
        end
    end
    for _, class in ipairs(CLASSES) do AddClass(class, CFG.Classes[class]) end
    for class, value in SortedPairs(CFG.Classes) do AddClass(class, value) end
    for _, class in ipairs(LOCKED) do AddLocked(class) end

    if LocalPlayer():IsSuperAdmin() then
        local adder = Card(pages[1], OPTIMIZER_Text("addtype"))
        local message, messageColor = "", C.muted
        local entry

        local function Submit()
            local class = string.lower(string.Trim(entry:GetValue()))
            if not ValidClass(class) and not FORBIDDEN[class] then
                message, messageColor = OPTIMIZER_Text("invalid"), Color(230, 70, 70)
            elseif classes[class] or locked[class] then
                message, messageColor = OPTIMIZER_Text("exists"), Color(240, 160, 40)
            else
                AddClass(class, true)
                entry:SetText("")
                message, messageColor = OPTIMIZER_Text("added") .. " : " .. class, C.accent
            end
        end

        local field = adder:Row("DPanel", 46)
        field.Paint = function(_, w, h)
            draw.RoundedBox(8, 4, 3, w - 8, h - 6, entry:HasFocus() and C.accent or C.line)
            draw.RoundedBox(7, 6, 5, w - 12, h - 10, C.head)
        end
        entry = field:Add("DTextEntry")
        entry:Dock(FILL)
        entry:DockMargin(12, 8, 12, 8)
        entry:SetFont("Opti_Text")
        entry.Paint = function(s, w, h)
            if s:GetValue() == "" then Text("sammyservers_textscreen", "Opti_Text", 3, h / 2, C.line) end
            s:DrawTextEntryText(C.text, C.accent, C.text)
        end
        entry.OnEnter = Submit

        local buttons = adder:Row("DPanel", 42)
        buttons.Paint = nil
        local aim = Button(buttons, OPTIMIZER_Text("aim"), false, function()
            local target = LocalPlayer():GetEyeTrace().Entity
            if not IsValid(target) then
                message, messageColor = OPTIMIZER_Text("invalid"), Color(230, 70, 70)
                return
            end
            entry:SetText(target:GetClass())
            message = ""
        end)
        aim:Dock(LEFT)
        aim:SetWide(220)
        aim:DockMargin(4, 4, 4, 4)
        local add = Button(buttons, "+ " .. OPTIMIZER_Text("add"), true, Submit)
        add:Dock(FILL)
        add:DockMargin(4, 4, 4, 4)

        local status = adder:Row("DPanel", 24)
        status.Paint = function(_, w, h) Text(message, "Opti_Head", 8, h / 2, messageColor) end
    end

    local function Action(card, key, name)
        local row = card:Row("DPanel", 42)
        row.Paint = nil
        local button = Button(row, OPTIMIZER_Text(key), true, function()
            net.Start("optimizer_action")
            net.WriteString(name)
            net.SendToServer()
        end)
        button:Dock(FILL)
        button:DockMargin(4, 6, 4, 2)
    end

    local function Wrapped(card, text, value)
        local label = card:Row("DLabel", 40)
        label:DockMargin(8, 0, 8, 0)
        label:SetFont("Opti_Text")
        label:SetTextColor(C.text)
        label:SetWrap(true)
        label:SetText(text)
        return Toggle(card, "", value)
    end

    local physgun = Card(pages[2], "Physgun")
    local freezeDrop = Wrapped(physgun, OPTIMIZER_Text("freezedrop"), CFG.FreezeOnDrop)
    local noCollide = Wrapped(physgun, OPTIMIZER_Text("nocollide"), CFG.NoCollideHeld)

    local freeze = Card(pages[2], OPTIMIZER_Text("freezenow"))
    local autoFreeze = Wrapped(freeze, OPTIMIZER_Text("autofreeze"), CFG.AutoFreeze)
    local freezeTime = Slider(freeze, OPTIMIZER_Text("interval"), 10, 600, 0, CFG.FreezeTime or 30)
    Action(freeze, "freezenow", "freeze")

    local clean = Card(pages[2], OPTIMIZER_Text("cleannow"))
    local autoClean = Wrapped(clean, OPTIMIZER_Text("autoclean"), CFG.AutoClean)
    local cleanTime = Slider(clean, OPTIMIZER_Text("interval"), 10, 600, 0, CFG.CleanTime or 10)
    Action(clean, "cleannow", "clean")

    local reset = Button(footer, OPTIMIZER_Text("reset"), false, function()
        net.Start("optimizer_reset")
        net.SendToServer()
        frame:Remove()
    end)
    reset:Dock(LEFT)
    reset:SetWide(160)

    local apply = Button(footer, OPTIMIZER_Text("save"), true, function()
        local data = {
            Level = math.Round(level.value),
            FadeBand = band.value,
            Gamemode = selected,
            Language = language,
            AutoFreeze = autoFreeze.value,
            FreezeOnDrop = freezeDrop.value,
            NoCollideHeld = noCollide.value,
            AutoClean = autoClean.value,
            FreezeTime = freezeTime.value,
            CleanTime = cleanTime.value,
            Classes = {},
        }
        for key, box in pairs(boxes) do data[key] = box.value end
        for class, box in pairs(classes) do data.Classes[class] = box.value end
        net.Start("optimizer_save")
        net.WriteTable(data)
        net.SendToServer()
        frame:Remove()
    end)
    apply:Dock(FILL)
    apply:DockMargin(10, 0, 0, 0)

    local report = Card(pages[3], OPTIMIZER_Text("diag"))
    local text = report:Row("DLabel", 260)
    text:DockMargin(8, 0, 8, 0)
    text:SetFont("Opti_Text")
    text:SetTextColor(C.text)
    text:SetContentAlignment(7)
    text:SetText("")
    local function Refresh()
        net.Start("optimizer_diag")
        net.SendToServer()
    end
    local row = report:Row("DPanel", 42)
    row.Paint = nil
    local refresh = Button(row, OPTIMIZER_Text("refresh"), true, Refresh)
    refresh:Dock(FILL)
    refresh:DockMargin(4, 6, 4, 2)
    frame.report = text

    local client = frame:Add("DScrollPanel")
    client:Dock(FILL)
    client:DockMargin(14, 70, 6, 10)
    local bar = client:GetVBar()
    bar:SetWide(6)
    bar:SetHideButtons(true)
    bar.Paint = nil
    bar.btnGrip.Paint = function(_, w, h) draw.RoundedBox(3, 0, 0, w, h, C.line) end

    local graphics = Card(client, OPTIMIZER_Text("client"))
    local tweaks = {}
    for _, name in ipairs({ "shadows", "sky", "postfx", "details", "debris" }) do
        tweaks[name] = Toggle(graphics, OPTIMIZER_Text(name), OPTIMIZER_CLIENT.Get(name))
    end

    local textures = graphics:Row("DPanel", 46)
    textures.Paint = function(_, w, h)
        Text(OPTIMIZER_Text("textures"), "Opti_Text", 8, 15, C.muted)
        Text(OPTIMIZER_Text("blocked"), "Opti_Head", 8, 34, C.muted)
        draw.RoundedBox(10, w - 48, h / 2 - 10, 40, 20, C.head)
        draw.RoundedBox(8, w - 46, h / 2 - 8, 16, 16, C.line)
    end
    textures:SetCursor("no")

    local distances = Card(client, OPTIMIZER_Text("distances"))
    local names, screens = OPTIMIZER_CLIENT.Distances()
    local nameSlider = Slider(distances, OPTIMIZER_Text("namedist"), 200, 10000, 0, names)
    local screenSlider = Slider(distances, OPTIMIZER_Text("screendist"), 200, 10000, 0, screens)

    local multi = Card(client, "Multicore")
    local risk = OPTIMIZER_CLIENT.Risk()
    tweaks.multicore = Wrapped(multi, OPTIMIZER_Text("mcwarn"), OPTIMIZER_CLIENT.Get("multicore"))
    local level = multi:Row("DLabel", 28)
    level:DockMargin(8, 0, 8, 0)
    level:SetFont("Opti_Head")
    level:SetTextColor(risk == "low" and C.accent or (risk == "medium" and Color(240, 160, 40) or Color(230, 70, 70)))
    level:SetText(OPTIMIZER_Text("risk") .. " : " .. OPTIMIZER_Text(risk))

    local holder = client:Add("DPanel")
    holder:Dock(TOP)
    holder:DockMargin(0, 0, 8, 10)
    holder:SetTall(40)
    holder.Paint = nil
    local save = Button(holder, OPTIMIZER_Text("apply"), true, function()
        local values = {}
        for name, box in pairs(tweaks) do values[name] = box.value end
        OPTIMIZER_CLIENT.Set(values, nameSlider.value, screenSlider.value)
    end)
    save:Dock(FILL)

    local function Mode(mode)
        local isAdmin = mode == "admin"
        client:SetVisible(not isAdmin)
        tabs:SetVisible(isAdmin)
        footer:SetVisible(isAdmin)
        for i, page in ipairs(pages) do page:SetVisible(isAdmin and i == active) end
        frame:InvalidateLayout(true)
        if isAdmin then Refresh() end
    end

    if admin then
        for i, mode in ipairs({ "client", "admin" }) do
            local button = Button(frame, mode == "client" and "Client" or "Admin", false, function() Mode(mode) end)
            button:SetPos(520 - 236 + (i - 1) * 92, 13)
            button:SetSize(86, 30)
        end
    end
    Mode(admin and "admin" or "client")
end

net.Receive("optimizer_diag", function()
    local data = net.ReadTable()
    if not (IsValid(frame) and IsValid(frame.report)) then return end
    local lines = {}
    for _, key in ipairs({ "tick", "entities", "physics", "players", "ping", "fps" }) do
        lines[#lines + 1] = OPTIMIZER_Text("d_" .. key) .. " : " .. tostring(data[key])
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = OPTIMIZER_Text("d_top")
    for _, entry in ipairs(data.top) do lines[#lines + 1] = entry[1] .. " : " .. entry[2] end
    frame.report:SetText(table.concat(lines, "\n"))
end)

concommand.Add(OPTIMIZER_CONFIG.MenuCommand or "ns_menuoptimizer", OpenMenu)
