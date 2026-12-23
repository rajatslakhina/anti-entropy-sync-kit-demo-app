import AntiEntropySync
import AntiEntropySyncUI
import Foundation
import SwiftUI

/// The demo app owns the replica's configuration: the tree shape both sides must share, the
/// per-request and per-pass limits, and the sample corpus the in-memory server starts with.
/// `AntiEntropySyncUI` supplies the console view, its model, the scenarios and the fault
/// injection that run on top of these settings.
@main
struct DemoApp: App {
    @State private var model = ReplicaConsoleModel(
        corpus: SampleCorpus(articles: 400, chunksPerArticle: 10, seed: 2026),
        shape: .standard,
        configuration: ReconcilerConfiguration(
            maxPathsPerRequest: 1_024,
            maxRecordsPerRequest: 64,
            maxRecordsPerPass: 10_000,
            maxRestarts: 3
        )
    )

    var body: some Scene {
        WindowGroup {
            ReplicaConsoleView(model: model)
                .task { await runLaunchScenario() }
        }
    }

    /// Runs the scenario named by `-scenario <name>` (default `reembed`). `-thenChangeServer`
    /// and `-thenSync` then call the same model methods as the Change server and Sync buttons,
    /// in that order, so a launch script can exercise them. Finally it writes
    /// `scenario-done.txt` into the app's Documents folder so the script can tell the run
    /// finished and how.
    @MainActor
    private func runLaunchScenario() async {
        let arguments = ProcessInfo.processInfo.arguments
        var scenario = ReplicaConsoleModel.Scenario.reembed
        if let flag = arguments.firstIndex(of: "-scenario"), flag + 1 < arguments.count,
           let named = ReplicaConsoleModel.Scenario(rawValue: arguments[flag + 1]) {
            scenario = named
        }
        await model.run(scenario)
        if arguments.contains("-thenChangeServer") { await model.changeServer() }
        if arguments.contains("-thenSync") { await model.sync() }
        let outcome = model.passes.map(\.text).joined(separator: "\n")
        let marker = "scenario=\(scenario.rawValue)\nreplicaRoot=\(model.replicaRoot?.description ?? "-")\n"
            + "serverRoot=\(model.serverRoot?.description ?? "-")\n\(outcome)\n"
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? Data(marker.utf8).write(to: documents.appendingPathComponent("scenario-done.txt"))
        }
    }
}
