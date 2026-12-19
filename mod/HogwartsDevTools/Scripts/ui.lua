-- On-screen UI built at runtime from stock UMG classes: one UserWidget with a
-- CanvasPanel, a panel box in the corner and a pool of label boxes for NPCs.
-- Hogwarts Legacy never calls AHUD::ReceiveDrawHUD, so canvas drawing is out.

local U = require("util")
local cfg = require("config")

local M = {}

local VIS_COLLAPSED, VIS_HIT_TEST_INVISIBLE = 1, 3

local root, tree, canvas
M.generation = 0       -- goes up every time the widget is rebuilt, so other modules rebuild their parts
local panel = nil      -- { border, text, shown }
local labels = {}      -- { border, text, slot, shown, last_text }

local function construct(path, outer)
    local cls = U.class(path)
    if not cls then error("class not found: " .. path) end
    local obj = StaticConstructObject(cls, outer)
    if not U.valid(obj) then error("could not construct " .. path) end
    return obj
end

local function style_text(text, size, color)
    U.try_logged("SetFont", function()
        local f = text.Font
        f.Size = size
        text:SetFont(f)
    end)
    U.try_logged("SetColorAndOpacity", function()
        text:SetColorAndOpacity({ SpecifiedColor = color, ColorUseRule = 0 })
    end)
    U.try(function() text:SetShadowOffset({ X = 1, Y = 1 }) end)
    U.try(function() text:SetShadowColorAndOpacity({ R = 0, G = 0, B = 0, A = 0.9 }) end)
end

local function make_box(text_size, color, bg)
    local border = construct("/Script/UMG.Border", tree)
    local text = construct("/Script/UMG.TextBlock", tree)
    U.try_logged("SetBrushColor", function() border:SetBrushColor(bg) end)
    U.try_logged("SetPadding", function() border:SetPadding({ Left = 6, Top = 3, Right = 6, Bottom = 3 }) end)
    border:SetContent(text)
    style_text(text, text_size, color)
    local slot = canvas:AddChildToCanvas(border)
    U.try_logged("SetAutoSize", function() slot:SetAutoSize(true) end)
    border:SetVisibility(VIS_COLLAPSED)
    return { border = border, text = text, slot = slot, shown = false, last_text = nil }
end

local function build()
    local gi = U.try(function() return require("UEHelpers").GetGameInstance() end)
    if not U.valid(gi) then error("no game instance") end

    root = construct("/Script/UMG.UserWidget", gi)
    tree = construct("/Script/UMG.WidgetTree", root)
    root.WidgetTree = tree
    canvas = construct("/Script/UMG.CanvasPanel", tree)
    tree.RootWidget = canvas

    panel = make_box(cfg.panel.font_size, { R = 0.6, G = 1, B = 0.6, A = 1 }, { R = 0, G = 0, B = 0, A = 0.6 })
    panel.slot:SetPosition({ X = cfg.panel.x, Y = cfg.panel.y })

    labels = {}
    for i = 1, cfg.overlay.max_npcs do
        local l = make_box(cfg.overlay.font_size, { R = 1, G = 1, B = 1, A = 1 }, { R = 0, G = 0, B = 0, A = 0.5 })
        U.try(function() l.slot:SetAlignment({ X = 0.5, Y = 1.0 }) end)
        labels[i] = l
    end

    root:AddToViewport(1000)
    root:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    M.generation = M.generation + 1
    U.log("ui built (%d label boxes)", #labels)
end

-- Builds the widget if it doesn't exist yet (or got removed on a level change).
-- check_viewport: also re-add it if a level change took it off the screen (slow-ish, not per frame).
function M.ensure(check_viewport)
    if U.valid(root) and U.valid(canvas) then
        if check_viewport and U.try(function() return root:IsInViewport() end) == false then
            U.try_logged("re-add to viewport", function() root:AddToViewport(1000) end)
        end
        return true
    end
    local ok, err = pcall(build)
    if not ok then
        U.log("ui build failed: %s", tostring(err))
        root = nil
        return false
    end
    return true
end

local function set_shown(box, shown)
    if box.shown == shown then return end
    box.shown = shown
    box.border:SetVisibility(shown and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
end

local function set_text(box, s)
    if box.last_text == s then return end
    box.last_text = s
    box.text:SetText(FText(s))
end

function M.panel(text)
    if not M.ensure(true) then return end
    if text then
        set_text(panel, text)
        set_shown(panel, true)
    else
        set_shown(panel, false)
    end
end

function M.label_count()
    return #labels
end

-- Show label i at a widget-space position with this text. pos nil hides it.
function M.label(i, pos, text)
    local l = labels[i]
    if not l then return end
    if not pos then set_shown(l, false) return end
    if text then set_text(l, text) end
    l.slot:SetPosition(pos)
    set_shown(l, true)
end

function M.hide_labels()
    for i = 1, #labels do
        if labels[i].shown then set_shown(labels[i], false) end
    end
end

-- For other modules: a text box that starts hidden. Returns the same table as the labels.
function M.make_box(text_size, color, bg)
    if not M.ensure(false) then return nil end
    return make_box(text_size, color, bg)
end

function M.show_box(box, shown) set_shown(box, shown) end
function M.box_text(box, s) set_text(box, s) end

-- A one line text input. Returns { border, input, slot }.
function M.make_input(width)
    if not M.ensure(false) then return nil end
    local border = construct("/Script/UMG.Border", tree)
    local input = construct("/Script/UMG.EditableTextBox", tree)
    U.try(function() border:SetBrushColor({ R = 0, G = 0, B = 0, A = 0.85 }) end)
    U.try(function() border:SetPadding({ Left = 4, Top = 2, Right = 4, Bottom = 2 }) end)
    border:SetContent(input)
    local slot = canvas:AddChildToCanvas(border)
    U.try(function() slot:SetAutoSize(false) end)
    U.try(function() slot:SetSize({ X = width, Y = 34 }) end)
    border:SetVisibility(VIS_COLLAPSED)
    return { border = border, input = input, slot = slot }
end

-- While something needs the keyboard (the console), children must be able to take focus.
function M.set_interactive(on)
    if not U.valid(root) then return end
    U.try(function() root:SetVisibility(on and 4 or VIS_HIT_TEST_INVISIBLE) end)
end

function M.alive()
    return U.valid(root)
end

return M
