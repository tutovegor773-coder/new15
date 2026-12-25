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
    "fixed camera controls": "view.allowsCameraControl = false",
    "infinite space floor": "SCNFloor()",
    "real lighting": "keyLight.castsShadow = true",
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

# The setup screen is intentionally board-free. The large 3D board appears
# only after the user starts a game; validate the setup controls separately.
setup_start = text.index("private var setupContent: some View {")
setup_end = text.index("private func setupPicker", setup_start)
setup_view = text[setup_start:setup_end]
setup_requirements = {
    "board-free setup screen": "Твой следующий ход",
    "compact board theme controls": "Оформление доски",
    "difficulty selector": "Picker(\"Сложность\", selection: $difficulty)",
    "player color selector": "Picker(\"Ваш цвет\", selection: $playerColor)",
    "piece style selector": "Picker(\"Стиль фигур\", selection: $pieceStyle)",
    "music and sound toggles": "Toggle(isOn: $audio.musicEnabled)",
    "start action on the setup screen": "Button(action: startGame)",
}
missing_setup = [label for label, token in setup_requirements.items() if token not in setup_view]
if "Chess3DBoardView(" in setup_view:
    missing_setup.append("setup screen must not render a chessboard preview")
if missing_setup:
    raise SystemExit("Chess setup validation failed: " + ", ".join(missing_setup))
for label in setup_requirements:
    print(f"Chess setup OK: {label}")

# The in-game board must remain fixed; only setupContent is allowed to scroll.
game_start = text.index("private var gameContent: some View {")
board_start = text.index("private var chessBoard: some View {", game_start)
game_view = text[game_start:board_start]
layout_requirements = {
    "fixed in-game viewport": "GeometryReader { proxy in",
    "large height-aware board sizing": "proxy.size.height - 176",
    "compact player clocks below board": "HStack(spacing: 7)",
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
