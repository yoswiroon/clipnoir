#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    printf 'Usage: make install [INSTALL_DIR=/Applications]\n' >&2
    exit 1
fi

install_dir=$(CDPATH= cd -P -- "$1" && pwd -P)
final="${install_dir%/}/Clipnoir.app"
work=$(mktemp -d "${install_dir%/}/.Clipnoir.install.XXXXXX")
app="$work/Clipnoir.app"
previous="$work/previous/Clipnoir.app"
cleanup() {
    if [[ ! -e "$final" && ! -L "$final" && ( -e "$previous" || -L "$previous" ) ]]; then
        mv -f "$previous" "$install_dir/" || return 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

ditto build/Clipnoir.app "$app"
codesign --verify --deep --strict "$app"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw -expect string "$plist")
build=$(plutil -extract CFBundleVersion raw -expect string "$plist")

# Inspect the kernel's executable path and raw argv without printing either.
stopped=$(swift -swift-version 6 -module-cache-path "$work/module-cache" - "$final/Contents/MacOS/Clipnoir" <<'SWIFT'
import Darwin
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

func processIDs() -> [pid_t] {
    let count = proc_listallpids(nil, 0)
    guard count > 0 else { fail("Could not list processes.") }
    var pids = [pid_t](repeating: 0, count: Int(count) + 32)
    while true {
        let found = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard found > 0 else { fail("Could not list processes.") }
        if found < pids.count { return Array(pids.prefix(Int(found))) }
        pids = [pid_t](repeating: 0, count: pids.count * 2)
    }
}

func matchesExecutable(_ pid: pid_t, path: String) -> Bool {
    var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
    let result = buffer.withUnsafeMutableBytes { proc_pidpath(pid, $0.baseAddress, UInt32($0.count)) }
    return result > 0 && buffer.prefix { $0 != 0 }.elementsEqual(path.utf8)
}

struct ProcessStart: Equatable {
    let seconds: UInt64
    let microseconds: UInt64
}

func startTime(_ pid: pid_t) -> ProcessStart? {
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_status != SZOMB else { return nil }
    return ProcessStart(seconds: info.pbi_start_tvsec, microseconds: info.pbi_start_tvusec)
}

func isFixture(_ pid: pid_t) -> Bool? {
    var query = [CTL_KERN, KERN_PROCARGS2, pid]
    var size = 0
    guard sysctl(&query, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
    var buffer = [UInt8](repeating: 0, count: size)
    let result = buffer.withUnsafeMutableBytes { sysctl(&query, 3, $0.baseAddress, &size, nil, 0) }
    guard result == 0, size > MemoryLayout<Int32>.size else { return nil }
    let count = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
    guard count > 0 else { return nil }

    // The argument count is followed by the executable path, NUL padding, then argv.
    var arguments = buffer[MemoryLayout<Int32>.size..<size].drop { $0 != 0 }.drop { $0 == 0 }
    for _ in 0..<count {
        guard let end = arguments.firstIndex(of: 0) else { return nil }
        if arguments[..<end].elementsEqual("--data-dir".utf8) { return true }
        arguments = arguments.suffix(from: arguments.index(after: end))
    }
    return false
}

let executable = CommandLine.arguments[1]
var instances: [(pid: pid_t, started: ProcessStart)] = []
for pid in processIDs() where pid > 0 && matchesExecutable(pid, path: executable) {
    guard let started = startTime(pid) else { continue }
    let fixture = isFixture(pid)
    guard startTime(pid) == started else { continue }
    guard let fixture else { fail("Could not check the installed Clipnoir process for fixture arguments.") }
    if !fixture { instances.append((pid, started)) }
}

var stopping: [(pid: pid_t, started: ProcessStart)] = []
for instance in instances {
    guard matchesExecutable(instance.pid, path: executable), startTime(instance.pid) == instance.started else { continue }
    if kill(instance.pid, SIGTERM) == 0 {
        stopping.append(instance)
    } else if errno != ESRCH {
        fail("Could not stop the installed Clipnoir process.")
    }
}

let clock = ContinuousClock()
let deadline = clock.now + .seconds(5)
while stopping.contains(where: { startTime($0.pid) == $0.started }) {
    let now = clock.now
    guard now < deadline else { fail("Installed Clipnoir did not exit within 5 seconds.") }
    try await clock.sleep(until: min(now + .milliseconds(50), deadline))
}
print(stopping.isEmpty ? "no" : "yes")
SWIFT
)

# Rename on the destination volume and let the trap restore the old bundle if needed.
if [[ -e "$final" || -L "$final" ]]; then
    mkdir "$work/previous"
    mv -f "$final" "$work/previous/"
fi
mv -f "$app" "$install_dir/"

printf 'Installed %s\nStopped a running instance: %s\nVersion: %s (%s)\n' "$final" "$stopped" "$version" "$build"
