import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("NeuralScene · Gate 2")
                .font(.headline)
            RendererView()
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)
            Text("512 × 288 offscreen render → deterministic Metal compute → preview")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            ParallelEvidenceOverlay(status: ParallelEvidenceStatus(taskID: "unbound", state: .notRun, evidenceDigest: nil))
            Text("Check Xcode device logs for Gate 2 validation results.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical)
    }
}
