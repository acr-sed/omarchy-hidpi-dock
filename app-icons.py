"""Index installed application artwork, excluding action icons with the same name."""
import json
import os
from pathlib import Path

home = Path.home()
user_data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
roots = [user_data, *(Path(p) for p in data_dirs.split(":") if p),
         user_data / "flatpak/exports/share", Path("/var/lib/flatpak/exports/share")]
icons = {}


def index_folder(folder):
    if folder.is_dir():
        for path in sorted(folder.iterdir()):
            if path.suffix.lower() in {".svg", ".png", ".xpm", ".svgz"} and path.is_file():
                icons.setdefault(path.stem, str(path))


def size_priority(folder):
    size = folder.parent.name
    if size == "scalable":
        return 0
    width = size.partition("x")[0]
    return 1 + abs(int(width) - 256) if width.isdecimal() else 1000


for root in dict.fromkeys(roots):
    for folder in sorted((root / "icons/hicolor").glob("*/apps"), key=size_priority):
        index_folder(folder)
    index_folder(root / "pixmaps")
print(json.dumps(icons))
