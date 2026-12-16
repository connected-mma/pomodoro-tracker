import AppKit

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
let path = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(red: 0.16, green: 0.16, blue: 0.19, alpha: 1),
                    NSColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)])!.draw(in: path, angle: -90)
let emoji = "🍅" as NSString
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 560)]
let s = emoji.size(withAttributes: attrs)
emoji.draw(at: NSPoint(x: (CGFloat(size) - s.width) / 2, y: (CGFloat(size) - s.height) / 2 - 10), withAttributes: attrs)
image.unlockFocus()

let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
