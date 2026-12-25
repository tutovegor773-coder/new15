import SwiftUI
import Charts
import AVFoundation
import AudioToolbox
import UIKit
import SceneKit

// MARK: - Шахматная модель

private enum ChessColor: Int, Hashable, Sendable {
    case white = 1
    case black = -1
    var opposite: ChessColor { self == .white ? .black : .white }
}

private enum ChessKind: String, Hashable, Sendable {
    case king, queen, rook, bishop, knight, pawn
    var value: Int {
        switch self {
        case .king: 20_000
        case .queen: 900
        case .rook: 500
        case .bishop: 330
        case .knight: 320
        case .pawn: 100
        }
    }
}

private struct ChessPiece: Equatable, Sendable {
    var id: UUID = UUID()
    var kind: ChessKind
    var color: ChessColor

    var symbol: String {
        switch (color, kind) {
        case (.white,.king): "♔"
        case (.white,.queen): "♕"
        case (.white,.rook): "♖"
        case (.white,.bishop): "♗"
        case (.white,.knight): "♘"
        case (.white,.pawn): "♙"
        case (.black,.king): "♚"
        case (.black,.queen): "♛"
        case (.black,.rook): "♜"
        case (.black,.bishop): "♝"
        case (.black,.knight): "♞"
        case (.black,.pawn): "♟︎"
        }
    }
}

private struct ChessMove: Equatable, Hashable, Sendable {
    var from: Int
    var to: Int
    var promotion: ChessKind? = nil
    var enPassant = false
    var castle = false
}

private struct ChessPosition: Equatable, Sendable {
    var board: [ChessPiece?]
    var turn: ChessColor = .white
    var wk = true, wq = true, bk = true, bq = true
    var enPassant: Int? = nil
    var halfmove = 0
    var fullmove = 1

    static let initial: ChessPosition = {
        var board = Array<ChessPiece?>(repeating: nil, count: 64)
        let back: [ChessKind] = [.rook,.knight,.bishop,.queen,.king,.bishop,.knight,.rook]
        for file in 0..<8 {
            board[file] = ChessPiece(kind: back[file], color: .black)
            board[8 + file] = ChessPiece(kind: .pawn, color: .black)
            board[48 + file] = ChessPiece(kind: .pawn, color: .white)
            board[56 + file] = ChessPiece(kind: back[file], color: .white)
        }
        return ChessPosition(board: board)
    }()

    func piece(at index: Int) -> ChessPiece? {
        (0..<64).contains(index) ? board[index] : nil
    }

    func kingSquare(_ color: ChessColor) -> Int? {
        board.firstIndex(where: { $0?.kind == .king && $0?.color == color })
    }

    func isAttacked(_ target: Int, by color: ChessColor) -> Bool {
        let targetRow = target / 8, targetFile = target % 8
        for from in 0..<64 {
            guard let piece = board[from], piece.color == color else { continue }
            let row = from / 8, file = from % 8
            let dr = targetRow - row, df = targetFile - file
            switch piece.kind {
            case .pawn:
                let step = color == .white ? -1 : 1
                if dr == step && abs(df) == 1 { return true }
            case .knight:
                if (abs(dr) == 2 && abs(df) == 1) || (abs(dr) == 1 && abs(df) == 2) { return true }
            case .king:
                if max(abs(dr), abs(df)) == 1 { return true }
            case .bishop, .rook, .queen:
                let diagonal = abs(dr) == abs(df) && dr != 0
                let straight = (dr == 0) != (df == 0)
                // Ферзь атакует только по прямой или диагонали. Раньше для ферзя
                // условие было без проверки геометрии: при невыравненной цели
                // цикл продолжался за пределами доски и приводил к падению приложения.
                let allowed = (piece.kind == .queen && (diagonal || straight))
                    || (piece.kind == .bishop && diagonal)
                    || (piece.kind == .rook && straight)
                guard allowed else { continue }
                let stepRow = dr == 0 ? 0 : (dr > 0 ? 1 : -1)
                let stepFile = df == 0 ? 0 : (df > 0 ? 1 : -1)
                var r = row + stepRow, f = file + stepFile
                var clear = true
                while r != targetRow || f != targetFile {
                    // Защитная проверка не даёт ошибке направления когда-либо
                    // превратиться в обращение к индексу вне массива доски.
                    guard (0..<8).contains(r), (0..<8).contains(f) else {
                        clear = false
                        break
                    }
                    if board[r * 8 + f] != nil { clear = false; break }
                    r += stepRow
                    f += stepFile
                }
                if clear { return true }
            }
        }
        return false
    }

    func inCheck(_ color: ChessColor) -> Bool {
        guard let king = kingSquare(color) else { return true }
        return isAttacked(king, by: color.opposite)
    }

    func pseudoMoves() -> [ChessMove] {
        var result: [ChessMove] = []
        func add(_ from: Int, _ to: Int, promotion: ChessKind? = nil, ep: Bool = false, castle: Bool = false) {
            guard (0..<64).contains(to), board[to]?.color != turn, board[to]?.kind != .king else { return }
            result.append(ChessMove(from: from, to: to, promotion: promotion, enPassant: ep, castle: castle))
        }

        for from in 0..<64 {
            guard let piece = board[from], piece.color == turn else { continue }
            let row = from / 8, file = from % 8
            switch piece.kind {
            case .pawn:
                let step = turn == .white ? -1 : 1
                let start = turn == .white ? 6 : 1
                let last = turn == .white ? 0 : 7
                let nextRow = row + step
                if (0..<8).contains(nextRow), board[nextRow * 8 + file] == nil {
                    if nextRow == last {
                        for promotion in [ChessKind.queen,.rook,.bishop,.knight] { add(from, nextRow * 8 + file, promotion: promotion) }
                    } else {
                        add(from, nextRow * 8 + file)
                        let doubleRow = nextRow + step
                        if row == start, board[doubleRow * 8 + file] == nil { add(from, doubleRow * 8 + file) }
                    }
                }
                for deltaFile in [-1, 1] {
                    let nextFile = file + deltaFile, nextRank = row + step
                    guard (0..<8).contains(nextFile), (0..<8).contains(nextRank) else { continue }
                    let to = nextRank * 8 + nextFile
                    if board[to]?.color == turn.opposite {
                        if nextRank == last {
                            for promotion in [ChessKind.queen,.rook,.bishop,.knight] { add(from, to, promotion: promotion) }
                        } else { add(from, to) }
                    } else if enPassant == to, board[to] == nil {
                        let capturedPawnSquare = to + (turn == .white ? 8 : -8)
                        if board[capturedPawnSquare]?.kind == .pawn && board[capturedPawnSquare]?.color == turn.opposite {
                            add(from, to, ep: true)
                        }
                    }
                }
            case .knight:
                for (dr, df) in [(2,1),(2,-1),(-2,1),(-2,-1),(1,2),(1,-2),(-1,2),(-1,-2)] {
                    let r = row + dr, f = file + df
                    if (0..<8).contains(r), (0..<8).contains(f) { add(from, r * 8 + f) }
                }
            case .king:
                for dr in -1...1 {
                    for df in -1...1 where dr != 0 || df != 0 {
                        let r = row + dr, f = file + df
                        if (0..<8).contains(r), (0..<8).contains(f) { add(from, r * 8 + f) }
                    }
                }
                let home = turn == .white ? 60 : 4
                let rights = turn == .white ? (wk, wq) : (bk, bq)
                let rookAtKingSide = board[home + 3]?.kind == .rook && board[home + 3]?.color == turn
                let rookAtQueenSide = board[home - 4]?.kind == .rook && board[home - 4]?.color == turn
                if from == home && !inCheck(turn) {
                    if rights.0 && rookAtKingSide && board[home + 1] == nil && board[home + 2] == nil
                        && !isAttacked(home + 1, by: turn.opposite) && !isAttacked(home + 2, by: turn.opposite) {
                        add(from, home + 2, castle: true)
                    }
                    if rights.1 && rookAtQueenSide && board[home - 1] == nil && board[home - 2] == nil && board[home - 3] == nil
                        && !isAttacked(home - 1, by: turn.opposite) && !isAttacked(home - 2, by: turn.opposite) {
                        add(from, home - 2, castle: true)
                    }
                }
            case .bishop, .rook, .queen:
                var directions: [(Int, Int)] = []
                if piece.kind != .rook { directions += [(1,1),(1,-1),(-1,1),(-1,-1)] }
                if piece.kind != .bishop { directions += [(1,0),(-1,0),(0,1),(0,-1)] }
                for (dr, df) in directions {
                    var r = row + dr, f = file + df
                    while (0..<8).contains(r), (0..<8).contains(f) {
                        let to = r * 8 + f
                        if board[to]?.color == turn { break }
                        add(from, to)
                        if board[to] != nil { break }
                        r += dr; f += df
                    }
                }
            }
        }
        return result
    }

    func legalMoves() -> [ChessMove] {
        pseudoMoves().filter { !applying($0).inCheck(turn) }
    }

    func applying(_ move: ChessMove) -> ChessPosition {
        var next = self
        let moving = board[move.from]
        let captured = board[move.to]
        next.board[move.from] = nil

        if move.enPassant {
            next.board[move.to + (turn == .white ? 8 : -8)] = nil
        }
        if move.castle {
            let rookFrom = move.to > move.from ? move.from + 3 : move.from - 4
            let rookTo = move.to > move.from ? move.from + 1 : move.from - 1
            next.board[rookTo] = next.board[rookFrom]
            next.board[rookFrom] = nil
        }
        if let moving {
            next.board[move.to] = ChessPiece(id: moving.id, kind: move.promotion ?? moving.kind, color: moving.color)
        }

        if moving?.kind == .king {
            if turn == .white { next.wk = false; next.wq = false }
            else { next.bk = false; next.bq = false }
        }
        if move.from == 63 || move.to == 63 { next.wk = false }
        if move.from == 56 || move.to == 56 { next.wq = false }
        if move.from == 7 || move.to == 7 { next.bk = false }
        if move.from == 0 || move.to == 0 { next.bq = false }

        next.enPassant = moving?.kind == .pawn && abs(move.to - move.from) == 16 ? (move.to + move.from) / 2 : nil
        next.halfmove = moving?.kind == .pawn || captured != nil || move.enPassant ? 0 : halfmove + 1
        if turn == .black { next.fullmove += 1 }
        next.turn = turn.opposite
        return next
    }

    func isInsufficientMaterial() -> Bool {
        let pieces = board.compactMap { $0 }.filter { $0.kind != .king }
        if pieces.isEmpty { return true }
        if pieces.count == 1 && (pieces[0].kind == .bishop || pieces[0].kind == .knight) { return true }
        if pieces.allSatisfy({ $0.kind == .bishop }) {
            let squareColors = board.enumerated().compactMap { index, piece -> Int? in
                guard let piece, piece.kind == .bishop else { return nil }
                return (index / 8 + index % 8) % 2
            }
            return Set(squareColors).count <= 1
        }
        return false
    }

    /// Ключ позиции для правила троекратного повторения: идентичность фигур,
    /// сторона хода, права рокировки и доступность взятия на проходе.
    /// UUID фигур и счётчики ходов намеренно не участвуют.
    var repetitionKey: String {
        let pieces = board.map { piece -> String in
            guard let piece else { return "." }
            let letter: String
            switch piece.kind {
            case .king: letter = "k"
            case .queen: letter = "q"
            case .rook: letter = "r"
            case .bishop: letter = "b"
            case .knight: letter = "n"
            case .pawn: letter = "p"
            }
            return piece.color == .white ? letter.uppercased() : letter
        }.joined()
        let rights = [wk ? "K" : "", wq ? "Q" : "", bk ? "k" : "", bq ? "q" : ""].joined()
        // По правилам повторения поле en-passant учитывается только тогда,
        // когда взятие на проходе действительно доступно легальным ходом.
        let legalEnPassant = enPassant != nil && legalMoves().contains(where: \.enPassant) ? enPassant : nil
        return pieces + (turn == .white ? " w " : " b ") + (rights.isEmpty ? "-" : rights) + " " + (legalEnPassant.map(String.init) ?? "-")
    }

    func status(using legal: [ChessMove], repetitionCount: Int = 1) -> String {
        if legal.isEmpty {
            return inCheck(turn) ? (turn == .white ? "Мат. Победили чёрные" : "Мат. Победили белые") : "Пат — ничья"
        }
        if repetitionCount >= 3 { return "Ничья: троекратное повторение позиции" }
        if halfmove >= 100 { return "Ничья по правилу 50 ходов" }
        if isInsufficientMaterial() { return "Ничья: недостаточно материала" }
        return inCheck(turn) ? "Шах! Ход \(turn == .white ? "белых" : "чёрных")" : "Ход \(turn == .white ? "белых" : "чёрных")"
    }
}


private extension ChessPosition {
    var fenString: String {
        var ranks: [String] = []
        for row in 0..<8 {
            var rank = ""
            var empty = 0
            for file in 0..<8 {
                guard let piece = board[row * 8 + file] else {
                    empty += 1
                    continue
                }
                if empty > 0 { rank += String(empty); empty = 0 }
                let letter: String
                switch piece.kind {
                case .king: letter = "k"
                case .queen: letter = "q"
                case .rook: letter = "r"
                case .bishop: letter = "b"
                case .knight: letter = "n"
                case .pawn: letter = "p"
                }
                rank += piece.color == .white ? letter.uppercased() : letter
            }
            if empty > 0 { rank += String(empty) }
            ranks.append(rank)
        }
        let rights = [wk ? "K" : "", wq ? "Q" : "", bk ? "k" : "", bq ? "q" : ""].joined()
        let ep: String
        if let enPassant {
            ep = chessSquareName(enPassant)
        } else {
            ep = "-"
        }
        return "\(ranks.joined(separator: "/")) \(turn == .white ? "w" : "b") \(rights.isEmpty ? "-" : rights) \(ep) \(halfmove) \(fullmove)"
    }

    init?(fenString: String) {
        let parts = fenString.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 4 else { return nil }
        let ranks = parts[0].split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 8 else { return nil }
        var board: [ChessPiece?] = []
        board.reserveCapacity(64)
        for rank in ranks {
            for char in rank {
                if let empty = char.wholeNumberValue {
                    guard (1...8).contains(empty) else { return nil }
                    board.append(contentsOf: repeatElement(nil, count: empty))
                } else {
                    let kind: ChessKind
                    switch String(char).lowercased() {
                    case "k": kind = .king
                    case "q": kind = .queen
                    case "r": kind = .rook
                    case "b": kind = .bishop
                    case "n": kind = .knight
                    case "p": kind = .pawn
                    default: return nil
                    }
                    board.append(ChessPiece(kind: kind, color: char.isUppercase ? .white : .black))
                }
            }
        }
        guard board.count == 64 else { return nil }
        let rights = String(parts[2])
        let ep: Int?
        if parts[3] == "-" {
            ep = nil
        } else {
            let square = String(parts[3])
            let bytes = Array(square.utf8)
            guard bytes.count == 2, (97...104).contains(bytes[0]), (49...56).contains(bytes[1]) else { return nil }
            let file = Int(bytes[0] - 97)
            let rank = Int(bytes[1] - 48)
            ep = (8 - rank) * 8 + file
        }
        self.init(
            board: board,
            turn: parts[1] == "w" ? .white : .black,
            wk: rights.contains("K"),
            wq: rights.contains("Q"),
            bk: rights.contains("k"),
            bq: rights.contains("q"),
            enPassant: ep,
            halfmove: parts.count > 4 ? Int(parts[4]) ?? 0 : 0,
            fullmove: parts.count > 5 ? Int(parts[5]) ?? 1 : 1
        )
    }

