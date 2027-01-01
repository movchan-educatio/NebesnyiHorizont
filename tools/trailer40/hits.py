"""First frame of the signal-loss static in every *_fpv shot."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

for folder in sorted(Path(sys.argv[1]).glob("*_fpv")):
    static = []
    for index, path in enumerate(sorted(folder.glob("*.jpg"))):
        small = np.asarray(Image.open(path).convert("RGB").resize((96, 54)), np.float32)
        colour = (small.max(-1) - small.min(-1)).mean()
        if colour < 8:
            static.append(index)
    print(folder.name, "static", static[:1], "...", static[-1:], len(static))
