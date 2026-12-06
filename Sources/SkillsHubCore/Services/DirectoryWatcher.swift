import Darwin
import Foundation

/// Watches a set of filesystem directories via `DispatchSource` and fires a debounced callback on changes.
public final class DirectoryWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.skillshub.directory-watcher", qos: .utility)
    private var sources: [DispatchSourceFileSystemObject] = []
    private var debounceWorkItem: DispatchWorkItem?
    private let debounceInterval: TimeInterval
    private let onChange: @Sendable () -> Void

    public init(
        debounceInterval: TimeInterval = 0.3,
        onChange: @escaping @Sendable () -> Void
    ) {
        self.debounceInterval = debounceInterval
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    public func watch(directories: [URL]) {
        queue.async { [weak self] in
            self?.rebuildWatchers(for: directories)
        }
    }

    public func stop() {
        queue.async { [weak self] in
            self?.tearDownSources()
            self?.debounceWorkItem?.cancel()
            self?.debounceWorkItem = nil
        }
    }

    private func rebuildWatchers(for directories: [URL]) {
        tearDownSources()

        let uniquePaths = Set(directories.map { $0.standardizedFileURL.path })
        for path in uniquePaths {
            let fd = open(path, O_EVTONLY)
            guard fd >= 0 else { continue }

            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .delete, .rename, .attrib],
                queue: queue
            )

            source.setEventHandler { [weak self] in
                self?.scheduleDebouncedNotification()
            }

            source.setCancelHandler {
                close(fd)
            }

            source.resume()
            sources.append(source)
        }
    }

    private func tearDownSources() {
        for source in sources {
            source.cancel()
        }
        sources.removeAll()
    }

    private func scheduleDebouncedNotification() {
        debounceWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.onChange()
        }
        debounceWorkItem = workItem
        queue.asyncAfter(deadline: .now() + debounceInterval, execute: workItem)
    }
}
