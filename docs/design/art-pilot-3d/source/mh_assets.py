"""ART2 3D pilot: the CC0 MakeHuman assets, fetched by URL and checked by SHA-256.

The assets are not stored in Git. `fetch(cache)` downloads them once into a cache
directory outside the repository and refuses any file whose hash differs from the
pinned value below. Licence and provenance: docs/design/art-pilot-3d/LICENSES.md.

Only standard-library Python and numpy are used here, so the loaders also run
outside Blender.
"""

from __future__ import annotations

import hashlib
import json
import os
import pathlib
import urllib.request

import numpy as np

BASE_URL = "https://raw.githubusercontent.com/makehumancommunity/makehuman/master/"

# name -> (path in the MakeHuman repository, sha256)
ASSETS = {
    "LICENSE.md": ("LICENSE.md", "edd99571ca62698f78c943fd4fffb159a413c315fa0d4819d3cec5cadaf8b4f1"),
    "LICENSE.ASSETS.md": ("LICENSE.ASSETS.md", "f6089cba01cb570a24712b41ab8a586ccd3cc5ef53dc266ca50b95c288956d2c"),
    "base.obj": ("makehuman/data/3dobjs/base.obj", "8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c"),
    "default.mhskel": ("makehuman/data/rigs/default.mhskel", "99f179bce0aa850b45d4191a1d0d234c5851f881c057439470ded3bddf729a24"),
    "default_weights.mhw": ("makehuman/data/rigs/default_weights.mhw", "0f3641d651ae3d00ad6b4ccee43142edb109d3bd909d27d9e4139ef1beed8625"),
}
_T = "makehuman/data/targets/macrodetails/"
for _name, _sha in {
    "african-female-young": "92d61eeb3c164b421fd5a7c3537ee45e7e1a51de4d49bf312e19c3df2be1d8fc",
    "asian-female-young": "095fe79694fa19e1fe98d93009ec116199bd524e081c640351a10eccf2cca1eb",
    "caucasian-female-young": "118379f6e8ba9266247fdb8788a20e1df40a239f97ced0b9905bcbcc74f6e820",
    "african-male-young": "894abc1fbb3d28543a51fef16f89d5d4bdf9aa2e1534413339811a3d47818b7d",
    "asian-male-young": "ed2e8c191cb6b87b4a2d97c80486acb2604fa549316c7aa2a738a5d5a14334dc",
    "caucasian-male-young": "70e228ba7164737dae664454394536fc5935fa48d333c1a97d77e2dc6eacc5f5",
    "universal-female-young-maxmuscle-averageweight": "2e56b09b44a8497b927585447fdaac5ea7293521d1f3a3df1059495873c53f4e",
    "universal-female-young-averagemuscle-minweight": "e53a4afc87ac2703460a59e8290b1111478aeee5c02ece6735328c1f8c62eb63",
    "universal-male-young-maxmuscle-averageweight": "c171ff9cc95e96273beb3e3b1969a01988c2d4982ebc6fe04bf81cf72ee3b295",
    "universal-male-young-averagemuscle-minweight": "fac0d53b7051f4d1f06230d0b419e916eb5bae5ce67c031a9998fdde05229755",
}.items():
    ASSETS[_name + ".target"] = (_T + _name + ".target", _sha)


def default_cache() -> pathlib.Path:
    return pathlib.Path(os.environ.get("AZM_MH_CACHE", pathlib.Path.home() / ".cache/azm-art2/makehuman"))


def _sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fetch(cache: pathlib.Path | None = None) -> pathlib.Path:
    """Download every asset once and verify its hash. Returns the cache directory."""
    cache = cache or default_cache()
    cache.mkdir(parents=True, exist_ok=True)
    for name, (rel, sha) in ASSETS.items():
        path = cache / name
        if not path.exists():
            with urllib.request.urlopen(BASE_URL + rel, timeout=60) as resp:
                path.write_bytes(resp.read())
        got = _sha256(path)
        if got != sha:
            raise SystemExit(f"{name}: sha256 {got} does not match the pinned {sha}")
    return cache


def load_obj(path: pathlib.Path):
    """Returns (verts[N,3] in OBJ units, faces as vertex-index lists, face group names)."""
    verts, faces, groups = [], [], []
    group = None
    for line in path.read_text().splitlines():
        if line.startswith("v "):
            verts.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("g "):
            group = line[2:].strip()
        elif line.startswith("f "):
            faces.append([int(tok.split("/")[0]) - 1 for tok in line.split()[1:]])
            groups.append(group)
    return np.array(verts), faces, groups


def load_target(path: pathlib.Path, nverts: int) -> np.ndarray:
    delta = np.zeros((nverts, 3))
    for line in path.read_text().splitlines():
        if not line or line.startswith("#"):
            continue
        idx, dx, dy, dz = line.split()
        delta[int(idx)] = (float(dx), float(dy), float(dz))
    return delta


def load_skeleton(path: pathlib.Path) -> dict:
    return json.loads(path.read_text())


def load_weights(path: pathlib.Path) -> dict[str, list[tuple[int, float]]]:
    data = json.loads(path.read_text())
    return {bone: [(int(i), float(w)) for i, w in pairs] for bone, pairs in data["weights"].items()}


if __name__ == "__main__":
    print(fetch())
