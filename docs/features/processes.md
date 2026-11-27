# Processes and ports

**Kill Process** lists the reader's own processes, busiest first, with their CPU, memory, PID and any
TCP ports they listen on. **Listening Ports** lists TCP listeners, one row per process and port: the
reader's own, or every account's once the root helper is allowed. On either screen ↵ quits the process (`SIGTERM`), ⌘↵ force quits it
(`SIGKILL`), and ⌘R sweeps again and re-sorts.

## Invariants

- **`Model/` stays Foundation-only.** Listener merging, the helper's signal policy and wire format, CPU
  measurement, row ordering, selection following and `ProcessQuery` are compiled by `ProcessTests`.
- **Names and paths come from the kernel**, never `ps`'s `comm`: that is `argv[0]`, which a process
  can rewrite (`ssh: … [mux]`) or leave relative. `ProcessSweep` reads `sysctl(KERN_PROC_UID)`,
  `proc_pidpath` and `proc_pid_rusage`.
- **CPU is a share of one core between two readings**, as Activity Monitor shows it. Rusage counts
  CPU time in Mach ticks, so it is converted with `mach_timebase_info` — on Apple silicon a tick is
  not a nanosecond. The first sweep of an open takes two readings 250 ms apart.
- **Memory is the physical footprint** (`ri_phys_footprint`), Activity Monitor's Memory column.
- **Kill Process lists only the reader's own processes**, which are the only ones a signal could reach.
  Tinycast leaves itself off — Quit Tinycast is its own command.
- **Listening Ports reads each process's sockets through libproc** (`PROC_PIDLISTFDS`, then
  `PROC_PIDFDSOCKETINFO`), as `lsof` does. Since macOS 27.2 the kernel-wide list `netstat` reads
  (`net.inet.tcp.pcblist_n`) shows an unprivileged caller only its own sockets, and unprivileged
  libproc reaches only the reader's processes.
- **Other accounts' listeners need root, so a root helper reads and quits them.** `ProcessHelper` is a
  launchd daemon in `Contents/Helpers`, registered through `SMAppService.daemon` from ⌘K's **Show
  Every Account's Ports**. It has two verbs: list every TCP listener, and signal one `ProcessIdentity`
  — only while that process listens on a TCP port, and never pid 1 (`ProcessHelperMessage.maySignal`).
  The reader's own processes are always signalled by Tinycast itself, never through the helper.
- **The helper trusts one peer, and every channel has its own job**, exactly as Power Mode's: the
  label is `<bundle id>.processes`, its plist is written by the same `project.yml` post-build script,
  and the `XPCListener` requires the app's signing identifier. `PrivilegedHelperClient` in `Platform/`
  is the app's side of both daemons.
- **Until the helper is approved, the reader's own listeners show.** Each open asks launchd whether
  the job is enabled, without registering it, and a helper that stops answering falls back to them.
- **A signal goes to the process that was shown, or to nothing.** Every row carries a
  `ProcessIdentity` — pid and start time — and `ProcessSignalRunner` re-reads the start time before
  `kill(2)`, so a pid reused since the sweep is never signalled.
- **The list is live while visible and cleared on every open.** `ProcessSession.keepCurrent` runs in
  the screen's `.task(id: vm.isVisible)`, sweeping every 2 seconds, and ends when the palette hides or
  the screen changes. A sweep that lands after a newer one, or after a reset, is dropped.
- **Rows keep their places between sweeps.** A refresh updates numbers in place, drops exited
  processes and appends new ones; only an open or ⌘R sorts by load again. When rows change under the
  reader, `RowFollowing` keeps the highlight on the same row, or on the one that took its place.
- **A quit row goes at once**, and a sweep follows half a second later, so a process that ignored
  `SIGTERM` comes back rather than staying hidden.
- **No confirmation**, as in Raycast: the rows are the reader's own processes, and a refused signal
  reports why in the pill.

## Layout

| Path | Role |
| --- | --- |
| `Model/RunningProcess.swift` | `ProcessIdentity`, samples and readings, CPU measurement, ordering, `ProcessPath` |
| `Model/ListeningPort.swift` | One listener, and the merge of IPv4 and IPv6 sockets into one row |
| `Model/ProcessHelperMessage.swift` | The helper's requests and replies, its label, and its signal policy |
| `Model/ProcessQuery.swift` | A name, a PID, or a port — `3000` or `:3000` |
| `Model/RowFollowing.swift` | Where the highlight goes when rows change |
| `Service/ProcessSweep.swift` | The kernel and libproc reads, and a pid's start time; the helper runs it too |
| `Helper/ProcessHelper.swift` | The root daemon |
| `Service/ProcessSession.swift` | The live sweep loop and its rows, shared by both screens |
| `Service/ProcessSignalRunner.swift` | `kill(2)`, guarded by the process's identity |
| `UI/ProcessCoordinator.swift` | Reset on open, reload, quit (locally or via the helper), approval, copy, reveal, browser |
| `UI/ProcessListHost.swift` | Runs the sweep while visible and follows the selection |
| `UI/ProcessesScreen.swift`, `UI/PortsScreen.swift` | The two palette screens |

A process inside an app bundle wears the outermost app's icon, so a helper nested in a framework still
shows the app it belongs to. Typing a port on Kill Process finds the process listening on it.
