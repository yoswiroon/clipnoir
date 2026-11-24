import Foundation

struct UpdateSwap: Sendable {
    let work: URL
    let installed: URL
    let staged: URL
    let installedFileID: String
    let relaunchArguments: [String]

    private var helper: URL { work.appendingPathComponent("install.sh") }

    static func fileID(of app: URL) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: app.path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { throw UpdateInstallError.installFailed }
        return "\(device):\(inode)"
    }

    func writeHelper() throws {
        try Data(Self.script.utf8).write(to: helper, options: .withoutOverwriting)
    }

    func start() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [helper.path, String(getpid()), work.path, installed.path, staged.path, installedFileID] + relaunchArguments
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        // The helper keeps running after AppKit exits. It has no attached streams or app executable.
        try process.run()
    }

    func discard() {
        try? FileManager.default.removeItem(at: staged)
        try? FileManager.default.removeItem(at: work)
    }

    // Paths and fixture options are passed as arguments, never interpolated as shell source.
    static let script = #"""
    #!/bin/sh
    trap '' HUP
    umask 077
    pid=$1 work=$2 installed=$3 staged=$4 original_id=$5
    shift 5
    parent=${installed%/*}
    backup=
    lock=
    relaunch_old=0

    launch() {
        if [ "$#" -gt 0 ]; then
            /usr/bin/open -n "$installed" --args "$@"
        else
            /usr/bin/open "$installed"
        fi
    }

    cleanup() {
        if [ -n "$backup" ]; then
            if [ -d "$backup/Clipnoir.app" ] && [ ! -e "$installed" ] && [ ! -L "$installed" ]; then
                /bin/mv -h "$backup/Clipnoir.app" "$installed"
            fi
            /bin/rmdir "$backup" 2>/dev/null
        fi
        if [ -n "$lock" ]; then /bin/rmdir "$lock"; fi
        /bin/rm -rf "$staged" "$work"
        if [ "$relaunch_old" -eq 1 ] && [ "$(/usr/bin/stat -f '%d:%i' "$installed")" = "$original_id" ]; then
            launch "$@"
        fi
    }
    trap 'cleanup "$@"' EXIT
    trap 'exit 1' INT TERM

    elapsed=0
    while kill -0 "$pid" 2>/dev/null; do
        [ "$elapsed" -lt 30 ] || exit 1
        /bin/sleep 1
        elapsed=$((elapsed + 1))
    done

    # Two running copies of the same original bundle must not compete to replace it.
    lock_path="$parent/.Clipnoir-update-lock-$original_id"
    /bin/mkdir "$lock_path" || exit 1
    lock=$lock_path
    [ "$(/usr/bin/stat -f '%d:%i' "$installed")" = "$original_id" ] || exit 1
    relaunch_old=1
    backup=$(/usr/bin/mktemp -d "$parent/.Clipnoir-backup.XXXXXXXX") || exit 1
    /bin/mv -h "$installed" "$backup/Clipnoir.app" || exit 1
    /bin/mv -h "$staged" "$installed" || exit 1
    relaunch_old=0
    /bin/rm -rf "$backup"
    backup=
    launch "$@"
    """#
}
