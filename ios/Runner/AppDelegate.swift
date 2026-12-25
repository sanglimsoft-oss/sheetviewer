import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FilesPlugin") {
      FilesPlugin.register(with: registrar)
    }
  }
}

private let maxBytes = 64 * 1024 * 1024

/// File pickers, "open in" requests and PDF drawing. Files are read in place
/// through security scoped bookmarks and are never copied into the app.
final class FilesPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate,
  UIDocumentPickerDelegate
{
  private var channel: FlutterMethodChannel?
  private var incoming: URL?
  private var pending: FlutterResult?
  private var exportURL: URL?
  private let queue = DispatchQueue(label: "app.sheetviewer.files")

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FilesPlugin()
    let channel = FlutterMethodChannel(
      name: "app.sheetviewer/files", binaryMessenger: registrar.messenger())
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addSceneDelegate(instance)
  }

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    return receive(connectionOptions?.urlContexts)
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return receive(URLContexts)
  }

  private func receive(_ contexts: Set<UIOpenURLContext>?) -> Bool {
    guard let url = contexts?.first?.url, url.isFileURL else { return false }
    incoming = url
    channel?.invokeMethod("incoming", arguments: nil)
    return true
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "pick":
      var types: [UTType] = [.commaSeparatedText, .tabSeparatedText]
      for ext in ["xlsx", "xlsm", "xls", "csv", "tsv"] {
        if let type = UTType(filenameExtension: ext) { types.append(type) }
      }
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: types)
      present(picker, result: result)
    case "takeIncoming":
      let url = incoming
      incoming = nil
      result(url.map(describe))
    case "read":
      read(args["token"] as? String ?? "", result: result)
    case "release":
      // Bookmarks hold no system resource.
      result(nil)
    case "save":
      guard let name = args["name"] as? String,
        let data = args["bytes"] as? FlutterStandardTypedData
      else { return result(false) }
      // Keep the state of a picker that is already open.
      guard pending == nil else {
        return result(FlutterError(code: "busy", message: nil, details: nil))
      }
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
      do {
        try data.data.write(to: url, options: .atomic)
      } catch {
        return result(FlutterError(code: "write", message: nil, details: nil))
      }
      exportURL = url
      present(UIDocumentPickerViewController(forExporting: [url], asCopy: true), result: result)
    case "decodeCp949":
      guard let data = args["bytes"] as? FlutterStandardTypedData else { return result(nil) }
      let encoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
          CFStringEncoding(CFStringEncodings.dosKorean.rawValue)))
      result(String(data: data.data, encoding: encoding))
    case "renderPdf":
      queue.async {
        let data = renderPdf(args)
        DispatchQueue.main.async { result(FlutterStandardTypedData(bytes: data)) }
      }
    case "storageDir":
      let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      result(url.path)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func present(_ picker: UIDocumentPickerViewController, result: @escaping FlutterResult) {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let next = top?.presentedViewController { top = next }
    guard pending == nil, let controller = top else {
      return result(FlutterError(code: "busy", message: nil, details: nil))
    }
    pending = result
    picker.delegate = self
    picker.presentationController?.delegate = self
    controller.present(picker, animated: true)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    if exportURL != nil {
      finish(true)
    } else {
      finish(urls.first.map(describe))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(exportURL != nil ? false : nil)
  }

  private func finish(_ value: Any?) {
    if let url = exportURL { try? FileManager.default.removeItem(at: url) }
    exportURL = nil
    pending?(value)
    pending = nil
  }

  /// A bookmark for files that stay where they are. Copies that iOS put in the
  /// Inbox are read once and deleted.
  private func describe(_ url: URL) -> [String: Any] {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let inbox = url.path.contains("/Documents/Inbox/") || url.path.contains("-Inbox/")
    if !inbox, let bookmark = try? url.bookmarkData() {
      return [
        "token": "bm:" + bookmark.base64EncodedString(),
        "name": url.lastPathComponent, "persistent": true,
        "location": url.standardizedFileURL.path,
      ]
    }
    return ["token": "path:" + url.path, "name": url.lastPathComponent, "persistent": false]
  }

  private func read(_ token: String, result: @escaping FlutterResult) {
    queue.async {
      let value = readToken(token)
      DispatchQueue.main.async { result(value) }
    }
  }
}

extension FilesPlugin: UIAdaptivePresentationControllerDelegate {
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(exportURL != nil ? false : nil)
  }
}

private func readToken(_ token: String) -> Any {
  let gone = FlutterError(code: "gone", message: nil, details: nil)
  let url: URL
  if token.hasPrefix("bm:"), let data = Data(base64Encoded: String(token.dropFirst(3))) {
    var stale = false
    guard let resolved = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else {
      return gone
    }
    url = resolved
  } else if token.hasPrefix("path:") {
    url = URL(fileURLWithPath: String(token.dropFirst(5)))
  } else {
    return gone
  }
  let scoped = url.startAccessingSecurityScopedResource()
  defer { if scoped { url.stopAccessingSecurityScopedResource() } }
  var value: Any = gone
  var error: NSError?
  NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { readable in
    let size = (try? readable.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    if size > maxBytes {
      value = FlutterError(code: "tooLarge", message: nil, details: nil)
    } else if let data = try? Data(contentsOf: readable) {
      value = FlutterStandardTypedData(bytes: data)
      if token.hasPrefix("path:") && url.path.contains("Inbox/") {
        try? FileManager.default.removeItem(at: readable)
      }
    }
  }
  return value
}

private func color(_ value: Any?) -> UIColor? {
  guard let argb = (value as? NSNumber)?.uint32Value else { return nil }
  return UIColor(
    red: CGFloat((argb >> 16) & 0xff) / 255, green: CGFloat((argb >> 8) & 0xff) / 255,
    blue: CGFloat(argb & 0xff) / 255, alpha: CGFloat((argb >> 24) & 0xff) / 255)
}

private func renderPdf(_ args: [String: Any]) -> Data {
  func number(_ value: Any?) -> CGFloat { CGFloat((value as? NSNumber)?.doubleValue ?? 0) }
  let bounds = CGRect(x: 0, y: 0, width: number(args["width"]), height: number(args["height"]))
  let size = number(args["fontSize"])
  let pages = args["pages"] as? [[[String: Any]]] ?? []
  return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
    for cells in pages {
      context.beginPage()
      for cell in cells {
        let rect = CGRect(
          x: number(cell["x"]), y: number(cell["y"]),
          width: number(cell["w"]), height: number(cell["h"]))
        if let fill = color(cell["fill"]) {
          fill.setFill()
          context.fill(rect)
        }
        UIColor.lightGray.setStroke()
        context.cgContext.setLineWidth(0.4)
        context.cgContext.stroke(rect)
        let text = (cell["text"] as? String ?? "").replacingOccurrences(of: "\n", with: " ")
        if text.isEmpty { continue }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        switch (cell["align"] as? NSNumber)?.intValue {
        case 1: style.alignment = .center
        case 2: style.alignment = .right
        default: style.alignment = .left
        }
        let font =
          (cell["bold"] as? Bool ?? false)
          ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
        let height = min(rect.height, font.lineHeight)
        (text as NSString).draw(
          in: CGRect(
            x: rect.minX + 2, y: rect.maxY - height, width: max(0, rect.width - 4), height: height),
          withAttributes: [
            .font: font, .paragraphStyle: style,
            .foregroundColor: color(cell["color"]) ?? UIColor.black,
          ])
      }
    }
  }
}
