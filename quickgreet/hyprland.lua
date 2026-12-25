-- The greeter's compositor: no binds, so the only ways out are signing in or powering off.
-- The keyboard layout comes from the file qsbar saves next to quickgreet.json, or else from greetd's
-- command line, written by install.sh. The file belongs to the user and this runs as the greeter, so
-- it is read as two plain values and never executed.
local layout = os.getenv("QUICKGREET_KB_LAYOUT") or "us"
local variant = os.getenv("QUICKGREET_KB_VARIANT") or ""

local file = io.open((os.getenv("QUICKGREET_DIR") or "/var/lib/quickgreet") .. "/keyboard", "r")
if file then
    local saved_layout, saved_variant = (file:read(256) or ""):match("^layout=([%w_,-]+)\nvariant=([%w_,-]*)\n$")
    file:close()
    if saved_layout then
        layout, variant = saved_layout, saved_variant
    end
end

hl.config({
    input = {
        kb_layout = layout,
        kb_variant = variant,
    },
    animations = { enabled = false },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        disable_watchdog_warning = true,
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("/usr/share/quickgreet/quickgreet; hyprctl dispatch 'hl.dsp.exit()'")
end)
