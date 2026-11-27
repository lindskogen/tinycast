import Darwin

/// Reads processes and their listeners from the kernel, never from a rewritable argv[0].
enum ProcessSweep {
    /// The reader's own processes, the only ones a signal from Tinycast could reach.
    nonisolated static func reading(excluding ownPID: Int32) -> ProcessReading {
        let takenAt = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let samples = kernelProcesses(owner: getuid()).compactMap { info -> ProcessSample? in
            let pid = info.kp_proc.p_pid
            guard pid > 0, pid != ownPID, Int32(info.kp_proc.p_stat) != SZOMB,
                let path = executablePath(pid)
            else { return nil }
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { return nil }
            return ProcessSample(
                identity: ProcessIdentity(pid: pid, startedAt: startedAt(info)), path: path,
                cpuNanoseconds: nanoseconds(ticks: usage.ri_user_time &+ usage.ri_system_time),
                memoryBytes: Int64(clamping: usage.ri_phys_footprint))
        }
        return ProcessReading(samples: samples, takenAtNanoseconds: takenAt)
    }

    /// Per process, as the kernel's list hides others' sockets; as root, a nil owner reads all.
    nonisolated static func ports(excluding ownPID: Int32, owner: uid_t?) -> [ListeningPort] {
        var users: [uid_t: String] = [:]
        let sockets = kernelProcesses(owner: owner).flatMap { info -> [ListeningPort] in
            let pid = info.kp_proc.p_pid
            guard pid > 0, pid != ownPID, let path = executablePath(pid) else { return [] }
            let found = listeners(pid)
            guard !found.isEmpty else { return [] }
            let identity = ProcessIdentity(pid: pid, startedAt: startedAt(info))
            let uid = info.kp_eproc.e_ucred.cr_uid
            let user = users[uid] ?? userName(uid)
            users[uid] = user
            return found.map {
                ListeningPort(
                    identity: identity, port: $0.port, address: $0.address, path: path, uid: uid, user: user)
            }
        }
        return ListeningPort.merged(sockets)
    }

    /// Nil once the pid has exited.
    nonisolated static func startedAt(_ pid: Int32) -> UInt64? {
        kernelProcess(pid).map(startedAt)
    }

    // MARK: - Kernel

    nonisolated private static func kernelProcess(_ pid: Int32) -> kinfo_proc? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        // A pid that no longer exists still succeeds, only with nothing written.
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }

    nonisolated private static func kernelProcesses(owner: uid_t?) -> [kinfo_proc] {
        var mib: [Int32] =
            owner.map { [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: $0)] }
            ?? [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        let stride = MemoryLayout<kinfo_proc>.stride
        // The table can grow between measuring and reading it, so a short read is retried.
        for _ in 0..<3 {
            var size = 0
            guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0 else { return [] }
            var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
            size = processes.count * stride
            if sysctl(&mib, UInt32(mib.count), &processes, &size, nil, 0) == 0 {
                return Array(processes.prefix(size / stride))
            }
            guard errno == ENOMEM else { return [] }
        }
        return []
    }

    nonisolated private static func startedAt(_ info: kinfo_proc) -> UInt64 {
        let start = info.kp_proc.p_un.__p_starttime
        return UInt64(max(start.tv_sec, 0)) * 1_000_000 + UInt64(max(start.tv_usec, 0))
    }

    nonisolated private static func executablePath(_ pid: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(bytes: buffer.prefix(Int(length)), encoding: .utf8)
    }

    nonisolated private static func userName(_ uid: uid_t) -> String {
        var entry = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: 1024)
        guard getpwuid_r(uid, &entry, &buffer, buffer.count, &result) == 0, result != nil,
            let name = entry.pw_name
        else { return "uid \(uid)" }
        return String(cString: name)
    }

    // MARK: - Sockets

    nonisolated private static func listeners(_ pid: Int32) -> [(port: Int, address: String)] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        // Descriptors can open between measuring and listing, so the buffer has room to spare.
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)
        let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &descriptors, Int32(descriptors.count * stride))
        guard filled > 0 else { return [] }
        return descriptors.prefix(Int(filled) / stride).compactMap { descriptor in
            guard descriptor.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) else { return nil }
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size,
                info.psi.soi_kind == SOCKINFO_TCP, info.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN
            else { return nil }
            let endpoint = info.psi.soi_proto.pri_tcp.tcpsi_ini
            let port = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: endpoint.insi_lport)))
            return port > 0 ? (port, localAddress(endpoint)) : nil
        }
    }

    /// "*" when bound to every interface, else the address in its usual notation.
    nonisolated private static func localAddress(_ endpoint: in_sockinfo) -> String {
        endpoint.insi_vflag & UInt8(INI_IPV6) != 0
            ? format(AF_INET6, endpoint.insi_laddr.ina_6)
            : format(AF_INET, endpoint.insi_laddr.ina_46.i46a_addr4)
    }

    nonisolated private static func format<Address>(_ family: Int32, _ address: Address) -> String {
        withUnsafeBytes(of: address) { bytes in
            guard bytes.contains(where: { $0 != 0 }) else { return "*" }
            var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            return text.withUnsafeMutableBufferPointer { buffer in
                guard inet_ntop(family, bytes.baseAddress, buffer.baseAddress, socklen_t(buffer.count)) != nil
                else { return "*" }
                return String(cString: buffer.baseAddress!)
            }
        }
    }

    /// Rusage counts CPU time in Mach ticks, which are not nanoseconds on Apple silicon.
    nonisolated private static let nanosecondsPerTick: Double = {
        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom != 0 else { return 1 }
        return Double(timebase.numer) / Double(timebase.denom)
    }()

    nonisolated private static func nanoseconds(ticks: UInt64) -> UInt64 {
        UInt64(Double(ticks) * nanosecondsPerTick)
    }
}
