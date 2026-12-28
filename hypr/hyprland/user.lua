-- Yours: an update never touches this file, and it is read last, so what is in here wins.
-- Hyprland reads it again when it is saved, and says so on the screen if something is wrong.

-- A new keybind:
-- hl.bind("SUPER + F9", hl.dsp.exec_cmd("kitty -1 ncdu"))

-- One that is already there, doing something else (without the unbind it would do both):
-- hl.unbind("SUPER + O")
-- hl.bind("SUPER + O", hl.dsp.exec_cmd("mpv --player-operation-mode=pseudo-gui"))

-- A window that opens floating:
-- hl.window_rule({ match = { class = "nwg-look" }, float = true })

-- Any option of general.lua:
-- hl.config({ general = { gaps_in = 4 } })
