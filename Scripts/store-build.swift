import Foundation

let files = FileManager.default
let bundle = URL(fileURLWithPath: CommandLine.arguments[1])
let build = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let checkout = CommandLine.arguments[3]
let localApp = build.appendingPathComponent(bundle.lastPathComponent)

// Both items are on the same volume. A swap also supports migrating an older bundle to a symlink.
func publish(_ item: URL, at destination: URL) throws {
    if renamex_np(item.path, destination.path, UInt32(RENAME_EXCL)) == 0 { return }
    if errno == EEXIST && renamex_np(item.path, destination.path, UInt32(RENAME_SWAP)) == 0 { return }
    _ = try files.replaceItemAt(destination, withItemAt: item, options: .usingNewMetadataOnly)
}

do {
    // iCloud adds FinderInfo to app bundles after signing. Keep the signed copy on local storage.
    let synced = files.isUbiquitousItem(at: build)
    let directory = synced
        ? try files.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("com.boes.audiobar/Builds/\(checkout)", isDirectory: true)
        : build
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    let destination = directory.appendingPathComponent(bundle.lastPathComponent)
    let staged = directory.appendingPathComponent(".boes-\(UUID().uuidString)")
    defer { try? files.removeItem(at: staged) }
    try files.moveItem(at: bundle, to: staged)
    try publish(staged, at: destination)

    if synced {
        let link = build.appendingPathComponent(".boes-link-\(UUID().uuidString)")
        defer { try? files.removeItem(at: link) }
        try files.createSymbolicLink(at: link, withDestinationURL: destination)
        try publish(link, at: localApp)
    }
    print(destination.path)
} catch {
    FileHandle.standardError.write(Data("Impossibile salvare la build: \(error.localizedDescription)\n".utf8))
    exit(1)
}
