import Cocoa
import FlutterMacOS

private final class FileDropView: NSView {
  var channel: FlutterMethodChannel?

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    sender.draggingSourceOperationMask.contains(.copy) ? .copy : []
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let urls = sender.draggingPasteboard.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
    ) as? [URL], !urls.isEmpty else { return false }
    channel?.invokeMethod("importPaths", arguments: urls.map(\.path))
    return true
  }
}

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    let container = NSViewController()
    let dropView = FileDropView(frame: flutterViewController.view.frame)
    dropView.registerForDraggedTypes([.fileURL])
    dropView.channel = FlutterMethodChannel(
      name: "finepost/file_drop", binaryMessenger: flutterViewController.engine.binaryMessenger)
    container.view = dropView
    container.addChild(flutterViewController)
    flutterViewController.view.autoresizingMask = [.width, .height]
    dropView.addSubview(flutterViewController.view)
    self.contentViewController = container
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
