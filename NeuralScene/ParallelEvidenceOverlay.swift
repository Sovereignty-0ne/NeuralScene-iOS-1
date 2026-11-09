import SwiftUI

/// Read-only evidence status received from the governed control plane.
/// It cannot authorize, trigger, or mutate a task.
public struct ParallelEvidenceStatus: Equatable, Sendable {
    public enum State: String, Sendable {
        case notRun = "NOT_RUN"
        case pass = "PASS"
        case fail = "FAIL"
        case blocked = "BLOCKED"
        case stale = "STALE"
    }

    public let taskID: String
    public let state: State
    public let evidenceDigest: String?

    public init(taskID: String, state: State, evidenceDigest: String?) {
        self.taskID = taskID
        self.state = state
        self.evidenceDigest = evidenceDigest
    }

    public var isPromotable: Bool {
        state == .pass && evidenceDigest?.count == 64
    }
}

/// Visual-only status panel. Promotion remains outside the iOS renderer.
public struct ParallelEvidenceOverlay: View {
    public let status: ParallelEvidenceStatus

    public init(status: ParallelEvidenceStatus) {
        self.status = status
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Parallel-12 Evidence")
                .font(.caption.weight(.semibold))
            Text("Task: \(status.taskID)")
                .font(.caption2)
            Text("Status: \(status.state.rawValue)")
                .font(.caption2.monospaced())
            if let digest = status.evidenceDigest {
                Text("SHA-256: \(digest)")
                    .font(.system(size: 9, design: .monospaced))
                    .lineLimit(2)
            }
            if !status.isPromotable {
                Text("Promotion disabled")
                    .font(.caption2.weight(.semibold))
            }
        }
        .padding(8)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}
