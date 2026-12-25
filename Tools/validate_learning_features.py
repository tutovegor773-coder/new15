#!/usr/bin/env python3
"""Static integration checks for the SchoolPlanner 10.39 learning workflows."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def read(path: str) -> str:
    file = ROOT / path
    if not file.is_file():
        raise SystemExit(f"Missing source file: {path}")
    return file.read_text(encoding="utf-8")

checks = {
    "Shared/Models.swift": [
        "enum NoteKind",
        "enum NotePriority",
        "var estimatedMinutes: Int",
        "decodeIfPresent(Int.self, forKey: .estimatedMinutes)",
        "decodeIfPresent(NoteKind.self, forKey: .kind)",
    ],
    "App/Notes.swift": [
        "Напомнить заранее",
        "autoScheduleUndatedNotes()",
        "existingTaskEnds.max()",
        "estimatedMinutes + 14",
        "Календарь заданий",
    ],
    "App/AppModel.swift": [
        "task-\\(note.id.uuidString)",
        "data.notificationsEnabled",
    ],
    "App/Study.swift": [
        "subject: String?",
        "topic: String?",
        "subjectTitle: String?",
        "topicTitle: String?",
        "subject: subjectTitle",
    ],
    "App/Views.swift": [
        "weeklyStats, goals",
        "WeeklyLearningStatsCard()",
        "DailyLearningGoalCard()",
    ],
    "App/FeatureCenter150.swift": [
        "SP150ExpressionEvaluator",
        "FlashcardStore.shared.add(front:",
        "estimatedMinutes: duration",
        "ChemistrySimulationView()",
        "examSubject: StudySubject = .math",
        "Сохранить результат в материалы",
        "estimatedMinutes: duration",
        "model.saveNote(",
    ],
    "App/LearningEcosystem.swift": [
        "func review(_ card: StudyFlashcard, quality: Int)",
        "var deckNames: [String]",
        "func captureVisiblePageJPEG() async -> Data?",
        "includeScreenshot ? await tab.captureVisiblePageJPEG() : nil",
        "static func testConnection(endpoint:",
        "static func setSelected(_ index: Int, in scene: SCNScene)",
        "static func setPlayback(paused: Bool, speed: Double, in scene: SCNScene)",
        "PhysicsExperimentVisualization(experiment:",
        "case .oscillations:",
        "case .wave:",
        "case .optics:",
        "case .magnetism:",
        "case .parallelCircuit:",
        "struct ChemistrySimulationView",
        "StudyRepeatedError",
        "private var repeatedErrors: [StudyRepeatedError]",
        "solarQuizOption(_ option: String)",
        "for attempt in store.attempts",
    ],
    "App/Chess.swift": [
        "var fenString: String",
        "positions: history.map { $0.fenString }",
        "static func forcedMateLine",
        "struct ChessTacticsView",
        "private func analyzeForcedMate()",
        "schoolplanner.chess.tactics.solved.v1",
    ],
}

for path, required in checks.items():
    source = read(path)
    missing = [token for token in required if token not in source]
    if missing:
        raise SystemExit(f"{path}: missing required implementation markers: " + ", ".join(missing))

# Guard key data migrations: new fields have defaults so prior local saves remain readable.
models = read("Shared/Models.swift")
if "kind = try c.decodeIfPresent(NoteKind.self, forKey: .kind) ?? .homework" not in models:
    raise SystemExit("Legacy Note migration for kind is missing.")
if "priority = try c.decodeIfPresent(NotePriority.self, forKey: .priority) ?? .normal" not in models:
    raise SystemExit("Legacy Note migration for priority is missing.")
if "estimatedMinutes = min(600, max(5, try c.decodeIfPresent(Int.self, forKey: .estimatedMinutes) ?? 30))" not in models:
    raise SystemExit("Legacy Note migration for estimated duration is missing.")

study = read("App/Study.swift")
if "subject = try c.decodeIfPresent(String.self, forKey: .subject)" not in study:
    raise SystemExit("Legacy StudyAttempt subject migration is missing.")
if "topic = try c.decodeIfPresent(String.self, forKey: .topic)" not in study:
    raise SystemExit("Legacy StudyAttempt topic migration is missing.")

project = read("project.yml")
if 'TARGETED_DEVICE_FAMILY: "1,2"' not in project:
    raise SystemExit("iPhone and iPad device families must both be targeted.")

eco = read("App/LearningEcosystem.swift")
chemistry_masses = [
    "case .water: 32",
    "case .ammonia: 2",
    "case .carbonDioxide, .magnesiumOxide: 32",
    "case .ironSulfide: 32.06",
]
if any(token not in eco for token in chemistry_masses):
    raise SystemExit("Chemistry model mass-balance coefficients are incorrect.")
if 'connectionStatus = "Проверка не прошла: \\(error.localizedDescription)"' not in eco:
    raise SystemExit("Tutor API connection errors are not surfaced correctly.")
if "Button { send() } label:" not in eco:
    raise SystemExit("Tutor send button must invoke the default question handler.")

feature = read("App/FeatureCenter150.swift")
related = feature.split("private var relatedLink: some View", 1)[1].split("private func runTool()", 1)[0]
if related.count('case "Естественные науки":') != 1:
    raise SystemExit("Science related-link switch contains duplicate cases.")

print("Learning features: cards, tutor, lab, chemistry, solar, chess, planning and migrations OK")
