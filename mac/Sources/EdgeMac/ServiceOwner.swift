import Darwin
import Foundation

/// Runs the service bundled inside this app, speaking the owner side of its private
/// control channel (`DesktopOwnerCommand`): fd 0 is a pipe whose closing tells the service its owner
/// is gone, fd 3 a socket carrying JSON lines. The service refuses to run without an owner.
final class ServiceOwner: @unchecked Sendable {
    private let resources = Bundle.main.resourcePath ?? ""
    private var pid: pid_t = 0
    private var lifeline: Int32 = -1
    private var control: FileHandle?
    private var buffer = Data()

    var isRunning: Bool { pid > 0 && waitpid(pid, nil, WNOHANG) == 0 }

    func start() throws {
        let binary = resources + "/magnitude-service"
        guard FileManager.default.isExecutableFile(atPath: binary) else {
            throw ServiceError(message: "This copy of Edge is missing its service. Install it again.")
        }
        var pipeEnds: [Int32] = [0, 0], sockets: [Int32] = [0, 0]
        guard pipe(&pipeEnds) == 0, socketpair(AF_UNIX, SOCK_STREAM, 0, &sockets) == 0 else {
            throw ServiceError(message: "Could not create the service's control channel.")
        }
        for descriptor in [pipeEnds[1], sockets[0]] { _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        // On a Mac that never ran Edge the folder is missing, and the spawn fails to open the log.
        let logs = NSHomeDirectory() + "/.magnitude/logs"
        try FileManager.default.createDirectory(
            atPath: logs, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let log = logs + "/service.log"
        posix_spawn_file_actions_adddup2(&actions, pipeEnds[0], 0)
        posix_spawn_file_actions_addopen(&actions, 1, log, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        posix_spawn_file_actions_adddup2(&actions, 1, 2)
        posix_spawn_file_actions_adddup2(&actions, sockets[1], 3)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attributes, 0)

        var environment = ProcessInfo.processInfo.environment
        environment["MAGNITUDE_NATIVE_HOST"] = resources + "/desktop-host.node"
        let arguments = [binary, "serve", "--data-dir", NSHomeDirectory() + "/.magnitude", "--port", "10100"]
        let argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        let envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }

        var child: pid_t = 0
        let status = posix_spawn(&child, binary, &actions, &attributes, argv, envp)
        close(pipeEnds[0]); close(sockets[1])
        guard status == 0 else {
            close(pipeEnds[1]); close(sockets[0])
            throw ServiceError(message: "Could not start the service: \(String(cString: strerror(status)))")
        }
        pid = child
        lifeline = pipeEnds[1]
        let handle = FileHandle(fileDescriptor: sockets[0], closeOnDealloc: true)
        control = handle
        handle.readabilityHandler = { [weak self] handle in self?.receive(handle.availableData) }
    }

    private func send(_ tag: String) {
        try? control?.write(contentsOf: Data("{\"_tag\":\"\(tag)\"}\n".utf8))
    }

    private func receive(_ data: Data) {
        if data.isEmpty { control?.readabilityHandler = nil; return }
        buffer.append(data)
        while let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<end]
            buffer.removeSubrange(buffer.startIndex...end)
            guard let event = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
            switch event["_tag"] as? String {
            case "Booted": send("Start")
            case "Health":
                let state = (event["health"] as? [String: Any])?["state"] as? [String: Any]
                if state?["_tag"] as? String == "Stopping" { send("StoppingObserved") }
            default: break  // Owner requests (updates, login items) are the Electron app's job.
            }
        }
    }

    /// Asks the service to stop and waits for it, so no engine is left holding memory.
    func stop() {
        guard isRunning else { return }
        send("Shutdown")
        for _ in 0..<100 where isRunning { usleep(100_000) }
        if isRunning { kill(-pid, SIGTERM) }
        close(lifeline)
        pid = 0
    }
}