    init?(legacySnapshot: String) {
        let chars = Array(legacySnapshot)
        guard chars.count == 64 else { return nil }
        var board: [ChessPiece?] = []
        for char in chars {
            if char == "." {
                board.append(nil)
                continue
            }
            let kind: ChessKind
            switch String(char).lowercased() {
            case "k": kind = .king
            case "q": kind = .queen
            case "r": kind = .rook
            case "b": kind = .bishop
            case "n": kind = .knight
            case "p": kind = .pawn
            default: return nil
            }
            board.append(ChessPiece(kind: kind, color: char.isUppercase ? .white : .black))
        }
        self.init(board: board, turn: .white, wk: false, wq: false, bk: false, bq: false)
    }
}

private func chessSquareName(_ square: Int) -> String {
    guard (0..<64).contains(square) else { return "??" }
    let file = String(Array("abcdefgh")[square % 8])
    let rank = String(8 - square / 8)
    return file + rank
}

private func chessMoveName(_ move: ChessMove) -> String {
    chessSquareName(move.from) + chessSquareName(move.to) +
        (move.promotion.map { $0.rawValue.first?.lowercased().description ?? "" } ?? "")
}

// MARK: - Компактный шахматный движок

private enum ChessEngine {
    static func bestMove(in position: ChessPosition, level: Int, analysis: Bool = false) -> ChessMove? {
        let moves = position.legalMoves()
        guard !moves.isEmpty else { return nil }
        if level == 1 { return moves.randomElement() }

        // Ограниченный бюджет узлов защищает старые iPhone от долгого синхронного поиска.
        let safeLevel = min(10, max(1, level))
        let depths = [0,1,1,1,2,2,2,3,3,3,4]
        let budgets = [0,45,75,120,190,300,480,760,1_150,1_700,2_500]
        let depth = depths[safeLevel]
        let budget = budgets[safeLevel]
        var scored: [(ChessMove, Int)] = []
        let rootMoves = ordered(moves, in: position)
        // Бюджет распределяется между всеми ходами корневой позиции: даже при
        // ограничении времени бот сравнивает варианты, а не останавливается на первом.
        let perMoveBudget = analysis
            ? max(180, budget / 4)
            : max(1, budget / max(1, rootMoves.count))

        for move in rootMoves {
            guard !Task.isCancelled else { break }
            let next = position.applying(move)
            var branchNodes = 0
            let score = -search(next, depth: depth - 1, alpha: -30_000, beta: 30_000,
                                nodes: &branchNodes, budget: perMoveBudget)
            scored.append((move, score))
        }
        if Task.isCancelled { return nil }
        scored.sort { $0.1 > $1.1 }
        guard let best = scored.first else { return moves.randomElement() }
        if safeLevel <= 3, scored.count > 1 {
            let chance = safeLevel == 2 ? 42 : 25
            if Int.random(in: 0..<100) < chance {
                return scored[min(scored.count - 1, Int.random(in: 1...min(3, scored.count - 1)))].0
            }
        }
        if safeLevel <= 6, scored.count > 2, Int.random(in: 0..<100) < 8 {
            return scored[Int.random(in: 1...min(2, scored.count - 1))].0
        }
        return best.0
    }

    private static func search(_ position: ChessPosition, depth: Int, alpha: Int, beta: Int, nodes: inout Int, budget: Int) -> Int {
        nodes += 1
        if Task.isCancelled { return evaluate(position) }
        let legalMoves = position.legalMoves()
        if legalMoves.isEmpty {
            return position.inCheck(position.turn) ? -25_000 - max(0, depth) : 0
        }
        if depth <= 0 || nodes >= budget {
            return quiescence(position, legalMoves: legalMoves, alpha: alpha, beta: beta,
                              nodes: &nodes, budget: budget, remaining: 3)
        }

        var best = alpha
        for move in ordered(legalMoves, in: position) {
            if Task.isCancelled { break }
            let score = -search(position.applying(move), depth: depth - 1,
                                alpha: -beta, beta: -best, nodes: &nodes, budget: budget)
            if score > best { best = score }
            if best >= beta || nodes >= budget { break }
        }
        return best
    }

    /// Тактическое продолжение на границе глубины: учитывает взятия, превращения
    /// и обязательные ответы на шах, чтобы не обрывать расчёт прямо посреди размена.
    private static func quiescence(
        _ position: ChessPosition,
        legalMoves: [ChessMove],
        alpha: Int,
        beta: Int,
        nodes: inout Int,
        budget: Int,
        remaining: Int
    ) -> Int {
        if legalMoves.isEmpty {
            return position.inCheck(position.turn) ? -25_000 : 0
        }
        if Task.isCancelled { return evaluate(position) }
        let inCheck = position.inCheck(position.turn)
        if remaining <= 0 || nodes >= budget { return evaluate(position) }

        var best = alpha
        let candidates: [ChessMove]
        if inCheck {
            candidates = ordered(legalMoves, in: position)
        } else {
            let standPat = evaluate(position)
            if standPat >= beta { return beta }
            best = max(best, standPat)
            candidates = ordered(legalMoves.filter {
                position.board[$0.to] != nil || $0.enPassant || $0.promotion != nil
            }, in: position)
            if candidates.isEmpty { return best }
        }

        for move in candidates {
            if Task.isCancelled || nodes >= budget { break }
            let next = position.applying(move)
            nodes += 1
            let replies = next.legalMoves()
            let score = -quiescence(next, legalMoves: replies, alpha: -beta, beta: -best,
                                    nodes: &nodes, budget: budget, remaining: remaining - 1)
            if score > best { best = score }
            if best >= beta { break }
        }
        return best
    }

    private static func ordered(_ moves: [ChessMove], in position: ChessPosition) -> [ChessMove] {
        moves.sorted { lhs, rhs in
            let left = (position.board[lhs.to]?.kind.value ?? 0) * 10 - (position.board[lhs.from]?.kind.value ?? 0) + (lhs.promotion?.value ?? 0)
            let right = (position.board[rhs.to]?.kind.value ?? 0) * 10 - (position.board[rhs.from]?.kind.value ?? 0) + (rhs.promotion?.value ?? 0)
            return left > right
        }
    }

    static func evaluationFromWhite(_ position: ChessPosition) -> Int {
        let sideToMove = evaluate(position)
        return position.turn == .white ? sideToMove : -sideToMove
    }

    /// Оценивает конкретный ход с точки зрения игрока, который его сделал.
    /// Одинаковая глубина применяется к лучшему и фактически сыгранному ходу.
    static func scoreAfterMove(_ move: ChessMove, in position: ChessPosition, level: Int) -> Int {
        let safeLevel = min(10, max(1, level))
        let depths = [0,1,1,1,2,2,2,3,3,3,4]
        let budgets = [0,45,75,120,190,300,480,760,1_150,1_700,2_500]
        let next = position.applying(move)
        // Здесь проверяется один конкретный ход, поэтому ему доступна большая
        // доля бюджета, чем отдельной ветви обычного игрового поиска.
        let perMoveBudget = max(180, budgets[safeLevel] / 4)
        var nodes = 0
        let opponentScore = search(next, depth: max(0, depths[safeLevel] - 1),
                                   alpha: -30_000, beta: 30_000,
                                   nodes: &nodes, budget: perMoveBudget)
        return -opponentScore
    }

    /// Поиск гарантированного мата: атакующий выбирает ход, защита должна быть перекрыта для каждого ответа.
    static func forcedMateLine(in position: ChessPosition, attackerMoves: Int, maxNodes: Int = 8_000) -> [ChessMove]? {
        let plies = max(1, attackerMoves * 2 - 1)
        var nodes = 0
        return searchForcedMate(position, attacker: position.turn, plies: plies, nodes: &nodes, maxNodes: maxNodes)
    }

    private static func searchForcedMate(
        _ position: ChessPosition,
        attacker: ChessColor,
        plies: Int,
        nodes: inout Int,
        maxNodes: Int
    ) -> [ChessMove]? {
        nodes += 1
        guard nodes <= maxNodes else { return nil }
        let moves = position.legalMoves()
        if moves.isEmpty {
            return position.turn != attacker && position.inCheck(position.turn) ? [] : nil
        }
        guard plies > 0 else { return nil }

        if position.turn == attacker {
            for move in ordered(moves, in: position) {
                guard nodes < maxNodes else { return nil }
                if let continuation = searchForcedMate(
                    position.applying(move), attacker: attacker, plies: plies - 1,
                    nodes: &nodes, maxNodes: maxNodes
                ) {
                    return [move] + continuation
                }
            }
            return nil
        }

        var principalLine: [ChessMove]?
        for reply in ordered(moves, in: position) {
            guard nodes < maxNodes else { return nil }
            guard let continuation = searchForcedMate(
                position.applying(reply), attacker: attacker, plies: plies - 1,
                nodes: &nodes, maxNodes: maxNodes
            ) else { return nil }
            if principalLine == nil { principalLine = [reply] + continuation }
        }
        return principalLine
    }

    private static func evaluate(_ position: ChessPosition) -> Int {
        var score = 0
        for index in 0..<64 {
            guard let piece = position.board[index] else { continue }
            let row = index / 8, file = index % 8
            var value = piece.kind.value
            let center = 7 - (abs(3 - row) + abs(3 - file))
            if piece.kind == .pawn { value += (piece.color == .white ? 6 - row : row - 1) * 7 + center * 2 }
            if piece.kind == .knight || piece.kind == .bishop { value += center * 5 }
            if piece.kind == .king && position.fullmove > 15 { value += center * 2 }
            score += piece.color == .white ? value : -value
        }
        return position.turn == .white ? score : -score
    }
}

// MARK: - Звук

@MainActor private final class ChessAudio: ObservableObject {
    @Published var musicEnabled = true
    @Published var soundsEnabled = true
    private var player: AVAudioPlayer?

    func start() {
        guard musicEnabled else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if player == nil, let url = Bundle.main.url(forResource: "chess_ambient", withExtension: "m4a") {
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.volume = 0.20
            player?.prepareToPlay()
        }
        player?.play()
    }

    func stop() {
        player?.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
    func updateMusic() { musicEnabled ? start() : stop() }
    func move() { if soundsEnabled { AudioServicesPlaySystemSound(1104) } }
    func capture() { if soundsEnabled { AudioServicesPlaySystemSound(1054) } }
}

// MARK: - Внешний вид

private enum ChessBoardTheme: String, CaseIterable, Identifiable {
    case classic = "Ореховое дерево"
    case forest = "Лесная"
    case ocean = "Океан"
    case lavender = "Лавандовая"
    case midnight = "Ночная"
    var id: String { rawValue }

