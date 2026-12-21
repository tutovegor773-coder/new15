#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

{
  echo 'import Foundation'
  sed -n '/^private enum ChessColor/,/^\/\/ MARK: - Звук/p' "$ROOT/App/Chess.swift" | sed '$d'
  cat <<'SWIFT'
private func perft(_ position: ChessPosition, _ depth: Int) -> Int {
    if depth == 0 { return 1 }
    return position.legalMoves().reduce(0) { total, move in
        total + perft(position.applying(move), depth - 1)
    }
}

let expected = [20, 400, 8_902, 197_281]
for depth in 1...4 {
    let actual = perft(.initial, depth)
    precondition(actual == expected[depth - 1], "perft mismatch at depth \(depth): \(actual)")
    print("perft depth \(depth): \(actual) OK")
}

for level in 1...10 {
    guard let move = ChessEngine.bestMove(in: .initial, level: level),
          ChessPosition.initial.legalMoves().contains(move) else {
        fatalError("Chess bot returned an invalid move at level \(level)")
    }
}
print("bot levels 1...10: legal moves OK")

private func playUCI(_ uci: String, from position: ChessPosition) -> ChessPosition {
    let chars = Array(uci)
    precondition(chars.count == 4, "Invalid UCI test move: \(uci)")
    let from = (8 - Int(String(chars[1]))!) * 8 + Int(chars[0].asciiValue! - Character("a").asciiValue!)
    let to = (8 - Int(String(chars[3]))!) * 8 + Int(chars[2].asciiValue! - Character("a").asciiValue!)
    guard let move = position.legalMoves().first(where: { $0.from == from && $0.to == to }) else {
        fatalError("Illegal test move: \(uci)")
    }
    return position.applying(move)
}
private var matePosition = ChessPosition.initial
for move in ["e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7"] {
    matePosition = playUCI(move, from: matePosition)
}
precondition(matePosition.legalMoves().isEmpty && matePosition.inCheck(matePosition.turn), "Checkmate state was not detected")
print("checkmate state detection: OK")

private func testFENAndForcedMate() {
    let initialFEN = ChessPosition.initial.fenString
    guard let restoredInitial = ChessPosition(fenString: initialFEN) else {
        fatalError("Initial FEN could not be decoded")
    }
    precondition(restoredInitial.fenString == initialFEN, "Initial FEN round-trip failed")
    print("FEN initial-position round-trip: OK")
    
    let matePuzzleFEN = "7k/8/5KQ1/8/8/8/8/8 w - - 0 1"
    guard let matePuzzle = ChessPosition(fenString: matePuzzleFEN),
          let mateLine = ChessEngine.forcedMateLine(in: matePuzzle, attackerMoves: 1) else {
        fatalError("Mate-in-one solver failed to find a forced mate")
    }
    let solvedMate = mateLine.reduce(matePuzzle) { $0.applying($1) }
    precondition(solvedMate.legalMoves().isEmpty && solvedMate.inCheck(solvedMate.turn),
                 "Forced-mate solver returned a line that is not checkmate")
    print("forced mate-in-one search: OK")
    
}

testFENAndForcedMate()

var testedPlies = 0
for _ in 0..<120 {
    var position = ChessPosition.initial
    for _ in 0..<180 {
        let moves = position.legalMoves()
        guard let move = moves.randomElement() else { break }
        position = position.applying(move)
        testedPlies += 1
    }
}
print("random-game plies: \(testedPlies) OK")
SWIFT
} > "$TMP/ChessEngineRegression.swift"

swiftc -O "$TMP/ChessEngineRegression.swift" -o "$TMP/chess-engine-regression"
"$TMP/chess-engine-regression"
