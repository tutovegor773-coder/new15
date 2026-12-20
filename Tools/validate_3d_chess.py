#!/usr/bin/env python3
"""Guardrails ensuring the chess view uses real SceneKit geometry, not glyphs."""
from pathlib import Path

source = Path(__file__).resolve().parents[1] / "App" / "Chess.swift"
text = source.read_text(encoding="utf-8")
required = {
    "SceneKit import": "import SceneKit",
    "3D board renderer": "Chess3DBoardView: UIViewRepresentable",
    "custom vertex mesh": "SCNGeometrySource(vertices: vertices)",
    "mesh normals": "SCNGeometrySource(normals: normals)",
    "triangle mesh faces": "SCNGeometryElement(indices: indices, primitiveType: .triangles)",
    "revolved 3D piece bodies": "latheGeometry(profile:",
    "extruded horse head": "SCNShape(path: path, extrusionDepth:",
    "3D camera": "SCNCamera()",
    "real lighting": "keyLight.castsShadow = true",
    "interactive orbit camera": "view.allowsCameraControl = true",
    "60 FPS target": "view.preferredFramesPerSecond = 60",
    "idle rendering pause": "view.isPlaying = false",
}
missing = [label for label, token in required.items() if token not in text]
for label in required:
    if label not in missing:
        print(f"3D chess OK: {label}")
if "ChessPieceSilhouette" in text or "ChessPieceView" in text:
    missing.append("legacy 2D chess-piece renderer still present")
if missing:
    raise SystemExit("3D chess validation failed: " + ", ".join(missing))

# The in-game board must remain fixed; only setupContent is allowed to scroll.
game_start = text.index("private var gameContent: some View {")
board_start = text.index("private var chessBoard: some View {", game_start)
game_view = text[game_start:board_start]
layout_requirements = {
    "fixed in-game viewport": "GeometryReader { proxy in",
    "height-aware board sizing": "proxy.size.height - reservedHeight",
    "reserved space for clocks, status and controls": "? 330 : 280",
    "explicit square board frame": ".frame(width: boardSide, height: boardSide)",
    "clipped fixed layout": ".clipped()",
}
missing_layout = [label for label, token in layout_requirements.items() if token not in game_view]
if "ScrollView" in game_view:
    missing_layout.append("gameContent must not contain a ScrollView")
if missing_layout:
    raise SystemExit("Fixed board layout validation failed: " + ", ".join(missing_layout))
for label in layout_requirements:
    print(f"Chess layout OK: {label}")

print("3D chess validation: OK")
