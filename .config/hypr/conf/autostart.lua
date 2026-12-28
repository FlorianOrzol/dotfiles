-- ==============================================================================
-- @meta_name        : conf/autostart.lua
-- @meta_author      : Florian Orzol
-- @meta_version     : 1.4.0
-- @meta_date        : 2026-12-28
--
-- @desc_short       : Everything that has to happen once the session is up.
-- @desc_detailed    : Replaces the exec-once lines of the previous
-- @desc_detailed    : hyprland.conf. The virtual-desktop engine is initialised
-- @desc_detailed    : here instead of by an external script.
--
-- @req_modules      : vd
-- @notes            : The wallpapers need the package swaybg, the
-- @notes            : other desktop elements quickshell.
-- ==============================================================================

local vd = require("vd")

-- ==============================================================================
-- --- User Configuration ---
-- ==============================================================================

-- Working directory and command of the Claude Code session started at login.
local PATH_CLAUDE_PROJECT = "/home/florian/Dokumente/manuals"
local CMD_CLAUDE          = "/home/florian/.local/bin/claude --remote-control manuals"

-- Desktop decoration, stored next to this configuration.
local PATH_DESKTOP    = os.getenv("HOME") .. "/.config/hypr/desktop"
local PATH_WALLPAPERS = PATH_DESKTOP .. "/wallpapers"

-- Wallpaper of each output.
local WALLPAPERS = {
    { name_output = "DP-1",     filename = "weltraum-lila-3840x1600.jpg" },     -- ultrawide
    { name_output = "HDMI-A-1", filename = "weltraum-orange-1920x1080.jpg" },   -- top left
    { name_output = "HDMI-A-2", filename = "weltraum-gruen-1920x1080.jpg" },    -- top center
    { name_output = "DP-2",     filename = "weltraum-hellblau-1920x1080.jpg" }, -- top right
}

-- ==============================================================================
-- --- Startup Hook ---
-- ==============================================================================

hl.on("hyprland.start", function()
    -- Build the first virtual desktop before anything can open a window.
    vd.setup()

    -- One swaybg process serves all outputs, so collect its arguments first.
    local cmd_wallpaper = "swaybg"

    -- Append output, image and scaling mode (cover the whole output) per entry.
    for _, wallpaper in ipairs(WALLPAPERS) do
        cmd_wallpaper = cmd_wallpaper .. " -o " .. wallpaper.name_output
            .. " -i '" .. PATH_WALLPAPERS .. "/" .. wallpaper.filename .. "' -m fill"
    end

    -- Draw the wallpapers.
    hl.exec_cmd(cmd_wallpaper)

    -- Start the desktop elements (UFO, volume popup) in one process.
    hl.exec_cmd("quickshell -p '" .. PATH_DESKTOP .. "'")

    -- Claude Code in the manuals directory, reachable via remote control.
	-- hl.exec_cmd("kitty --directory " .. PATH_CLAUDE_PROJECT .. " " .. CMD_CLAUDE)
end)
