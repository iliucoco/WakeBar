from pathlib import Path

stage = Path(defines["stage"])
app = stage / "WakeBar.app"
format = "UDZO"
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/AppIcon.icns")
background = str(stage / "install.png")
window_rect = ((240, 200), (600, 396))
icon_locations = {"WakeBar.app": (148, 209), "Applications": (452, 209)}
icon_size = 100
text_size = 14
