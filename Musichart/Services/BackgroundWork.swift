import BackgroundTasks
import UIKit

/// Permite que la descarga siga con la app en segundo plano. iOS muestra el avance en una
/// actividad en vivo y desde ahí también se puede detener.
@MainActor
final class BackgroundWork {
    var onExpire: () -> Void = {}

    private var isActive = false
    private var task: BGContinuedProcessingTask?
    private var extraTime = UIBackgroundTaskIdentifier.invalid

    func begin(count: Int) {
        isActive = true
        let prefix = "\(Bundle.main.bundleIdentifier ?? "app.musichart.ios").descarga."
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        guard permitted?.contains(prefix + "*") == true else {
            askForExtraTime()
            return
        }
        let id = prefix + UUID().uuidString
        let accepted = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
            MainActor.assumeIsolated { self?.attach(task) }
        }
        let request = BGContinuedProcessingTaskRequest(
            identifier: id,
            title: "Descargando música",
            subtitle: count == 1 ? "1 canción" : "\(count) canciones"
        )
        do {
            guard accepted else { throw CocoaError(.featureUnsupported) }
            try BGTaskScheduler.shared.submit(request)
        } catch {
            askForExtraTime()
        }
    }

    func update(done: Int, total: Int, fraction: Double) {
        guard let task, total > 0 else { return }
        task.progress.completedUnitCount = Int64(fraction * 1000)
        task.updateTitle("Descargando música", subtitle: "\(min(done + 1, total)) de \(total)")
    }

    func end(success: Bool) {
        isActive = false
        task?.setTaskCompleted(success: success)
        task = nil
        releaseExtraTime()
    }

    private func attach(_ started: BGTask) {
        guard isActive, let started = started as? BGContinuedProcessingTask else {
            started.setTaskCompleted(success: true)
            return
        }
        task = started
        started.progress.totalUnitCount = 1000
        started.expirationHandler = { [weak self] in
            Task { @MainActor in self?.expire() }
        }
    }

    private func expire() {
        onExpire()
        end(success: false)
    }

    /// Alternativa si el sistema no acepta la tarea: unos segundos más para terminar lo que está en curso.
    private func askForExtraTime() {
        releaseExtraTime()
        extraTime = UIApplication.shared.beginBackgroundTask { [weak self] in
            MainActor.assumeIsolated { self?.releaseExtraTime() }
        }
    }

    private func releaseExtraTime() {
        guard extraTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extraTime)
        extraTime = .invalid
    }
}