    var light: Color {
        switch self {
        case .classic: Color(red: 0.91, green: 0.79, blue: 0.63)
        case .forest: Color(red: 0.83, green: 0.88, blue: 0.76)
        case .ocean: Color(red: 0.78, green: 0.88, blue: 0.92)
        case .lavender: Color(red: 0.91, green: 0.86, blue: 0.95)
        case .midnight: Color(red: 0.66, green: 0.69, blue: 0.77)
        }
    }
    var dark: Color {
        switch self {
        case .classic: Color(red: 0.35, green: 0.20, blue: 0.12)
        case .forest: Color(red: 0.28, green: 0.45, blue: 0.32)
        case .ocean: Color(red: 0.20, green: 0.43, blue: 0.57)
        case .lavender: Color(red: 0.48, green: 0.36, blue: 0.60)
        case .midnight: Color(red: 0.20, green: 0.23, blue: 0.34)
        }
    }
    var frameColors: [Color] {
        switch self {
        case .classic:
            [Color(red: 0.56, green: 0.31, blue: 0.16), Color(red: 0.27, green: 0.13, blue: 0.075), Color(red: 0.66, green: 0.39, blue: 0.20)]
        case .forest:
            [Color(red: 0.28, green: 0.39, blue: 0.25), Color(red: 0.09, green: 0.17, blue: 0.12), Color(red: 0.40, green: 0.51, blue: 0.31)]
        case .ocean:
            [Color(red: 0.23, green: 0.46, blue: 0.59), Color(red: 0.07, green: 0.16, blue: 0.24), Color(red: 0.37, green: 0.64, blue: 0.75)]
        case .lavender:
            [Color(red: 0.46, green: 0.34, blue: 0.59), Color(red: 0.16, green: 0.10, blue: 0.25), Color(red: 0.67, green: 0.53, blue: 0.78)]
        case .midnight:
            [Color(red: 0.24, green: 0.29, blue: 0.41), Color(red: 0.055, green: 0.07, blue: 0.12), Color(red: 0.39, green: 0.45, blue: 0.60)]
        }
    }
    var frameHighlight: Color {
        switch self {
        case .classic: Color(red: 0.91, green: 0.68, blue: 0.39)
        case .forest: Color(red: 0.70, green: 0.83, blue: 0.57)
        case .ocean: Color(red: 0.55, green: 0.82, blue: 0.94)
        case .lavender: Color(red: 0.82, green: 0.70, blue: 0.98)
        case .midnight: Color(red: 0.57, green: 0.69, blue: 0.94)
        }
    }
}

/// Тёмная шахматная сцена отделена от общего фона планировщика, как на референсе.
private struct ChessNightBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.012, green: 0.016, blue: 0.032)
            RadialGradient(colors: [Color(red: 0.11, green: 0.10, blue: 0.14).opacity(0.80), .clear], center: .top, startRadius: 10, endRadius: 470)
            RadialGradient(colors: [Color(red: 0.06, green: 0.10, blue: 0.19).opacity(0.65), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 360)
            Canvas { context, size in
                for index in 0..<150 {
                    let x = CGFloat((index * 83 + 29) % max(1, Int(size.width)))
                    let y = CGFloat((index * 47 + 17) % max(1, Int(size.height)))
                    let radius: CGFloat = index.isMultiple(of: 11) ? 1.55 : 0.62
                    let dot = Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
                    context.fill(dot, with: .color(Color.white.opacity(index.isMultiple(of: 11) ? 0.30 : 0.085)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct ChessThemePreview: View {
    let theme: ChessBoardTheme
    let selected: Bool

    var body: some View {
        VStack(spacing: 5) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
                ForEach(0..<16, id: \.self) { index in
                    Rectangle()
                        .fill(((index / 4 + index % 4).isMultiple(of: 2)) ? theme.light : theme.dark)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(theme.rawValue)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(selected ? .white : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .padding(8)
        .frame(width: 82)
        .background(selected ? Color.purple.opacity(0.20) : Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? Color.purple.opacity(0.95) : Color.white.opacity(0.12), lineWidth: selected ? 2 : 1))
        .shadow(color: selected ? Color.purple.opacity(0.28) : .clear, radius: 9, y: 3)
    }
}

private enum ChessPieceStyle: String, CaseIterable, Identifiable {
    case ivory = "Слоновая кость"
    case marble = "Мрамор"
    case bronze = "Бронза"
    case modern = "Современный"
    var id: String { rawValue }

    func gradient(for color: ChessColor) -> LinearGradient {
        let colors: [Color]
        switch (self, color) {
        case (.ivory, .white): colors = [Color.white, Color(red: 0.80, green: 0.78, blue: 0.72), Color.white]
        case (.ivory, .black): colors = [Color(red: 0.38, green: 0.40, blue: 0.45), Color(red: 0.08, green: 0.09, blue: 0.12), Color(red: 0.30, green: 0.31, blue: 0.35)]
        case (.marble, .white): colors = [Color(red: 0.98, green: 0.96, blue: 0.91), Color(red: 0.72, green: 0.75, blue: 0.80), Color.white]
        case (.marble, .black): colors = [Color(red: 0.58, green: 0.63, blue: 0.71), Color(red: 0.13, green: 0.16, blue: 0.22), Color(red: 0.39, green: 0.42, blue: 0.49)]
        case (.bronze, .white): colors = [Color(red: 1.0, green: 0.88, blue: 0.63), Color(red: 0.68, green: 0.45, blue: 0.20), Color(red: 0.98, green: 0.79, blue: 0.45)]
        case (.bronze, .black): colors = [Color(red: 0.75, green: 0.57, blue: 0.36), Color(red: 0.20, green: 0.12, blue: 0.08), Color(red: 0.50, green: 0.31, blue: 0.16)]
        case (.modern, .white): colors = [Color.white, Color(red: 0.76, green: 0.85, blue: 0.95), Color(red: 0.91, green: 0.95, blue: 1.0)]
        case (.modern, .black): colors = [Color(red: 0.43, green: 0.60, blue: 0.80), Color(red: 0.04, green: 0.12, blue: 0.22), Color(red: 0.24, green: 0.36, blue: 0.51)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Настоящая 3D-доска SceneKit

/// Рендерер строит настоящую сцену из трёхмерной геометрии SceneKit.
/// Фигуры не являются шрифтами, символами или плоскими SwiftUI-формами.
@MainActor private struct Chess3DBoardView: UIViewRepresentable {
    let position: ChessPosition
    let playerColor: ChessColor
    let theme: ChessBoardTheme
    let pieceStyle: ChessPieceStyle
    let selected: Int?
    let targets: Set<Int>
    let lastMove: ChessMove?
    let hintMove: ChessMove?
    let onSquareTap: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = SCNScene()
        view.backgroundColor = UIColor(red: 0.012, green: 0.018, blue: 0.035, alpha: 1)
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.showsStatistics = false
        view.antialiasingMode = .multisampling4X
        // Целевые 60 кадров/с во время ходов и анимаций. Камера закреплена.
        // В простое рендерер останавливается ниже через isPlaying = false, экономя заряд.
        view.preferredFramesPerSecond = 60
        view.isPlaying = false
        view.accessibilityLabel = "Закреплённая трёхмерная шахматная доска. Нажимайте на клетки, чтобы ходить; положение камеры фиксировано."

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        context.coordinator.attach(view: view)
        context.coordinator.buildScene(theme: theme)
        context.coordinator.update(
            position: position, playerColor: playerColor, theme: theme,
            pieceStyle: pieceStyle, selected: selected, targets: targets,
            lastMove: lastMove, hintMove: hintMove, onSquareTap: onSquareTap
        )
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(
            position: position, playerColor: playerColor, theme: theme,
            pieceStyle: pieceStyle, selected: selected, targets: targets,
            lastMove: lastMove, hintMove: hintMove, onSquareTap: onSquareTap
        )
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var view: SCNView?
        private var scene = SCNScene()
        private let boardRoot = SCNNode()
        private var squareNodes: [Int: SCNNode] = [:]
        private var overlayNodes: [Int: SCNNode] = [:]
        private var pieceNodes: [UUID: SCNNode] = [:]
        private var pieceKinds: [UUID: ChessKind] = [:]
        private var currentTheme: ChessBoardTheme?
        private var currentPieceStyle: ChessPieceStyle?
        private var currentOrientation: ChessColor = .white
        private var onSquareTap: ((Int) -> Void)?
        private var animationToken = UUID()
        private struct OverlayState: Equatable {
            var selected: Int?
            var targets: Set<Int>
            var lastMove: ChessMove?
            var hintMove: ChessMove?
        }
        private var lastOverlayState: OverlayState?

        func attach(view: SCNView) {
            self.view = view
            if let scene = view.scene { self.scene = scene }
        }

        func buildScene(theme: ChessBoardTheme) {
            scene = SCNScene()
            scene.background.contents = UIColor(red: 0.012, green: 0.018, blue: 0.035, alpha: 1)
            scene.rootNode.addChildNode(boardRoot)
            boardRoot.name = "chess-board-root"
            boardRoot.childNodes.forEach { $0.removeFromParentNode() }
            squareNodes.removeAll()
            overlayNodes.removeAll()
            pieceNodes.removeAll()
            pieceKinds.removeAll()
            lastOverlayState = nil

            buildGround()
            buildLightingAndCamera()
            buildBoard(theme: theme)
            currentTheme = theme
            view?.scene = scene
        }

        private func buildGround() {
            let floor = SCNFloor()
            floor.reflectivity = 0.055
            floor.reflectionFalloffEnd = 34
            floor.materials = [makeMaterial(color: UIColor(red: 0.008, green: 0.012, blue: 0.028, alpha: 1), roughness: 0.20, metalness: 0.16)]
            let floorNode = SCNNode(geometry: floor)
            floorNode.position = SCNVector3(0, -0.198, 0)
            scene.rootNode.addChildNode(floorNode)
        }

        private func buildLightingAndCamera() {
            let camera = SCNCamera()
            camera.fieldOfView = 35
            camera.zNear = 0.1
            camera.zFar = 80
            camera.wantsHDR = true
            camera.bloomIntensity = 0.18
            camera.bloomThreshold = 1.15
            let cameraNode = SCNNode()
            cameraNode.camera = camera
            // Закреплённый обзор примерно под 65° к плоскости доски: хорошо видны и поле, и фигуры.
            cameraNode.position = SCNVector3(0, 14.4, 6.7)
            let lookAt = SCNLookAtConstraint(target: boardRoot)
            lookAt.isGimbalLockEnabled = true
            cameraNode.constraints = [lookAt]
            scene.rootNode.addChildNode(cameraNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = UIColor(red: 0.63, green: 0.69, blue: 0.83, alpha: 1)
            ambient.intensity = 360
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let keyLight = SCNLight()
            keyLight.type = .directional
            keyLight.color = UIColor(red: 1.0, green: 0.84, blue: 0.66, alpha: 1)
            keyLight.intensity = 1050
            keyLight.castsShadow = true
            keyLight.shadowMode = .deferred
            keyLight.shadowMapSize = CGSize(width: 1024, height: 1024)
            keyLight.shadowRadius = 5
            let keyNode = SCNNode()
            keyNode.light = keyLight
            keyNode.eulerAngles = SCNVector3(-0.88, -0.55, 0)
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .omni
            fill.color = UIColor(red: 0.38, green: 0.52, blue: 0.92, alpha: 1)
            fill.intensity = 230
            let fillNode = SCNNode()
            fillNode.light = fill
            fillNode.position = SCNVector3(-4.5, 5.0, 4.0)
            scene.rootNode.addChildNode(fillNode)
        }

        private func buildBoard(theme: ChessBoardTheme) {
            let wood = makeWoodMaterial(theme: theme)
            let platform = SCNBox(width: 9.18, height: 0.38, length: 9.18, chamferRadius: 0.12)
            platform.materials = [wood]
            let platformNode = SCNNode(geometry: platform)
            platformNode.position = SCNVector3(0, 0, 0)
            boardRoot.addChildNode(platformNode)

            // Светлая декоративная окантовка деревянного поля.
            let trimMaterial = makeMaterial(color: UIColor(theme.frameHighlight), roughness: 0.3, metalness: 0.18)
            addRail(width: 8.32, height: 0.035, length: 0.045, x: 0, z: -4.13, material: trimMaterial)
            addRail(width: 8.32, height: 0.035, length: 0.045, x: 0, z: 4.13, material: trimMaterial)
            addRail(width: 0.045, height: 0.035, length: 8.32, x: -4.13, z: 0, material: trimMaterial)
            addRail(width: 0.045, height: 0.035, length: 8.32, x: 4.13, z: 0, material: trimMaterial)

            for square in 0..<64 {
                let row = square / 8
                let file = square % 8
                let node = SCNNode()
                node.name = "chess-square-\(square)"
                let tile = SCNBox(width: 0.995, height: 0.075, length: 0.995, chamferRadius: 0.012)
                tile.materials = [squareMaterial(isLight: (row + file).isMultiple(of: 2), theme: theme)]
                node.geometry = tile
                node.position = SCNVector3(Float(file) - 3.5, 0.225, Float(row) - 3.5)
                squareNodes[square] = node
                boardRoot.addChildNode(node)
            }
            addCoordinates(theme: theme)
        }

        private func addRail(width: CGFloat, height: CGFloat, length: CGFloat, x: Float, z: Float, material: SCNMaterial) {
            let geometry = SCNBox(width: width, height: height, length: length, chamferRadius: 0.012)
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(x, 0.205, z)
            boardRoot.addChildNode(node)
        }

        private func addCoordinates(theme: ChessBoardTheme) {
            let material = makeMaterial(color: UIColor(theme.frameHighlight), roughness: 0.42, metalness: 0.08)
            for file in 0..<8 {
                let letter = String(UnicodeScalar(65 + file)!)
                let node = textNode(letter, material: material)
                node.name = "chess-coordinate-file-\(file)"
                node.position = SCNVector3(Float(file) - 3.5, 0.205, 4.31)
                boardRoot.addChildNode(node)
            }
            for row in 0..<8 {
                let number = String(8 - row)
                let node = textNode(number, material: material)
                node.name = "chess-coordinate-rank-\(row)"
                node.position = SCNVector3(-4.30, 0.205, Float(row) - 3.5)
                node.eulerAngles.y = -.pi / 2
                boardRoot.addChildNode(node)
            }
        }

        private func textNode(_ value: String, material: SCNMaterial) -> SCNNode {
            let text = SCNText(string: value, extrusionDepth: 0.012)
            text.font = UIFont.systemFont(ofSize: 24, weight: .heavy)
            text.alignmentMode = "center"
            text.flatness = 0.18
            text.materials = [material]
            let node = SCNNode(geometry: text)
            node.scale = SCNVector3(0.005, 0.005, 0.005)
            node.eulerAngles.x = -.pi / 2
            return node
        }

        func update(
            position: ChessPosition,
            playerColor: ChessColor,
            theme: ChessBoardTheme,
            pieceStyle: ChessPieceStyle,
            selected: Int?,
            targets: Set<Int>,
            lastMove: ChessMove?,
            hintMove: ChessMove?,
            onSquareTap: @escaping (Int) -> Void
        ) {
            self.onSquareTap = onSquareTap
            guard view != nil else { return }
            if currentTheme != theme {
                // Перекраска материалов выполняется без пересоздания камеры или сцены.
                rebuildBoardMaterials(theme: theme)
                currentTheme = theme
            }
            if currentPieceStyle != pieceStyle {
                pieceNodes.values.forEach { $0.removeFromParentNode() }
                pieceNodes.removeAll()
                pieceKinds.removeAll()
                currentPieceStyle = pieceStyle
            }
            if currentOrientation != playerColor {
                boardRoot.runAction(SCNAction.rotateTo(x: 0, y: playerColor == .white ? 0 : .pi, z: 0, duration: 0.24, usesShortestUnitArc: true))
                currentOrientation = playerColor
            }

            let overlayState = OverlayState(selected: selected, targets: targets, lastMove: lastMove, hintMove: hintMove)
            if overlayState != lastOverlayState {
                updateOverlays(selected: selected, targets: targets, lastMove: lastMove, hintMove: hintMove)
                lastOverlayState = overlayState
            }
            updatePieces(position: position, pieceStyle: pieceStyle)
            wakeRenderer(for: 0.52)
        }

        private func rebuildBoardMaterials(theme: ChessBoardTheme) {
            if let platformNode = boardRoot.childNodes.first(where: { $0.geometry is SCNBox && $0.name == nil }) {
                platformNode.geometry?.materials = [makeWoodMaterial(theme: theme)]
            }
            for (square, node) in squareNodes {
                let isLight = ((square / 8 + square % 8).isMultiple(of: 2))
                node.geometry?.materials = [squareMaterial(isLight: isLight, theme: theme)]
            }
            for node in boardRoot.childNodes where node.name?.hasPrefix("chess-coordinate-") == true {
                node.geometry?.materials = [makeMaterial(color: UIColor(theme.frameHighlight), roughness: 0.42, metalness: 0.08)]
            }
            for rail in boardRoot.childNodes where rail.name == nil && rail.geometry is SCNBox && rail.position.y > 0.18 {
                rail.geometry?.materials = [makeMaterial(color: UIColor(theme.frameHighlight), roughness: 0.3, metalness: 0.18)]
            }
        }

        private func updateOverlays(selected: Int?, targets: Set<Int>, lastMove: ChessMove?, hintMove: ChessMove?) {
            overlayNodes.values.forEach { $0.removeFromParentNode() }
            overlayNodes.removeAll()
            for square in 0..<64 {
                let isTarget = targets.contains(square)
                let isSelected = selected == square
                let isLastMove = lastMove?.from == square || lastMove?.to == square
                let isHint = hintMove?.from == square || hintMove?.to == square
                guard isTarget || isSelected || isLastMove || isHint else { continue }
                let overlay = SCNNode()
                overlay.name = "chess-square-\(square)"
                if isTarget {
                    let marker = SCNCylinder(radius: 0.115, height: 0.018)
                    marker.radialSegmentCount = 28
                    marker.firstMaterial = makeMaterial(color: UIColor.systemGreen.withAlphaComponent(0.72), roughness: 0.45, metalness: 0.05, emission: UIColor.systemGreen.withAlphaComponent(0.28))
                    overlay.geometry = marker
                    overlay.position.y = 0.275
                } else {
                    let color: UIColor = isSelected ? UIColor.systemCyan : (isHint ? UIColor.systemGreen : UIColor.systemYellow)
                    let panel = SCNBox(width: 0.94, height: 0.012, length: 0.94, chamferRadius: 0.015)
                    panel.firstMaterial = makeMaterial(color: color.withAlphaComponent(isSelected ? 0.40 : 0.24), roughness: 0.34, metalness: 0.05, emission: color.withAlphaComponent(0.15))
                    overlay.geometry = panel
                    overlay.position.y = 0.268
                    if isSelected {
                        addSelectionBorder(to: overlay, color: color)
                    }
                }
                let file = square % 8
                let row = square / 8
                overlay.position.x = Float(file) - 3.5
                overlay.position.z = Float(row) - 3.5
                boardRoot.addChildNode(overlay)
                overlayNodes[square] = overlay
            }
        }

        private func addSelectionBorder(to parent: SCNNode, color: UIColor) {
            let material = makeMaterial(color: color, roughness: 0.22, metalness: 0.1, emission: color)
            let bars: [(CGFloat, CGFloat, Float, Float)] = [
                (0.94, 0.025, 0, -0.47), (0.94, 0.025, 0, 0.47),
                (0.025, 0.94, -0.47, 0), (0.025, 0.94, 0.47, 0)
            ]
            for (width, length, x, z) in bars {
                let bar = SCNBox(width: width, height: 0.016, length: length, chamferRadius: 0.006)
                bar.materials = [material]
                let node = SCNNode(geometry: bar)
                node.position = SCNVector3(x, 0.013, z)
                parent.addChildNode(node)
            }
        }

        private func updatePieces(position: ChessPosition, pieceStyle: ChessPieceStyle) {
            var desired: [UUID: (ChessPiece, Int)] = [:]
            for (square, piece) in position.board.enumerated() {
                if let piece { desired[piece.id] = (piece, square) }
            }

            let removedIDs = pieceNodes.keys.filter { desired[$0] == nil }
            for id in removedIDs {
                if let node = pieceNodes[id] {
                    node.runAction(.sequence([.fadeOut(duration: 0.15), .scale(to: 0.78, duration: 0.15), .removeFromParentNode()]))
                }
                pieceNodes.removeValue(forKey: id)
                pieceKinds.removeValue(forKey: id)
            }

            for (id, payload) in desired {
                let piece = payload.0
                let square = payload.1
                let target = boardPosition(square)
                if let existing = pieceNodes[id], pieceKinds[id] == piece.kind {
                    existing.name = "chess-piece-\(square)"
                    let dx = existing.position.x - target.x
                    let dy = existing.position.y - target.y
                    let dz = existing.position.z - target.z
                    let distance = sqrt(dx * dx + dy * dy + dz * dz)
                    if distance > 0.04 {
                        existing.runAction(SCNAction.move(to: target, duration: 0.25))
                    } else {
                        existing.position = target
                    }
                } else {
                    pieceNodes[id]?.removeFromParentNode()
                    let node = makePieceNode(piece: piece, style: pieceStyle)
                    node.name = "chess-piece-\(square)"
                    node.position = target
                    node.opacity = 0
                    node.scale = SCNVector3(0.94, 0.94, 0.94)
                    boardRoot.addChildNode(node)
                    node.runAction(.group([.fadeIn(duration: 0.18), .scale(to: 1.0, duration: 0.22)]))
                    pieceNodes[id] = node
                    pieceKinds[id] = piece.kind
                }
            }
        }

        private func boardPosition(_ square: Int) -> SCNVector3 {
            SCNVector3(Float(square % 8) - 3.5, 0.2505, Float(square / 8) - 3.5)
        }

        private func makePieceNode(piece: ChessPiece, style: ChessPieceStyle) -> SCNNode {
            let root = SCNNode()
            root.name = "chess-piece"
            let figure = SCNNode()
            let main = pieceMaterial(style: style, color: piece.color)
            let accent = makeMaterial(
                color: piece.color == .white ? UIColor(red: 0.98, green: 0.86, blue: 0.60, alpha: 1) : UIColor(red: 0.29, green: 0.36, blue: 0.50, alpha: 1),
                roughness: 0.22, metalness: style == .bronze ? 0.62 : 0.28
            )

            let body = SCNNode(geometry: latheGeometry(profile: bodyProfile(for: piece.kind), material: main))
            figure.addChildNode(body)
            addRing(to: figure, y: 0.105, radius: 0.265, material: accent)
            addRing(to: figure, y: 0.485, radius: 0.178, material: accent)

            switch piece.kind {
            case .pawn:
                addSphere(to: figure, radius: 0.132, x: 0, y: 0.735, z: 0, material: main, scaleY: 1.02)
                addRing(to: figure, y: 0.615, radius: 0.105, material: accent)
            case .rook:
                addCylinder(to: figure, radius: 0.205, height: 0.12, y: 0.655, material: main)
                addRing(to: figure, y: 0.72, radius: 0.205, material: accent)
                for index in 0..<8 {
                    let angle = Float(index) * .pi / 4
                    let block = SCNBox(width: 0.105, height: 0.13, length: 0.105, chamferRadius: 0.012)
                    block.materials = [main]
                    let node = SCNNode(geometry: block)
                    node.position = SCNVector3(cos(angle) * 0.145, 0.79, sin(angle) * 0.145)
                    figure.addChildNode(node)
                }
            case .bishop:
                let mitre = SCNCone(topRadius: 0.018, bottomRadius: 0.155, height: 0.30)
                mitre.radialSegmentCount = 36
                mitre.materials = [main]
                let head = SCNNode(geometry: mitre)
                head.position.y = 0.735
                figure.addChildNode(head)
                addSphere(to: figure, radius: 0.075, x: 0, y: 0.91, z: 0, material: accent)
                let slit = SCNBox(width: 0.018, height: 0.19, length: 0.025, chamferRadius: 0.008)
                slit.firstMaterial = makeMaterial(color: UIColor.black.withAlphaComponent(0.72), roughness: 0.65, metalness: 0)
                let slitNode = SCNNode(geometry: slit)
                slitNode.position = SCNVector3(0.035, 0.755, 0.125)
                slitNode.eulerAngles.z = -0.42
                figure.addChildNode(slitNode)
            case .queen:
                let crown = SCNCone(topRadius: 0.095, bottomRadius: 0.17, height: 0.19)
                crown.radialSegmentCount = 40
                crown.materials = [main]
                let crownNode = SCNNode(geometry: crown)
                crownNode.position.y = 0.735
                figure.addChildNode(crownNode)
                addRing(to: figure, y: 0.825, radius: 0.13, material: accent)
                for index in 0..<7 {
                    let angle = Float(index) * 2 * .pi / 7
                    addSphere(to: figure, radius: 0.045, x: cos(angle) * 0.13, y: 0.86, z: sin(angle) * 0.13, material: accent)
                }
                addSphere(to: figure, radius: 0.075, x: 0, y: 0.92, z: 0, material: main)
            case .king:
                let crown = SCNCone(topRadius: 0.08, bottomRadius: 0.16, height: 0.18)
                crown.materials = [main]
                let crownNode = SCNNode(geometry: crown)
                crownNode.position.y = 0.715
                figure.addChildNode(crownNode)
                addSphere(to: figure, radius: 0.085, x: 0, y: 0.83, z: 0, material: accent)
                let vertical = SCNBox(width: 0.065, height: 0.30, length: 0.075, chamferRadius: 0.012)
                vertical.materials = [accent]
                let verticalNode = SCNNode(geometry: vertical)
                verticalNode.position.y = 0.985
                figure.addChildNode(verticalNode)
                let horizontal = SCNBox(width: 0.23, height: 0.065, length: 0.075, chamferRadius: 0.012)
                horizontal.materials = [accent]
                let horizontalNode = SCNNode(geometry: horizontal)
                horizontalNode.position.y = 1.00
                figure.addChildNode(horizontalNode)
            case .knight:
                let path = UIBezierPath()
                path.move(to: CGPoint(x: -0.22, y: 0.02))
                path.addCurve(to: CGPoint(x: -0.13, y: 0.34), controlPoint1: CGPoint(x: -0.22, y: 0.13), controlPoint2: CGPoint(x: -0.18, y: 0.28))
                path.addCurve(to: CGPoint(x: -0.02, y: 0.58), controlPoint1: CGPoint(x: -0.12, y: 0.48), controlPoint2: CGPoint(x: -0.07, y: 0.57))
                path.addLine(to: CGPoint(x: -0.11, y: 0.76))
                path.addLine(to: CGPoint(x: 0.12, y: 0.67))
                path.addCurve(to: CGPoint(x: 0.27, y: 0.48), controlPoint1: CGPoint(x: 0.25, y: 0.65), controlPoint2: CGPoint(x: 0.30, y: 0.55))
                path.addLine(to: CGPoint(x: 0.14, y: 0.38))
                path.addCurve(to: CGPoint(x: 0.22, y: 0.12), controlPoint1: CGPoint(x: 0.18, y: 0.29), controlPoint2: CGPoint(x: 0.22, y: 0.20))
                path.close()
                let horse = SCNShape(path: path, extrusionDepth: 0.17)
                horse.chamferRadius = 0.035
                horse.materials = [main]
                let horseNode = SCNNode(geometry: horse)
                horseNode.position = SCNVector3(0, 0.42, -0.085)
                figure.addChildNode(horseNode)
                addSphere(to: figure, radius: 0.025, x: 0.13, y: 0.90, z: 0.095, material: accent)
                let ear = SCNCone(topRadius: 0, bottomRadius: 0.055, height: 0.15)
                ear.materials = [main]
                let earNode = SCNNode(geometry: ear)
                earNode.position = SCNVector3(-0.07, 0.90, 0)
                earNode.eulerAngles.z = -0.20
                figure.addChildNode(earNode)
            }
            // Чёрная копия, увеличенная чуть сильнее основной фигуры, создаёт контур по силуэту.
            // Геометрия копируется отдельно, поэтому исходные материалы и блики остаются нетронутыми.
            let outline = figure.clone()
            outline.name = "chess-piece-outline"
            // Тонкая обводка: увеличиваем силуэт лишь на 3.5% и рисуем только обратные грани.
            outline.scale = SCNVector3(1.16, 1.16, 1.16)
            outline.position.y = -0.002
            let outlineMaterial = SCNMaterial()
            outlineMaterial.diffuse.contents = UIColor(red: 0.008, green: 0.010, blue: 0.018, alpha: 1)
            outlineMaterial.lightingModel = .constant
            outlineMaterial.cullMode = .front
            outlineMaterial.isDoubleSided = false
            outlineMaterial.readsFromDepthBuffer = true
            outlineMaterial.writesToDepthBuffer = false
            outlineMaterial.blendMode = .alpha
            applyOutlineMaterial(to: outline, material: outlineMaterial)

            // Основная модель стала на 12% крупнее прежней.
            figure.scale = SCNVector3(1.12, 1.12, 1.12)
            root.addChildNode(outline)
            root.addChildNode(figure)
            return root
        }

        private func applyOutlineMaterial(to node: SCNNode, material: SCNMaterial) {
            node.castsShadow = false
            if let source = node.geometry,
               let geometry = source.copy() as? SCNGeometry {
                geometry.materials = geometry.materials.map { _ in material }
                node.geometry = geometry
            }
            node.childNodes.forEach { applyOutlineMaterial(to: $0, material: material) }
        }

        private func bodyProfile(for kind: ChessKind) -> [(CGFloat, CGFloat)] {
            var profile: [(CGFloat, CGFloat)] = [
                (0.002, 0.012), (0.22, 0.012), (0.275, 0.035), (0.295, 0.075),
                (0.285, 0.105), (0.235, 0.132), (0.18, 0.17), (0.145, 0.245),
                (0.13, 0.34), (0.15, 0.405), (0.19, 0.445), (0.19, 0.475),
                (0.15, 0.505), (0.12, 0.535), (0.115, 0.575)
            ]
            switch kind {
            case .pawn: profile += [(0.095, 0.61), (0.075, 0.64)]
            case .rook: profile += [(0.13, 0.61), (0.17, 0.64), (0.20, 0.67)]
            case .bishop: profile += [(0.10, 0.62), (0.085, 0.65)]
            case .queen: profile += [(0.10, 0.62), (0.13, 0.66), (0.15, 0.69)]
            case .king: profile += [(0.10, 0.62), (0.13, 0.67), (0.15, 0.70)]
            case .knight: profile += [(0.10, 0.62), (0.12, 0.66)]
            }
            profile.append((0.002, profile.last?.1 ?? 0.66))
            return profile
        }

        private func latheGeometry(profile: [(CGFloat, CGFloat)], material: SCNMaterial) -> SCNGeometry {
            let segments = 36
            var vertices: [SCNVector3] = []
            var normals: [SCNVector3] = []
            vertices.reserveCapacity(profile.count * segments)
            normals.reserveCapacity(profile.count * segments)
            for ring in profile.indices {
                let previous = profile[max(0, ring - 1)]
                let next = profile[min(profile.count - 1, ring + 1)]
                let dr = next.0 - previous.0
                let dy = next.1 - previous.1
                let length = max(0.0001, hypot(dr, dy))
                let normalRadius = dy / length
                let normalY = -dr / length
                for segment in 0..<segments {
                    let angle = CGFloat(segment) * 2 * .pi / CGFloat(segments)
                    let cosine = cos(angle)
                    let sine = sin(angle)
                    vertices.append(SCNVector3(Float(profile[ring].0 * cosine), Float(profile[ring].1), Float(profile[ring].0 * sine)))
                    normals.append(SCNVector3(Float(normalRadius * cosine), Float(normalY), Float(normalRadius * sine)))
                }
            }
            var indices: [Int32] = []
            indices.reserveCapacity((profile.count - 1) * segments * 6)
            for ring in 0..<(profile.count - 1) {
                for segment in 0..<segments {
                    let next = (segment + 1) % segments
                    let a = Int32(ring * segments + segment)
                    let b = Int32(ring * segments + next)
                    let c = Int32((ring + 1) * segments + segment)
                    let d = Int32((ring + 1) * segments + next)
                    indices.append(contentsOf: [a, c, b, b, c, d])
                }
            }
            let vertexSource = SCNGeometrySource(vertices: vertices)
            let normalSource = SCNGeometrySource(normals: normals)
            let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
            let geometry = SCNGeometry(sources: [vertexSource, normalSource], elements: [element])
            geometry.materials = [material]
            return geometry
        }

        private func addRing(to parent: SCNNode, y: CGFloat, radius: CGFloat, material: SCNMaterial) {
            let geometry = SCNTorus(ringRadius: radius, pipeRadius: 0.018)
            geometry.ringSegmentCount = 40
            geometry.pipeSegmentCount = 10
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.eulerAngles.x = .pi / 2
            node.position.y = Float(y)
            parent.addChildNode(node)
        }

        private func addSphere(to parent: SCNNode, radius: CGFloat, x: Float, y: Float, z: Float, material: SCNMaterial, scaleY: Float = 1) {
            let geometry = SCNSphere(radius: radius)
            geometry.segmentCount = 32
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(x, y, z)
            node.scale = SCNVector3(1, scaleY, 1)
            parent.addChildNode(node)
        }

        private func addCylinder(to parent: SCNNode, radius: CGFloat, height: CGFloat, y: Float, material: SCNMaterial) {
            let geometry = SCNCylinder(radius: radius, height: height)
            geometry.radialSegmentCount = 36
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position.y = y
            parent.addChildNode(node)
        }

        private func squareMaterial(isLight: Bool, theme: ChessBoardTheme) -> SCNMaterial {
            makeMaterial(color: UIColor(isLight ? theme.light : theme.dark), roughness: 0.42, metalness: 0.02)
        }

        private func makeWoodMaterial(theme: ChessBoardTheme) -> SCNMaterial {
            let base = UIColor(theme.frameColors.first ?? theme.dark)
            return makeMaterial(color: base, roughness: 0.30, metalness: 0.06)
        }

        private func pieceMaterial(style: ChessPieceStyle, color: ChessColor) -> SCNMaterial {
            let value: UIColor
            switch (style, color) {
            case (.ivory, .white): value = UIColor(red: 0.94, green: 0.88, blue: 0.75, alpha: 1)
            case (.ivory, .black): value = UIColor(red: 0.105, green: 0.095, blue: 0.085, alpha: 1)
            case (.marble, .white): value = UIColor(red: 0.88, green: 0.91, blue: 0.94, alpha: 1)
            case (.marble, .black): value = UIColor(red: 0.20, green: 0.25, blue: 0.33, alpha: 1)
            case (.bronze, .white): value = UIColor(red: 0.79, green: 0.55, blue: 0.27, alpha: 1)
            case (.bronze, .black): value = UIColor(red: 0.25, green: 0.15, blue: 0.09, alpha: 1)
            case (.modern, .white): value = UIColor(red: 0.84, green: 0.91, blue: 1.0, alpha: 1)
            case (.modern, .black): value = UIColor(red: 0.055, green: 0.13, blue: 0.24, alpha: 1)
            }
            return makeMaterial(color: value, roughness: style == .bronze ? 0.22 : 0.27, metalness: style == .bronze ? 0.50 : 0.10)
        }

        private func makeMaterial(color: UIColor, roughness: CGFloat, metalness: CGFloat, emission: UIColor? = nil) -> SCNMaterial {
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = color
            material.roughness.contents = roughness
            material.metalness.contents = metalness
            material.specular.contents = UIColor.white.withAlphaComponent(0.72)
            material.emission.contents = emission ?? UIColor.black
            material.isDoubleSided = true
            return material
        }

        private func wakeRenderer(for duration: TimeInterval) {
            guard let view else { return }
            let token = UUID()
            animationToken = token
            view.isPlaying = true
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak view] in
                guard let self, self.animationToken == token else { return }
                view?.isPlaying = false
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view, gesture.state == .ended else { return }
            let point = gesture.location(in: view)
            guard let hit = view.hitTest(point, options: nil).first else { return }
            var node: SCNNode? = hit.node
            while let current = node {
                if let name = current.name {
                    if name.hasPrefix("chess-piece-"), let square = Int(name.dropFirst("chess-piece-".count)) {
                        onSquareTap?(square)
                        return
                    }
                    if name.hasPrefix("chess-square-"), let square = Int(name.dropFirst("chess-square-".count)) {
                        onSquareTap?(square)
                        return
                    }
                }
                node = current.parent
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}



// MARK: - История и разбор шахматных партий

private func chessBoardSnapshot(_ position: ChessPosition) -> String {
    position.board.map { piece in
        guard let piece else { return "." }
        let letter: String
        switch piece.kind {
        case .king: letter = "k"
        case .queen: letter = "q"
        case .rook: letter = "r"
        case .bishop: letter = "b"
        case .knight: letter = "n"
        case .pawn: letter = "p"
        }
        return piece.color == .white ? letter.uppercased() : letter
    }.joined()
}

private struct ChessSavedGame: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let playerColor: String
    let difficulty: Int
    let result: String
    let detail: String
    let moves: [String]
    let positions: [String]
}

@MainActor
private final class ChessGameArchive: ObservableObject {
    static let shared = ChessGameArchive()
    @Published private(set) var games: [ChessSavedGame] = []
    private let storageKey = "schoolplanner.chess.archive.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([ChessSavedGame].self, from: data) {
            games = saved
        }
        UserDefaults.standard.set(games.count, forKey: "schoolplanner.chess.games")
        UserDefaults.standard.set(games.filter { $0.result == "Победа" }.count, forKey: "schoolplanner.chess.wins")
    }

    func save(_ game: ChessSavedGame) {
        guard !game.moves.isEmpty, !games.contains(where: { $0.id == game.id }) else { return }
        games.insert(game, at: 0)
        if games.count > 100 { games = Array(games.prefix(100)) }
        UserDefaults.standard.set(games.count, forKey: "schoolplanner.chess.games")
        UserDefaults.standard.set(games.filter { $0.result == "Победа" }.count, forKey: "schoolplanner.chess.wins")
        persist()
    }

    func delete(_ game: ChessSavedGame) {
        games.removeAll { $0.id == game.id }
        UserDefaults.standard.set(games.count, forKey: "schoolplanner.chess.games")
        UserDefaults.standard.set(games.filter { $0.result == "Победа" }.count, forKey: "schoolplanner.chess.wins")
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(games) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

private struct ChessMaterialPoint: Identifiable {
    let move: Int
    let balance: Double
    var id: Int { move }
}

private struct ChessHistoryView: View {
    @StateObject private var archive = ChessGameArchive.shared

    private var wins: Int { archive.games.filter { $0.result == "Победа" }.count }
    private var losses: Int { archive.games.filter { $0.result == "Поражение" }.count }
    private var draws: Int { archive.games.filter { $0.result == "Ничья" }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 9) {
                        resultStat("Победы", wins, .green)
                        resultStat("Поражения", losses, .orange)
                        resultStat("Ничьи", draws, .cyan)
                    }
                    if archive.games.isEmpty {
                        ContentUnavailableView(
                            "История пока пуста",
                            systemImage: "figure.chess",
                            description: Text("Завершённые партии автоматически сохраняются здесь. Открой партию, чтобы просмотреть её ходы.")
                        )
                        .padding(.top, 35)
                    } else {
                        Text("Сохранённые партии").font(.title3.bold())
                        ForEach(archive.games) { game in
                            NavigationLink {
                                ChessReplayView(game: game)
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        Text(game.result).font(.headline)
                                            .foregroundStyle(game.result == "Победа" ? .green : game.result == "Поражение" ? .orange : .cyan)
                                        Spacer()
                                        Text(game.date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Text(game.detail).font(.subheadline).foregroundStyle(.secondary)
                                    HStack {
                                        Text("\(game.moves.count) полуходов")
                                        Text("· \(game.playerColor)")
                                        Text("· \(game.difficulty)/10")
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                    }
                                    .font(.caption2).foregroundStyle(.tertiary)
                                }
                                .padding(14)
                                .liquidGlassSurface(cornerRadius: 17, tint: .purple)
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) { archive.delete(game) } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(ChessNightBackground())
            .navigationTitle("История шахмат")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func resultStat(_ title: String, _ value: Int, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(value)").font(.title2.bold().monospacedDigit())
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .liquidGlassSurface(cornerRadius: 16, tint: tint)
    }
}

private struct ChessQualityPoint: Identifiable, Sendable {
    let category: String
    let count: Int
    var id: String { category }
}

private struct ChessReplayView: View {
    let game: ChessSavedGame
    @State private var selectedPly = 0
    @State private var analysisText: String?
    @State private var mateLineText: String?
    @State private var mateDepth = 1
    @State private var isAnalyzing = false
    @State private var moveQualityReport: String?
    @State private var moveQualityCounts: [ChessQualityPoint] = []
    @State private var isReviewingWholeGame = false

    private var replayPosition: ChessPosition? {
        guard game.positions.indices.contains(selectedPly) else { return nil }
        let code = game.positions[selectedPly]
        return ChessPosition(fenString: code) ?? ChessPosition(legacySnapshot: code)
    }

    private var boardPieces: [ChessPiece?] {
        replayPosition?.board ?? Array(repeating: nil, count: 64)
    }

    private var materialPoints: [ChessMaterialPoint] {
        game.positions.enumerated().map { index, code in
            ChessMaterialPoint(move: index, balance: materialBalance(code))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(game.result).font(.title2.bold())
                        Text(game.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShareLink(item: replayText) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.title3).foregroundStyle(.cyan)
                    }
                    .accessibilityLabel("Поделиться записью партии")
                }
                .padding(15)
                .liquidGlassSurface(cornerRadius: 18, tint: .purple)

                GeometryReader { proxy in
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 8)
                    LazyVGrid(columns: columns, spacing: 0) {
                        ForEach(0..<64, id: \.self) { index in
                            ZStack {
                                Rectangle().fill((index / 8 + index % 8).isMultiple(of: 2)
                                    ? Color(red: 0.78, green: 0.78, blue: 0.72)
                                    : Color(red: 0.20, green: 0.30, blue: 0.42))
                                Text(boardPieces[index]?.symbol ?? "")
                                    .font(.system(size: proxy.size.width / 12.5, weight: .regular))
                                    .minimumScaleFactor(0.55)
                                    .lineLimit(1)
                            }
                            .aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .aspectRatio(1, contentMode: .fit)

                VStack(spacing: 9) {
                    Text(selectedPly == 0 ? "Начальная позиция" : "Ход \(selectedPly): \(game.moves[min(selectedPly - 1, game.moves.count - 1)])")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    HStack {
                        Button {
                            selectedPly = max(0, selectedPly - 1)
                        } label: {
                            Label("Назад", systemImage: "chevron.left").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(selectedPly == 0)
                        Button {
                            selectedPly = min(game.positions.count - 1, selectedPly + 1)
                        } label: {
                            Label("Вперёд", systemImage: "chevron.right").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                        .disabled(selectedPly >= game.positions.count - 1)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(selectedPly) },
                            set: { selectedPly = min(game.positions.count - 1, max(0, Int($0.rounded()))) }
                        ),
                        in: 0...Double(max(0, game.positions.count - 1)),
                        step: 1
                    )
                    .tint(.cyan)
                }
                .padding(14)
                .liquidGlassSurface(cornerRadius: 17, tint: .blue)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Анализ позиции").font(.headline)
                        Spacer()
                        Button {
                            analyzePosition()
                        } label: {
                            if isAnalyzing { ProgressView() } else { Label("Найти ход", systemImage: "sparkles") }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                        .disabled(isAnalyzing || replayPosition == nil)
                    }
                    if let analysisText {
                        Text(analysisText).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Движок оценит выбранную позицию и предложит сильный ход.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Глубина поиска мата", selection: $mateDepth) {
                        Text("Мат в 1 ход").tag(1)
                        Text("Мат в 2 хода").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Button {
                        analyzeForcedMate()
                    } label: {
                        Label("Найти форсированный мат", systemImage: "crown.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isAnalyzing || replayPosition == nil)
                    if let mateLineText {
                        Text(mateLineText).font(.subheadline).foregroundStyle(.cyan)
                    }
                }
                .padding(15)
                .liquidGlassSurface(cornerRadius: 18, tint: .purple)

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Качество ходов").font(.headline)
                        Spacer()
                        Button {
                            analyzeWholeGame()
                        } label: {
                            if isReviewingWholeGame { ProgressView() }
                            else { Label("Проверить партию", systemImage: "chart.bar.xaxis") }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        .disabled(isReviewingWholeGame || game.positions.count < 2)
                    }
                    Text("Для каждого хода встроенный движок сравнивает оценку лучшего найденного продолжения с оценкой фактически сыгранного хода на одинаковой глубине. Это ориентировочная учебная оценка, а не анализ уровня профессиональных шахматных программ.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !moveQualityCounts.isEmpty {
                        Chart(moveQualityCounts) { item in
                            BarMark(
                                x: .value("Категория", item.category),
                                y: .value("Количество ходов", item.count)
                            )
                            .foregroundStyle(by: .value("Категория", item.category))
                            .cornerRadius(5)
                        }
                        .chartLegend(.hidden)
                        .chartYAxis { AxisMarks(position: .leading, values: .automatic) }
                        .frame(height: 170)
                        .accessibilityLabel("Столбчатая диаграмма качества ходов")
                    }
                    if let moveQualityReport {
                        Text(moveQualityReport)
                            .font(.subheadline)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(11)
                            .background(Color.cyan.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(15)
                .liquidGlassSurface(cornerRadius: 18, tint: .cyan)

                VStack(alignment: .leading, spacing: 9) {
                    Text("Материальный баланс").font(.headline)
                    Chart(materialPoints) { item in
                        RuleMark(y: .value("Равный материал", 0.0))
                            .foregroundStyle(Color.secondary.opacity(0.55))
                        LineMark(
                            x: .value("Полуход", item.move),
                            y: .value("Перевес белых", item.balance)
                        )
                        .foregroundStyle(Color.cyan)
                        .lineStyle(StrokeStyle(lineWidth: 2.2))
                        PointMark(
                            x: .value("Полуход", item.move),
                            y: .value("Перевес белых", item.balance)
                        )
                        .foregroundStyle(Color.cyan)
                    }
                    .frame(height: 175)
                    Text("Положительное значение — материальный перевес белых, отрицательное — чёрных. График считает стоимость фигур и пешек; это не полная оценка движком.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(15)
                .liquidGlassSurface(cornerRadius: 18, tint: .cyan)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Ходы партии").font(.headline)
                    ForEach(Array(game.moves.enumerated()), id: \.offset) { index, move in
                        HStack {
                            Text("\(index + 1).").foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
                            Text(move).font(.system(.body, design: .monospaced))
                            Spacer()
                            if move.contains("×") {
                                Label("Взятие", systemImage: "arrow.left.arrow.right")
                                    .font(.caption2).foregroundStyle(.cyan)
                            }
                        }
                    }
                }
                .padding(15)
                .liquidGlassSurface(cornerRadius: 18, tint: .purple)
            }
            .padding(16)
        }
        .background(ChessNightBackground())
        .navigationTitle("Разбор партии")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var replayText: String {
        var lines = ["SchoolPlanner — запись партии", "Результат: \(game.result) (\(game.detail))", ""]
        for index in stride(from: 0, to: game.moves.count, by: 2) {
            let white = game.moves[index]
            let black = index + 1 < game.moves.count ? game.moves[index + 1] : ""
            lines.append("\(index / 2 + 1). \(white)\(black.isEmpty ? "" : "   \(black)")")
        }
        return lines.joined(separator: "\n")
    }

    private func pieceSymbol(_ value: Character) -> String {
        switch value {
        case "K": "♔"
        case "Q": "♕"
        case "R": "♖"
        case "B": "♗"
        case "N": "♘"
        case "P": "♙"
        case "k": "♚"
        case "q": "♛"
        case "r": "♜"
        case "b": "♝"
        case "n": "♞"
        case "p": "♟"
        default: ""
        }
    }

    private func materialBalance(_ code: String) -> Double {
        guard let position = ChessPosition(fenString: code) ?? ChessPosition(legacySnapshot: code) else { return 0 }
        return position.board.reduce(0.0) { total, piece in
            guard let piece, piece.kind != .king else { return total }
            let value = Double(piece.kind.value) / 100
            return total + (piece.color == .white ? value : -value)
        }
    }

    private func analyzeForcedMate() {
        guard let position = replayPosition else { return }
        isAnalyzing = true
        mateLineText = nil
        let depth = mateDepth
        Task {
            let formatted = await Task.detached(priority: .userInitiated) {
                ChessEngine.forcedMateLine(in: position, attackerMoves: depth)
                    .map { $0.map(chessMoveName).joined(separator: " → ") }
            }.value
            if let formatted, !formatted.isEmpty {
                mateLineText = "Найдена форсированная линия мата: \(formatted)"
            } else {
                mateLineText = "В выбранной позиции мат в \(depth) ход(а) не найден в пределах лимита поиска."
            }
            isAnalyzing = false
        }
    }

    private func analyzeWholeGame() {
        let positions = game.positions.compactMap { ChessPosition(fenString: $0) ?? ChessPosition(legacySnapshot: $0) }
        guard positions.count == game.positions.count, positions.count > 1 else {
            moveQualityReport = "Эту старую запись нельзя полностью проанализировать: в ней отсутствуют полные позиции."
            return
        }
        let moveNames = game.moves
        isReviewingWholeGame = true
        moveQualityReport = nil
        moveQualityCounts = []
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                var good = 0, inaccuracies = 0, mistakes = 0, blunders = 0
                var details: [String] = []
                for index in 1..<positions.count {
                    if Task.isCancelled { break }
                    let before = positions[index - 1]
                    let actual = positions[index]
                    guard let bestMove = ChessEngine.bestMove(in: before, level: 7, analysis: true),
                          let actualMove = before.legalMoves().first(where: {
                              before.applying($0).fenString == actual.fenString
                          }) else { continue }
                    let bestScore = ChessEngine.scoreAfterMove(bestMove, in: before, level: 7)
                    let actualScore = ChessEngine.scoreAfterMove(actualMove, in: before, level: 7)
                    let loss = max(0, bestScore - actualScore)
                    let category: String
                    if loss >= 300 { blunders += 1; category = "Грубая ошибка" }
                    else if loss >= 150 { mistakes += 1; category = "Ошибка" }
                    else if loss >= 60 { inaccuracies += 1; category = "Неточность" }
                    else { good += 1; category = "Хороший ход" }
                    if loss >= 60 {
                        let notation = moveNames.indices.contains(index - 1) ? moveNames[index - 1] : "ход \(index)"
                        details.append("\(index). \(notation) — \(category), потеря около \(String(format: "%.2f", Double(loss) / 100))")
                    }
                }
                let total = good + inaccuracies + mistakes + blunders
                let header = "Проанализировано ходов: \(total)\nХороших: \(good) · Неточностей: \(inaccuracies) · Ошибок: \(mistakes) · Грубых ошибок: \(blunders)"
                let report = details.isEmpty
                    ? header + "\nСущественных потерь оценки не обнаружено."
                    : header + "\n\nМоменты для повторного изучения:\n" + details.prefix(12).joined(separator: "\n")
                let points = [
                    ChessQualityPoint(category: "Хорошие", count: good),
                    ChessQualityPoint(category: "Неточности", count: inaccuracies),
                    ChessQualityPoint(category: "Ошибки", count: mistakes),
                    ChessQualityPoint(category: "Грубые", count: blunders)
                ]
                return (report, points)
            }.value
            moveQualityReport = result.0
            moveQualityCounts = result.1
            isReviewingWholeGame = false
        }
    }

    private func analyzePosition() {
        guard let position = replayPosition else {
            analysisText = "Позицию этой старой записи невозможно разобрать."
            return
        }
        isAnalyzing = true
        analysisText = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                let move = ChessEngine.bestMove(in: position, level: 8, analysis: true)
                let evaluation = ChessEngine.evaluationFromWhite(position)
                let score = String(format: "%+.2f", Double(evaluation) / 100)
                return (move.map { chessMoveName($0) } ?? "Нет легальных ходов", score)
            }.value
            analysisText = "Лучший найденный ход: \(result.0). Материальная и позиционная оценка: \(result.1) в пользу белых. Это ограниченный анализ существующего движка, не гарантия абсолютного лучшего хода."
            isAnalyzing = false
        }
    }
}


private enum ChessPuzzleGoal {
    case checkmate
    case knightFork
}

private struct ChessPuzzle: Identifiable {
    let id: String
    let title: String
    let fen: String
    let expectedMove: String
    let explanation: String
    var goal: ChessPuzzleGoal = .checkmate
}

struct ChessTacticsView: View {
    private let basePuzzles = [
        ChessPuzzle(
            id: "mate-queen-g7",
            title: "Мат ферзём в один ход",
            fen: "7k/8/5KQ1/8/8/8/8/8 w - - 0 1",
            expectedMove: "g6g7",
            explanation: "Ферзь ставит шах по диагонали. Поля g8 и h7 контролирует ферзь, а ферзя на g7 защищает король f6."
        ),
        ChessPuzzle(
            id: "mate-rook-b8",
            title: "Мат ладьёй в один ход",
            fen: "k7/p1K5/8/1R6/8/8/8/8 w - - 0 1",
            expectedMove: "b5b8",
            explanation: "Ладья даёт шах по восьмой горизонтали. Король c7 защищает поле b8, а пешка чёрных на a7 закрывает единственное соседнее поле."
        ),
        ChessPuzzle(
            id: "mate-queen-g7-pawn",
            title: "Мат ферзём с ограничением короля",
            fen: "7k/7p/5KQ1/8/8/8/8/8 w - - 0 1",
            expectedMove: "g6g7",
            explanation: "Ферзь ставит мат на g7. Белый король f6 защищает ферзя, а чёрному королю некуда уйти."
        ),
        ChessPuzzle(
            id: "mate-queen-b8",
            title: "Мат ферзём по восьмой горизонтали",
            fen: "k7/p1K5/8/1Q6/8/8/8/8 w - - 0 1",
            expectedMove: "b5b8",
            explanation: "Ферзь вторгается на b8 с шахом. Белый король c7 защищает ферзя, а пешка a7 ограничивает короля."
        ),
        ChessPuzzle(
            id: "knight-fork-queen",
            title: "Двойной удар конём: выиграй ферзя",
            fen: "8/8/3N3q/4k3/8/8/8/K7 w - - 0 1",
            expectedMove: "d6f7",
            explanation: "Конь на f7 одновременно атакует короля e5 и ферзя h6. Чёрным приходится отвечать на шах, после чего ферзь остаётся под ударом коня.",
            goal: .knightFork
        )
    ]

    /// Два геометрически симметричных варианта каждого задания расширяют тренировку,
    /// сохраняя проверяемую матовую идею и корректную запись позиции.
    private var puzzles: [ChessPuzzle] {
        let matePuzzles = basePuzzles.filter { $0.goal == .checkmate }
        let tacticalPuzzles = basePuzzles.filter { $0.goal != .checkmate }
        return matePuzzles
            + matePuzzles.compactMap { transformedPuzzle($0, vertical: false) }
            + matePuzzles.compactMap { transformedPuzzle($0, vertical: true) }
            + tacticalPuzzles
    }

    private func transformedPuzzle(_ puzzle: ChessPuzzle, vertical: Bool) -> ChessPuzzle? {
        guard let source = ChessPosition(fenString: puzzle.fen),
              let from = squareIndex(String(puzzle.expectedMove.prefix(2))),
              let to = squareIndex(String(puzzle.expectedMove.suffix(2))) else { return nil }
        var transformed = source
        var board = Array<ChessPiece?>(repeating: nil, count: 64)
        for index in 0..<64 {
            let row = index / 8
            let file = index % 8
            let target = vertical ? (7 - row) * 8 + file : row * 8 + (7 - file)
            if let piece = source.board[index] {
                board[target] = ChessPiece(kind: piece.kind,
                                           color: vertical ? piece.color.opposite : piece.color)
            }
        }
        transformed.board = board
        if vertical {
            transformed.turn = source.turn.opposite
            transformed.wk = source.bk
            transformed.wq = source.bq
            transformed.bk = source.wk
            transformed.bq = source.wq
            transformed.enPassant = source.enPassant.map { (7 - $0 / 8) * 8 + $0 % 8 }
        } else {
            transformed.enPassant = source.enPassant.map { ($0 / 8) * 8 + (7 - $0 % 8) }
        }
        let mappedFrom = vertical ? (7 - from / 8) * 8 + from % 8 : (from / 8) * 8 + (7 - from % 8)
        let mappedTo = vertical ? (7 - to / 8) * 8 + to % 8 : (to / 8) * 8 + (7 - to % 8)
        let move = chessMoveName(ChessMove(from: mappedFrom, to: mappedTo))
        let suffix = vertical ? "перевёрнутая" : "зеркальная"
        return ChessPuzzle(
            id: puzzle.id + (vertical ? "-vertical" : "-mirror"),
            title: puzzle.title + " · " + suffix + " позиция",
            fen: transformed.fenString,
            expectedMove: move,
            explanation: "Это симметричный вариант исходной задачи. Найди тот же матовый приём с другой стороны доски.",
            goal: puzzle.goal
        )
    }

    @AppStorage("schoolplanner.chess.tactics.index.v1") private var puzzleIndex = 0
    @State private var position = ChessPosition.initial
    @State private var selectedSquare: Int?
    @State private var hintDestination: Int?
    @State private var solved = false
    @State private var feedback = ""
    @AppStorage("schoolplanner.chess.tactics.solved.v1") private var solvedCount = 0
    @AppStorage("schoolplanner.chess.tactics.attempts.v1") private var attemptCount = 0
    @AppStorage("schoolplanner.chess.tactics.hints.v1") private var hintCount = 0
    @State private var engineLine: String?
    @State private var isFindingMate = false

    private var puzzle: ChessPuzzle { puzzles[min(max(puzzleIndex, 0), puzzles.count - 1)] }
    private var legalMoves: [ChessMove] { position.legalMoves() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Задача \(puzzleIndex + 1) из \(puzzles.count)")
                            .font(.caption.weight(.semibold)).foregroundStyle(.cyan)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Решено: \(solvedCount)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text("Попытки: \(attemptCount) · подсказки: \(hintCount)")
                                .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                        }
                    }
                    Text(puzzle.title).font(.title2.bold())
                    Text(puzzle.goal == .checkmate
                         ? "Найди мат одним ходом. Выбери свою фигуру, затем клетку назначения."
                         : "Найди тактический ход, который одновременно атакует короля и ферзя.")
                        .font(.subheadline).foregroundStyle(.secondary)

                    GeometryReader { proxy in
                        let side = min(proxy.size.width, 420)
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 8)
                        LazyVGrid(columns: columns, spacing: 0) {
                            ForEach(0..<64, id: \.self) { square in
                                Button { tap(square) } label: {
                                    ZStack {
                                        Rectangle().fill((square / 8 + square % 8).isMultiple(of: 2)
                                            ? Color(red: 0.83, green: 0.83, blue: 0.77)
                                            : Color(red: 0.22, green: 0.34, blue: 0.46))
                                        if selectedSquare == square {
                                            Rectangle().fill(Color.cyan.opacity(0.48))
                                        }
                                        if hintDestination == square {
                                            RoundedRectangle(cornerRadius: 4)
                                                .stroke(Color.yellow.opacity(0.95), lineWidth: 3)
                                                .padding(3)
                                        }
                                        if let piece = position.board[square] {
                                            Text(piece.symbol)
                                                .font(.system(size: side / 12, weight: .regular))
                                                .minimumScaleFactor(0.5)
                                        }
                                    }
                                    .aspectRatio(1, contentMode: .fit)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(width: side, height: side)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .padding(8)
                    .liquidGlassSurface(cornerRadius: 20, tint: .purple)

                    if !feedback.isEmpty {
                        Text(feedback).font(.subheadline).foregroundStyle(solved ? Color.green : Color.secondary)
                            .padding(13).frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassSurface(cornerRadius: 16, tint: solved ? .green : .blue)
                    }
                    if solved {
                        Text(puzzle.explanation).font(.subheadline).foregroundStyle(.secondary)
                        Button("Следующая задача") { nextPuzzle() }
                            .buttonStyle(.borderedProminent).tint(.purple)
                    } else {
                        HStack {
                            Button("Сбросить задачу") { loadPuzzle() }
                                .buttonStyle(.bordered)
                            Spacer()
                            Button("Подсказка") {
                                hintCount += 1
                                let from = String(puzzle.expectedMove.prefix(2))
                                let to = String(puzzle.expectedMove.suffix(2))
                                selectedSquare = squareIndex(from)
                                hintDestination = squareIndex(to)
                                feedback = "Подсветил фигуру и поле назначения. Проверь, почему король не может уйти от шаха."
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            findMateInTwo()
                        } label: {
                            HStack {
                                if isFindingMate { ProgressView() }
                                Label("Проверить мат в 2 хода", systemImage: "crown.fill")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                        .disabled(isFindingMate || solved)
                        if let engineLine {
                            Text(engineLine).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            }
            .background(ChessNightBackground())
            .navigationTitle("Шахматные задачи")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { loadPuzzle() }
        }
        .preferredColorScheme(.dark)
    }

    private func loadPuzzle() {
        puzzleIndex = min(max(puzzleIndex, 0), puzzles.count - 1)
        position = ChessPosition(fenString: puzzle.fen) ?? .initial
        selectedSquare = nil
        hintDestination = nil
        solved = false
        feedback = ""
        engineLine = nil
    }

    private func squareIndex(_ name: String) -> Int? {
        let bytes = Array(name.utf8)
        guard bytes.count == 2, (97...104).contains(bytes[0]), (49...56).contains(bytes[1]) else { return nil }
        return (8 - Int(bytes[1] - 48)) * 8 + Int(bytes[0] - 97)
    }

    private func findMateInTwo() {
        isFindingMate = true
        engineLine = nil
        let current = position
        Task {
            let line = await Task.detached(priority: .userInitiated) {
                ChessEngine.forcedMateLine(in: current, attackerMoves: 2)
                    .map { $0.map(chessMoveName).joined(separator: " → ") }
            }.value
            engineLine = line.map { value in "Линия мата в два хода: \(value)" }
                ?? "Форсированный мат в два хода в этой позиции не найден в пределах лимита поиска."
            isFindingMate = false
        }
    }

    private func nextPuzzle() {
        puzzleIndex = (puzzleIndex + 1) % puzzles.count
        loadPuzzle()
    }

    private func isKnightFork(_ position: ChessPosition, knightSquare: Int) -> Bool {
        guard position.board.indices.contains(knightSquare),
              let knight = position.board[knightSquare],
              knight.kind == .knight else { return false }
        let enemy = knight.color.opposite
        let knightRow = knightSquare / 8
        let knightFile = knightSquare % 8
        let queenSquares = position.board.indices.filter {
            position.board[$0]?.kind == .queen && position.board[$0]?.color == enemy
        }
        return queenSquares.contains { square in
            let rowDistance = abs(square / 8 - knightRow)
            let fileDistance = abs(square % 8 - knightFile)
            return (rowDistance == 1 && fileDistance == 2) ||
                   (rowDistance == 2 && fileDistance == 1)
        }
    }

    private func tap(_ square: Int) {
        guard !solved else { return }
        guard let selectedSquare else {
            guard position.board[square]?.color == position.turn else { return }
            self.selectedSquare = square
            return
        }
        if position.board[square]?.color == position.turn {
            self.selectedSquare = square
            return
        }
        let move = legalMoves.first { $0.from == selectedSquare && $0.to == square }
        guard let move else {
            feedback = "Такой ход сейчас недоступен. Проверь легальные ходы фигуры."
            self.selectedSquare = nil
            return
        }
        let coordinate = chessMoveName(move)
        attemptCount += 1
        if coordinate == puzzle.expectedMove {
            position = position.applying(move)
            self.selectedSquare = nil
            let goalReached: Bool
            switch puzzle.goal {
            case .checkmate:
                goalReached = position.legalMoves().isEmpty && position.inCheck(position.turn)
            case .knightFork:
                goalReached = position.inCheck(position.turn) && isKnightFork(position, knightSquare: move.to)
            }
            guard goalReached else {
                feedback = "Ход сделан, но условие тактической задачи не выполнено. Проверь позицию и попробуй снова."
                return
            }
            solved = true
            solvedCount += 1
            feedback = puzzle.goal == .checkmate ? "Верно! Это мат." : "Отлично! Конь объявил шах и одновременно атаковал ферзя."
        } else {
            feedback = "Ход легальный, но он не ставит мат. Осмотри все поля вокруг короля и попробуй ещё."
            self.selectedSquare = nil
        }
    }
}

// MARK: - Экран шахмат

private struct ChessSessionSnapshot: Codable {
    var positions: [String]
    var moves: [String]
    var playerColor: Int
    var difficulty: Int
    var theme: String
    var pieceStyle: String
    var whiteSeconds: Int
    var blackSeconds: Int
}

@MainActor struct ChessHomeView: View {
    var isActive: Bool = false
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var model: AppModel

    @State private var position = ChessPosition.initial
    @State private var legalCache = ChessPosition.initial.legalMoves()
    @State private var history: [ChessPosition] = [.initial]
    // Ключ каждой позиции рассчитывается один раз при добавлении в историю.
    // Это не позволяет каждому обновлению SwiftUI заново генерировать все легальные ходы.
    @State private var repetitionKeys: [String] = [ChessPosition.initial.repetitionKey]
    @State private var selected: Int?
    @State private var difficulty = 5
    @State private var theme: ChessBoardTheme = .classic
    @State private var pieceStyle: ChessPieceStyle = .ivory
    @State private var playerColor: ChessColor = .white
    @AppStorage("schoolplanner.chess.preference.difficulty.v1") private var savedDifficulty = 5
    @AppStorage("schoolplanner.chess.preference.theme.v1") private var savedTheme = "Ореховое дерево"
    @AppStorage("schoolplanner.chess.preference.pieceStyle.v1") private var savedPieceStyle = "Слоновая кость"
    @AppStorage("schoolplanner.chess.preference.playerColor.v1") private var savedPlayerColor = "white"
    @State private var thinking = false
    @State private var gameStarted = false
    @State private var showWelcome = false
    @State private var showMateAnnouncement = false
    @State private var promotionChoices: [ChessMove] = []
    @State private var lastMove: ChessMove?
    @State private var hintMove: ChessMove?
    @State private var moveLog: [String] = []
    @State private var archivedCurrentGame = false
    @StateObject private var gameArchive = ChessGameArchive.shared

    private var gameMoveRecord: String {
        var lines = [
            "SchoolPlanner — запись партии",
            "Координатная запись ходов: поле отправления → поле назначения.",
            ""
        ]
        for index in stride(from: 0, to: moveLog.count, by: 2) {
            let white = moveLog[index]
            let black = index + 1 < moveLog.count ? moveLog[index + 1] : ""
            lines.append("\(index / 2 + 1). \(white)\(black.isEmpty ? "" : "   \(black)")")
        }
        return lines.joined(separator: "\n")
    }

    @State private var botTaskID = UUID()
    @State private var botComputation: Task<Void, Never>?
    @State private var hintComputation: Task<Void, Never>?
    @State private var whiteSeconds = 600
    @State private var blackSeconds = 600
    @State private var clockRunID = UUID()
    @State private var flagFallen: ChessColor?
    @StateObject private var audio = ChessAudio()
    private var legal: [ChessMove] { legalCache }
    private var repetitionCount: Int {
        guard let currentKey = repetitionKeys.last else { return 1 }
        return repetitionKeys.reduce(into: 0) { count, key in
            if key == currentKey { count += 1 }
        }
    }
    private var gameOver: Bool { legalCache.isEmpty || repetitionCount >= 3 || position.halfmove >= 100 || position.isInsufficientMaterial() || flagFallen != nil }
    private var humanTurn: Bool { position.turn == playerColor && !thinking && !gameOver }

    private func configureInitialChessState() {
        difficulty = min(10, max(1, savedDifficulty))
        if let storedTheme = ChessBoardTheme(rawValue: savedTheme) { theme = storedTheme }
        if let storedStyle = ChessPieceStyle(rawValue: savedPieceStyle) { pieceStyle = storedStyle }
        playerColor = savedPlayerColor == "black" ? .black : .white
        if isActive {
            showChessWelcome()
            audio.start()
        }
    }

    private func handleActiveStateChange(_ active: Bool) {
        if active {
            showChessWelcome()
            audio.start()
        } else {
            withAnimation(.easeOut(duration: 0.2)) { showWelcome = false }
            stopGameWork()
        }
    }

    private func handleGameOverChange(_ finished: Bool) {
        if finished && gameStarted { archiveCompletedGame() }
    }

    private func handleScenePhaseChange(_ phase: ScenePhase) {
        if phase == .active && isActive {
            audio.start()
        } else if phase != .active {
            saveSessionIfNeeded()
            audio.stop()
        }
    }

    private var promotionDialogBinding: Binding<Bool> {
        Binding<Bool>(
            get: { promotionChoices.isEmpty == false },
            set: { isPresented in
                guard !isPresented else { return }
                promotionChoices.removeAll(keepingCapacity: false)
            }
        )
    }

    private func stopGameWork() {
        audio.stop()
        botTaskID = UUID()
        botComputation?.cancel()
        botComputation = nil
        hintComputation?.cancel()
        hintComputation = nil
        thinking = false
    }

    @ViewBuilder
    private var chessMainContent: some View {
        if gameStarted {
            gameContent
        } else {
            setupContent
        }
    }

    @ToolbarContentBuilder
    private var chessToolbar: some ToolbarContent {
        if gameStarted {
            ToolbarItem(placement: .topBarLeading) {
                Button { leaveGame() } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("К настройкам партии")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { ChessHistoryView() } label: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .accessibilityLabel("История партий")
        }
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { ChessTacticsView() } label: {
                Image(systemName: "puzzlepiece.extension.fill")
            }
            .accessibilityLabel("Шахматные задачи")
        }
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { FeatureCenter150View(initialGroup: "Шахматы") } label: {
                Image(systemName: "sparkles")
            }
            .accessibilityLabel("Шахматные инструменты")
        }
    }

    @ViewBuilder
    private var promotionDialogActions: some View {
        ForEach(promotionChoices, id: \.self) { move in
            Button(promotionTitle(move.promotion)) { makeMove(move) }
        }
        Button("Отмена", role: .cancel) { promotionChoices = [] }
    }

    private var chessBaseView: some View {
        chessMainContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ChessNightBackground())
            .animation(.spring(response: 0.52, dampingFraction: 0.88), value: gameStarted)
    }

    private var chessNavigationView: some View {
        chessBaseView
            .navigationTitle("Шахматы")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.48), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(Color(red: 0.53, green: 0.37, blue: 1.0))
            .preferredColorScheme(.dark)
            .toolbar { chessToolbar }
    }

    private var chessInteractiveView: some View {
        chessNavigationView
            .confirmationDialog(
                "Выбери фигуру для превращения",
                isPresented: promotionDialogBinding,
                titleVisibility: .visible
            ) {
                promotionDialogActions
            }
            .onAppear(perform: configureInitialChessState)
            .onChange(of: difficulty) { _, value in savedDifficulty = value }
            .onChange(of: theme) { _, value in savedTheme = value.rawValue }
            .onChange(of: pieceStyle) { _, value in savedPieceStyle = value.rawValue }
            .onChange(of: playerColor) { _, value in savedPlayerColor = value == .white ? "white" : "black" }
            .onChange(of: isActive) { _, active in handleActiveStateChange(active) }
            .onDisappear(perform: stopGameWork)
            .onChange(of: gameOver) { _, finished in handleGameOverChange(finished) }
            .onChange(of: audio.musicEnabled) { _, _ in audio.updateMusic() }
            .onChange(of: scenePhase) { _, phase in handleScenePhaseChange(phase) }
            .task(id: clockRunID) { await runClock() }
    }

    private var chessOverlayView: some View {
        chessInteractiveView
            .overlay {
                if showWelcome && !gameStarted {
                    chessWelcomeToast
                        .padding(.horizontal, 24)
                        .transition(.scale(scale: 0.94).combined(with: .opacity))
                        .zIndex(20)
                }
            }
            .overlay {
                if showMateAnnouncement { mateAnnouncementLayer.zIndex(30) }
            }
    }

    var body: some View {
        NavigationStack {
            chessOverlayView
        }
    }

    private var chessWelcomeToast: some View {
        VStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [Color(red: 0.88, green: 0.70, blue: 1.0), .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .purple.opacity(0.55), radius: 14)
            Text("Давай улучшим\nстратегическое мышление")
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
            Button {
                withAnimation(.easeOut(duration: 0.2)) { showWelcome = false }
                startGame()
            } label: {
                Label("Начать игру", systemImage: "play.fill")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(.white)
                    .background(LinearGradient(colors: [Color.purple, Color(red: 0.35, green: 0.43, blue: 1.0)], startPoint: .leading, endPoint: .trailing), in: Capsule())
            }
            .buttonStyle(PressScaleButtonStyle())
            Button("Настроить партию") {
                withAnimation(.easeOut(duration: 0.2)) { showWelcome = false }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.82))
        }
        .padding(20)
        .frame(maxWidth: 310)
        .liquidGlassSurface(cornerRadius: 26, tint: .purple)
        .shadow(color: .purple.opacity(0.28), radius: 28, y: 12)
    }

    private var mateAnnouncementLayer: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 1.0, green: 0.72, blue: 0.28).opacity(0.34), .clear], center: .center, startRadius: 8, endRadius: 62))
                        .frame(width: 112, height: 112)
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 55, weight: .medium))
                        .symbolEffect(.bounce, value: showMateAnnouncement)
                        .foregroundStyle(LinearGradient(colors: [Color(red: 1.0, green: 0.87, blue: 0.42), Color(red: 0.91, green: 0.47, blue: 0.12)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .orange.opacity(0.55), radius: 16, y: 5)
                }
                Text("Мат!")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(position.turn.opposite == playerColor ? "Вы победили" : "Компьютер победил")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color(red: 0.88, green: 0.82, blue: 1.0))
                Text("Партия завершена. Отличная игра!")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.70))
                    .multilineTextAlignment(.center)
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { showMateAnnouncement = false }
                    resetAndContinue()
                } label: {
                    Label("Новая игра", systemImage: "arrow.clockwise")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .foregroundStyle(.white)
                        .background(LinearGradient(colors: [Color(red: 0.39, green: 0.18, blue: 0.88), Color(red: 0.28, green: 0.42, blue: 1.0)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { showMateAnnouncement = false }
                    leaveGame()
                } label: {
                    Text("Назад в меню")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(.white.opacity(0.9))
                        .background(Color.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 1))
                }
                .buttonStyle(PressScaleButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: 330)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.095, green: 0.09, blue: 0.16), Color(red: 0.025, green: 0.035, blue: 0.075)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(LinearGradient(colors: [Color.white.opacity(0.34), Color.purple.opacity(0.58), Color.white.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2))
            .shadow(color: .purple.opacity(0.27), radius: 28, y: 12)
            .padding(24)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
        .accessibilityAddTraits(.isModal)
    }

    private func showChessWelcome() {
        guard !gameStarted else { return }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.78)) { showWelcome = true }
    }

    private var setupBoardPreview: some View {
        Chess3DBoardView(
            position: .initial,
            playerColor: playerColor,
            theme: theme,
            pieceStyle: pieceStyle,
            selected: nil,
            targets: [],
            lastMove: nil,
            hintMove: nil,
            onSquareTap: { _ in }
        )
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(theme.frameHighlight.opacity(0.46), lineWidth: 1.2))
        .shadow(color: .black.opacity(0.58), radius: 20, x: 0, y: 12)
        .accessibilityLabel("Предпросмотр закреплённой трёхмерной шахматной доски")
    }

    private var setupContent: some View {
        GeometryReader { proxy in
            VStack(spacing: 18) {
                Spacer(minLength: 22)
                VStack(spacing: 12) {
                    Image(systemName: "chessboard")
                        .font(.system(size: 48, weight: .light))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.purple)
                        .shadow(color: .purple.opacity(0.7), radius: 22)
                    Text("КОСМИЧЕСКИЕ ШАХМАТЫ")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .tracking(3.2)
                        .foregroundStyle(.white.opacity(0.68))
                    Text("Твой следующий ход")
                        .font(.system(size: 29, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Выбери настройки. По нажатию кнопки ты сразу перейдёшь к большой игровой доске.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.68))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 22)
                FeatureCategoryLink(group: "Шахматы", title: "Инструменты шахматиста", icon: "crown.fill", tint: .purple)

                VStack(spacing: 13) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Сложность").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Picker("Сложность", selection: $difficulty) {
                                ForEach(1...10, id: \.self) { level in
                                    Text("\(level) · \(difficultyName(level))").tag(level)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Твои фигуры").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Picker("Ваш цвет", selection: $playerColor) {
                                Text("Белые").tag(ChessColor.white)
                                Text("Чёрные").tag(ChessColor.black)
                            }
                            .pickerStyle(.segmented)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text("Оформление доски").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 9) {
                                ForEach(ChessBoardTheme.allCases) { option in
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.22)) { theme = option }
                                    } label: {
                                        ChessThemePreview(theme: option, selected: theme == option)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Тема доски: \(option.rawValue)")
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    HStack {
                        Text("Фигуры").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Picker("Стиль фигур", selection: $pieceStyle) {
                            ForEach(ChessPieceStyle.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    HStack(spacing: 12) {
                        Toggle(isOn: $audio.musicEnabled) { Label("Музыка", systemImage: "music.note") }
                        Toggle(isOn: $audio.soundsEnabled) { Label("Звуки", systemImage: "waveform") }
                    }
                    .font(.caption.weight(.medium))

                    if UserDefaults.standard.data(forKey: "schoolplanner.chess.activeSession.v2") != nil {
                        Button(action: resumeSavedSession) {
                            Label("Продолжить сохранённую партию", systemImage: "arrow.uturn.forward")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .foregroundStyle(.white)
                                .background(Color.cyan.opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(Color.cyan.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(PressScaleButtonStyle())
                    }

                    Button(action: startGame) {
                        HStack(spacing: 11) {
                            Image(systemName: "play.fill").font(.headline.weight(.bold))
                            Text("Начать игру").font(.headline.weight(.bold))
                            Spacer()
                            Image(systemName: "arrow.right").font(.headline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 17)
                        .background(
                            LinearGradient(colors: [Color(red: 0.48, green: 0.27, blue: 0.94),
                                                    Color(red: 0.20, green: 0.48, blue: 0.96)],
                                           startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(.white.opacity(0.26), lineWidth: 1))
                        .shadow(color: .purple.opacity(0.35), radius: 18, y: 7)
                    }
                    .buttonStyle(PressScaleButtonStyle())
                }
                .padding(17)
                .liquidGlassSurface(cornerRadius: 26, tint: .purple)
                .padding(.horizontal, 16)

                Text("10 минут каждому · музыка и звуки настраиваются отдельно")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.48))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                Spacer(minLength: 22)
            }
            .frame(maxWidth: .infinity, minHeight: proxy.size.height, maxHeight: proxy.size.height)
            .background(ChessNightBackground())
        }
    }

    private func setupPicker<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    /// Большая неподвижная доска занимает основную часть экрана.
    /// Часы, статус и действия собраны в компактную панель под ней.
    private var gameContent: some View {
        GeometryReader { proxy in
            let boardSide = max(150, min(proxy.size.width - 6, min(620, proxy.size.height - 176)))

            VStack(spacing: 7) {
                chessBoard
                    .frame(width: boardSide, height: boardSide)
                    .layoutPriority(2)

                VStack(spacing: 6) {
                    HStack(spacing: 7) {
                        clockCard(title: "КОМПЬЮТЕР", seconds: playerColor == .white ? blackSeconds : whiteSeconds,
                                  active: position.turn != playerColor && !gameOver,
                                  color: playerColor.opposite)
                            .frame(maxWidth: .infinity)
                        clockCard(title: "ВЫ", seconds: playerColor == .white ? whiteSeconds : blackSeconds,
                                  active: position.turn == playerColor && !gameOver,
                                  color: playerColor)
                            .frame(maxWidth: .infinity)
                    }

                    moveStatusCard
                        .frame(maxWidth: .infinity)

                    gameControls

                    if gameOver && !showMateAnnouncement {
                        Text(flagFallen == nil ? position.status(using: legalCache, repetitionCount: repetitionCount) : "Время вышло. Победили \(flagFallen == .white ? "чёрные" : "белые")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 6)
                .frame(maxWidth: max(260, boardSide - 30))
                .liquidGlassSurface(cornerRadius: 21, tint: Color(red: 0.38, green: 0.48, blue: 0.98))
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 3)
            .padding(.top, 3)
            .padding(.bottom, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chessBoard: some View {
        let targets = Set(legalCache.lazy.filter { $0.from == selected }.map(\.to))
        return Chess3DBoardView(
            position: position,
            playerColor: playerColor,
            theme: theme,
            pieceStyle: pieceStyle,
            selected: selected,
            targets: targets,
            lastMove: lastMove,
            hintMove: hintMove,
            onSquareTap: tapSquare
        )
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .background(Color.clear)
        .shadow(color: theme.frameHighlight.opacity(0.20), radius: 18, x: 0, y: 8)
        .accessibilityLabel("Большая трёхмерная шахматная доска в космическом пространстве")
    }

    private var moveStatusCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: "info.circle.fill").foregroundStyle(Color.cyan)
                Text(thinking ? "Компьютер обдумывает ход…" : (position.turn == .white ? "Ход белых" : "Ход чёрных"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if thinking { ProgressView().controlSize(.small) }
                if !moveLog.isEmpty {
                    ShareLink(item: gameMoveRecord) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.cyan)
                            .frame(width: 32, height: 30)
                            .background(Color.cyan.opacity(0.12), in: Circle())
                    }
                    .accessibilityLabel("Поделиться записью ходов")
                    .buttonStyle(.plain)
                }
            }
            if !moveLog.isEmpty {
                Text(moveLog.suffix(8).joined(separator: "    "))
                    .font(.caption.monospaced().weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(position.status(using: legalCache, repetitionCount: repetitionCount))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
    }

    private var gameControls: some View {
        HStack(spacing: 6) {
            compactGameButton(title: "Назад", symbol: "arrow.uturn.backward",
                              tint: .cyan, isEnabled: history.count >= 2 && !thinking) {
                undo()
            }
            compactGameButton(title: "Подсказка", symbol: "lightbulb",
                              tint: .purple, isEnabled: humanTurn) {
                requestHint()
            }
            compactGameButton(title: "Новая", symbol: "arrow.clockwise",
                              tint: .blue, isEnabled: true) {
                resetAndContinue()
            }
        }
    }

    private func compactGameButton(
        title: String,
        symbol: String,
        tint: Color,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .frame(maxWidth: .infinity)
                .frame(height: 31)
                .foregroundStyle(Color.white.opacity(isEnabled ? 0.96 : 0.42))
                .background(Color.white.opacity(isEnabled ? 0.085 : 0.035), in: Capsule())
                .overlay(Capsule().stroke(tint.opacity(isEnabled ? 0.42 : 0.16), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    private func clockCard(title: String, seconds: Int, active: Bool, color: ChessColor) -> some View {
        HStack(spacing: 7) {
            ZStack {
                Circle().fill(color == .white
                    ? LinearGradient(colors: [.white, Color(red: 0.78, green: 0.75, blue: 0.68)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    : LinearGradient(colors: [Color(red: 0.35, green: 0.39, blue: 0.49), Color(red: 0.025, green: 0.035, blue: 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().stroke(Color.white.opacity(0.54), lineWidth: 1)
                Image(systemName: color == playerColor ? "person.fill" : "cpu.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(color == .white ? Color(red: 0.20, green: 0.22, blue: 0.28) : .white)
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title == "КОМПЬЮТЕР" ? "КОМП." : "ВЫ")
                    .font(.system(size: 9, weight: .bold)).tracking(0.25).lineLimit(1)
                Text(color == .white ? "Светлые" : "Тёмные")
                    .font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 1)
            Text(timeText(seconds))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(seconds <= 30 ? Color.red : Color.primary)
            if active {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                    .shadow(color: .green.opacity(0.75), radius: 5)
                    .symbolEffect(.pulse, options: .repeating)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
    }

    private func timeText(_ seconds: Int) -> String {
        String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
    }

    private func runClock() async {
        guard gameStarted else { return }
        while !Task.isCancelled && gameStarted && !gameOver {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, gameStarted, !gameOver else { break }
            if position.turn == .white {
                if whiteSeconds <= 1 { whiteSeconds = 0; flagFallen = .white }
                else { whiteSeconds -= 1 }
            } else {
                if blackSeconds <= 1 { blackSeconds = 0; flagFallen = .black }
                else { blackSeconds -= 1 }
            }
        }
    }

    private func archiveCompletedGame() {
        guard !archivedCurrentGame, !moveLog.isEmpty else { return }
        let result: String
        let detail: String

        if let flagFallen {
            result = flagFallen == playerColor ? "Поражение" : "Победа"
            detail = "Истекло время"
        } else if legalCache.isEmpty {
            if position.inCheck(position.turn) {
                result = position.turn.opposite == playerColor ? "Победа" : "Поражение"
                detail = "Мат"
            } else {
                result = "Ничья"
                detail = "Пат"
            }
        } else if repetitionCount >= 3 {
            result = "Ничья"
            detail = "Троекратное повторение позиции"
        } else if position.halfmove >= 100 {
            result = "Ничья"
            detail = "Правило 50 ходов"
        } else {
            result = "Ничья"
            detail = "Недостаточно материала"
        }

        let game = ChessSavedGame(
            date: Date(),
            playerColor: playerColor == .white ? "Белые" : "Чёрные",
            difficulty: difficulty,
            result: result,
            detail: detail,
            moves: moveLog,
            positions: history.map { $0.fenString }
        )
        gameArchive.save(game)
        archivedCurrentGame = true
        UserDefaults.standard.removeObject(forKey: "schoolplanner.chess.activeSession.v2")
    }

    private func startGame() {
        resetPosition()
        withAnimation(.spring(response: 0.52, dampingFraction: 0.88)) {
            gameStarted = true
        }
        clockRunID = UUID()
        audio.start()
        saveSessionIfNeeded()
        startBotIfNeeded()
    }

    private func resetPosition() {
        botTaskID = UUID()
        botComputation?.cancel()
        botComputation = nil
        hintComputation?.cancel()
        hintComputation = nil
        thinking = false
        position = .initial
        legalCache = position.legalMoves()
        history = [position]
        repetitionKeys = [position.repetitionKey]
        selected = nil
        lastMove = nil
        hintMove = nil
        promotionChoices = []
        moveLog = []
        archivedCurrentGame = false
        whiteSeconds = 600
        blackSeconds = 600
        flagFallen = nil
        showMateAnnouncement = false
        clockRunID = UUID()
        UserDefaults.standard.removeObject(forKey: "schoolplanner.chess.activeSession.v2")
    }

    private func resetAndContinue() {
        resetPosition()
        startBotIfNeeded()
    }

    private func leaveGame() {
        botTaskID = UUID()
        botComputation?.cancel()
        botComputation = nil
        hintComputation?.cancel()
        hintComputation = nil
        thinking = false
        saveSessionIfNeeded()
        gameStarted = false
        promotionChoices = []
        showMateAnnouncement = false
        audio.start()
    }

    private func saveSessionIfNeeded() {
        guard gameStarted, !gameOver, history.count > 1 else { return }
        let snapshot = ChessSessionSnapshot(
            positions: history.map(\.fenString),
            moves: moveLog,
            playerColor: playerColor.rawValue,
            difficulty: difficulty,
            theme: theme.rawValue,
            pieceStyle: pieceStyle.rawValue,
            whiteSeconds: whiteSeconds,
            blackSeconds: blackSeconds
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: "schoolplanner.chess.activeSession.v2")
    }

    private func resumeSavedSession() {
        guard let data = UserDefaults.standard.data(forKey: "schoolplanner.chess.activeSession.v2"),
              let snapshot = try? JSONDecoder().decode(ChessSessionSnapshot.self, from: data),
              !snapshot.positions.isEmpty,
              let restored = snapshot.positions.compactMap({ ChessPosition(fenString: $0) }).last else { return }
        let restoredHistory = snapshot.positions.compactMap { ChessPosition(fenString: $0) }
        guard restoredHistory.count == snapshot.positions.count,
              restoredHistory.count == snapshot.moves.count + 1 else { return }
        botTaskID = UUID()
        botComputation?.cancel()
        hintComputation?.cancel()
        history = restoredHistory
        position = restored
        legalCache = restored.legalMoves()
        repetitionKeys = restoredHistory.map(\.repetitionKey)
        moveLog = snapshot.moves
        playerColor = ChessColor(rawValue: snapshot.playerColor) ?? .white
        difficulty = min(10, max(1, snapshot.difficulty))
        theme = ChessBoardTheme(rawValue: snapshot.theme) ?? .classic
        pieceStyle = ChessPieceStyle(rawValue: snapshot.pieceStyle) ?? .ivory
        whiteSeconds = max(0, snapshot.whiteSeconds)
        blackSeconds = max(0, snapshot.blackSeconds)
        selected = nil
        lastMove = nil
        hintMove = nil
        flagFallen = nil
        archivedCurrentGame = false
        gameStarted = true
        clockRunID = UUID()
        audio.start()
        startBotIfNeeded()
    }

    private func tapSquare(_ square: Int) {
        guard humanTurn else { return }
        if let from = selected {
            let choices = legal.filter { $0.from == from && $0.to == square }
            if choices.count > 1 {
                promotionChoices = choices
                return
            }
            if let move = choices.first { makeMove(move); return }
        }
        if let piece = position.board[square], piece.color == playerColor {
            withAnimation(.easeInOut(duration: 0.14)) { selected = selected == square ? nil : square }
        } else {
            selected = nil
        }
    }

    private func makeMove(_ move: ChessMove) {
        guard humanTurn else { return }
        hintComputation?.cancel()
        hintComputation = nil
        let captured = position.board[move.to] != nil || move.enPassant
        moveLog.append("\(squareName(move.from))\(captured ? "×" : "–")\(squareName(move.to))")
        withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
            position = position.applying(move)
            legalCache = position.legalMoves()
            history.append(position)
            repetitionKeys.append(position.repetitionKey)
            lastMove = move
            selected = nil
            hintMove = nil
            promotionChoices = []
        }
        if captured { audio.capture() } else { audio.move() }
        saveSessionIfNeeded()
        announceCheckmateIfNeeded()
        startBotIfNeeded()
    }

    private func startBotIfNeeded() {
        guard gameStarted, position.turn != playerColor, !gameOver, !thinking else { return }
        thinking = true
        let snapshot = position
        let level = difficulty
        botComputation?.cancel()
        let taskID = UUID()
        botTaskID = taskID
        botComputation = Task.detached(priority: .userInitiated) {
            // Пауза перед поиском создаёт ощущение обдумывания, а отмена
            // не позволяет продолжать вычисление после ухода с экрана.
            let thinkingDelay = UInt64(550_000_000 + level * 45_000_000)
            do { try await Task.sleep(nanoseconds: thinkingDelay) }
            catch { return }
            guard !Task.isCancelled else { return }
            let move = ChessEngine.bestMove(in: snapshot, level: level)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard self.botTaskID == taskID else { return }
                defer {
                    self.botComputation = nil
                    self.thinking = false
                }
                if let move, self.position == snapshot, self.gameStarted {
                    let captured = self.position.board[move.to] != nil || move.enPassant
                    self.moveLog.append("\(self.squareName(move.from))\(captured ? "×" : "–")\(self.squareName(move.to))")
                    withAnimation(.spring(response: 0.40, dampingFraction: 0.78)) {
                        self.position = self.position.applying(move)
                        self.legalCache = self.position.legalMoves()
                        self.history.append(self.position)
                        self.repetitionKeys.append(self.position.repetitionKey)
                        self.lastMove = move
                    }
                    if captured { self.audio.capture() } else { self.audio.move() }
                    self.saveSessionIfNeeded()
                    self.announceCheckmateIfNeeded()
                }
            }
        }
    }

    private func announceCheckmateIfNeeded() {
        guard legalCache.isEmpty, position.inCheck(position.turn), !showMateAnnouncement else { return }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.78)) { showMateAnnouncement = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1025)
    }

    private func undo() {
        guard history.count > 1, !thinking else { return }
        botTaskID = UUID()
        hintComputation?.cancel()
        hintComputation = nil
        history.removeLast()
        if repetitionKeys.count > 1 { repetitionKeys.removeLast() }
        if !moveLog.isEmpty { moveLog.removeLast() }
        if history.count > 1 {
            history.removeLast()
            if repetitionKeys.count > 1 { repetitionKeys.removeLast() }
            if !moveLog.isEmpty { moveLog.removeLast() }
        }
        position = history.last ?? .initial
        legalCache = position.legalMoves()
        selected = nil
        lastMove = nil
        hintMove = nil
        startBotIfNeeded()
    }

    private func requestHint() {
        let snapshot = position
        let level = min(7, max(3, difficulty))
        hintMove = nil
        hintComputation?.cancel()
        hintComputation = Task.detached(priority: .utility) {
            let move = ChessEngine.bestMove(in: snapshot, level: level)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard self.position == snapshot, self.gameStarted, let move else { return }
                self.hintMove = move
                self.hintComputation = nil
            }
        }
    }

    private func squareName(_ square: Int) -> String {
        "\(String(UnicodeScalar(97 + square % 8)!))\(8 - square / 8)"
    }

    private func promotionTitle(_ kind: ChessKind?) -> String {
        switch kind {
        case .queen: "Ферзь"
        case .rook: "Ладья"
        case .bishop: "Слон"
        case .knight: "Конь"
        default: "Фигура"
        }
    }

    private func difficultyName(_ level: Int) -> String {
        ["Учебный", "Очень лёгкий", "Лёгкий", "Ниже среднего", "Средний", "Уверенный", "Сильный", "Очень сильный", "Мастер", "Эксперт"][level - 1]
    }
}
