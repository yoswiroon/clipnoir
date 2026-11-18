import AppKit
import UniformTypeIdentifiers

@MainActor
private final class FilePreviewDocument: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
enum FilePreview {
    static func fileSize(_ url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init)
    }
    static func make(urls: [URL], bounds: NSRect, singleFileSize: Int64?, sizeString: (Int64) -> String) -> NSScrollView {
        let document = FilePreviewDocument(frame: NSRect(origin: .zero, size: bounds.size))
        if urls.count == 1, let url = urls.first {
            let icon = NSImageView(frame: NSRect(x: 0, y: 0, width: 64, height: 64))
            icon.image = NSWorkspace.shared.icon(forFile: url.path)
            icon.imageScaling = .scaleProportionallyUpOrDown
            document.addSubview(icon)
            let name = label(url.lastPathComponent, size: 13, weight: .semibold)
            name.lineBreakMode = .byTruncatingTail
            name.frame = NSRect(x: 80, y: 4, width: bounds.width - 80, height: 28)
            document.addSubview(name)
            let contentType = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType ?? UTType(filenameExtension: url.pathExtension)
            let kind = contentType?.localizedDescription ?? String(localized: "File", comment: "Unknown file kind")
            let kindLabel = label(kind, muted: true)
            kindLabel.lineBreakMode = .byTruncatingTail
            kindLabel.frame = NSRect(x: 80, y: 32, width: bounds.width - 80, height: 24)
            document.addSubview(kindLabel)
            let location = label(String(localized: "Location", comment: "File preview location label"), muted: true)
            location.frame = NSRect(x: 0, y: 88, width: bounds.width, height: 24)
            document.addSubview(location)
            let path = NSTextField(wrappingLabelWithString: (url.path as NSString).abbreviatingWithTildeInPath)
            path.font = .systemFont(ofSize: 12); path.textColor = .labelColor
            let paragraph = NSMutableParagraphStyle(); paragraph.minimumLineHeight = 24; paragraph.maximumLineHeight = 24
            path.attributedStringValue = NSAttributedString(string: path.stringValue, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph])
            let pathHeight = max(24, ceil(path.attributedStringValue.boundingRect(with: NSSize(width: bounds.width - 4, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).height))
            path.frame = NSRect(x: 0, y: 112, width: bounds.width, height: pathHeight)
            document.addSubview(path)
            let sizeY = path.frame.maxY + 16
            let sizeTitle = label(String(localized: "Size", comment: "File preview size label"), muted: true)
            sizeTitle.frame = NSRect(x: 0, y: sizeY, width: bounds.width, height: 24)
            document.addSubview(sizeTitle)
            let size = label(singleFileSize.map(sizeString) ?? String(localized: "Not found", comment: "Missing file status"), muted: singleFileSize == nil)
            size.frame = NSRect(x: 0, y: sizeY + 24, width: bounds.width, height: 24)
            document.addSubview(size)
            document.frame.size.height = max(bounds.height, size.frame.maxY)
        } else {
            document.frame.size.height = max(bounds.height, CGFloat(urls.count) * 32)
            for (index, url) in urls.enumerated() {
                let row = NSStackView()
                row.orientation = .horizontal; row.alignment = .centerY; row.spacing = 8; row.distribution = .fill
                let icon = NSImageView()
                icon.image = NSWorkspace.shared.icon(forFile: url.path)
                icon.translatesAutoresizingMaskIntoConstraints = false
                icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
                icon.heightAnchor.constraint(equalToConstant: 16).isActive = true
                let name = label(url.lastPathComponent, size: 13)
                name.lineBreakMode = .byTruncatingTail
                let parent = label((url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath, muted: true)
                parent.lineBreakMode = .byTruncatingHead
                parent.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                parent.setContentHuggingPriority(.defaultLow, for: .horizontal)
                let values = try? url.resourceValues(forKeys: [.fileSizeKey])
                let size = label(values?.fileSize.map { sizeString(Int64($0)) } ?? String(localized: "Not found", comment: "Missing file status"), muted: true)
                size.setContentCompressionResistancePriority(.required, for: .horizontal)
                size.setContentHuggingPriority(.required, for: .horizontal)
                for view in [icon, name, parent, size] { row.addArrangedSubview(view) }
                row.frame = NSRect(x: 0, y: CGFloat(index) * 32, width: bounds.width, height: 32)
                name.widthAnchor.constraint(lessThanOrEqualToConstant: bounds.width * 0.45).isActive = true
                document.addSubview(row)
            }
        }
        let scroll = NSScrollView(frame: bounds)
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.documentView = document
        return scroll
    }
    private static func label(_ value: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, muted: Bool = false) -> CenteredLabel {
        let label = CenteredLabel(labelWithString: value)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = muted ? .secondaryLabelColor : .labelColor
        return label
    }
}
