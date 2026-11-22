//
//  ExtractorBridge.swift
//  Tvali
//
//  Installs extractor.js into an isolated WKContentWorld and receives its
//  messages. The message handler exists only in that world, so page
//  scripts can neither see nor call it.
//

import Foundation
import WebKit

/// Result of asking the page to act on a NodeRef.
nonisolated enum RefActionResult: Equatable, Sendable {
    case ok(focused: Bool)
    case staleDocument
    case staleNode
    case failed(String)
}

@MainActor
final class ExtractorBridge: NSObject {

    static let worldName = "TvaliExtractor"
    static let handlerName = "tvali"

    let world = WKContentWorld.world(name: ExtractorBridge.worldName)

    var onPageModel: ((PageModel, Data, [String]) -> Void)?
    var onEditableFocus: ((Bool) -> Void)?
    /// Heading at the top of the native viewport changed (nil = above the first heading).
    var onCurrentHeading: ((NodeRef?) -> Void)?
    var onError: ((String) -> Void)?

    private weak var webView: WKWebView?

    /// Adds the user script and the message handler to the configuration.
    /// Must be called before the WKWebView is created.
    func install(into configuration: WKWebViewConfiguration) throws {
        guard let url = Bundle.main.url(forResource: "extractor", withExtension: "js") else {
            throw PageModelError.invalidJSON("extractor.js is missing from the app bundle")
        }
        let source = try String(contentsOf: url, encoding: .utf8)
        let script = WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
        configuration.userContentController.addUserScript(script)
        configuration.userContentController.add(self, contentWorld: world, name: Self.handlerName)
    }

    func attach(to webView: WKWebView) {
        self.webView = webView
    }

    // MARK: Calls into the extractor world

    /// Asks the page to run extraction again right now.
    func requestExtraction() async {
        _ = try? await call("return window.__tvali ? window.__tvali.extractNow() : false;")
    }

    /// Keyboard scrolling of the live page. `action`: down, up, halfDown, halfUp, top, bottom.
    func scrollPage(_ action: String) async {
        _ = try? await call(
            "return window.__tvali ? window.__tvali.scrollPage(action) : null;",
            arguments: ["action": action]
        )
    }

    /// Plays, pauses or seeks the page's own media element (lens media control).
    /// `action`: play, pause, toggle, seek (value = seconds), skip (value = ±seconds), state.
    func mediaControl(_ ref: NodeRef, action: String, value: Double = 0) async -> PageMediaState? {
        let body = "return window.__tvali ? window.__tvali.mediaControl(documentKey, nodeKey, action, value) : null;"
        guard let result = try? await call(body, arguments: [
            "documentKey": ref.documentKey, "nodeKey": ref.nodeKey, "action": action, "value": value,
        ]), let dict = result as? [String: Any], dict["ok"] as? Bool == true else { return nil }
        return PageMediaState(
            paused: dict["paused"] as? Bool ?? true,
            time: dict["time"] as? Double ?? 0,
            duration: dict["duration"] as? Double
        )
    }

    /// Where the page's player is (for the live window). `center` scrolls it into view first.
    func mediaRect(_ ref: NodeRef, center: Bool) async -> PageMediaRect? {
        let body = "return window.__tvali ? window.__tvali.mediaRect(documentKey, nodeKey, center) : null;"
        guard let result = try? await call(body, arguments: [
            "documentKey": ref.documentKey, "nodeKey": ref.nodeKey, "center": center,
        ]), let d = result as? [String: Any], d["ok"] as? Bool == true else { return nil }
        func num(_ key: String) -> Double { (d[key] as? NSNumber)?.doubleValue ?? 0 }
        return PageMediaRect(
            x: num("x"), y: num("y"), width: num("width"), height: num("height"),
            viewportLeft: num("viewportLeft"), viewportTop: num("viewportTop"),
            scale: d["scale"] == nil ? 1 : num("scale")
        )
    }

    func scroll(to ref: NodeRef) async -> RefActionResult {
        await refAction("scrollToRef", ref: ref)
    }

    func reveal(_ ref: NodeRef) async -> RefActionResult {
        await refAction("revealRef", ref: ref)
    }

    /// The heading at the top of the native viewport, if any.
    func currentHeading() async -> NodeRef? {
        guard let result = try? await call("return window.__tvali ? window.__tvali.currentHeading() : null;"),
              let dict = result as? [String: Any],
              let documentKey = dict["documentKey"] as? String,
              let nodeKey = dict["nodeKey"] as? String else { return nil }
        return NodeRef(documentKey: documentKey, nodeKey: nodeKey)
    }

    #if DEBUG
    /// Development aid: runs JavaScript inside the extractor world and returns a JSON string.
    func probe(_ code: String) async -> String {
        // The probe code becomes the body of an inner function; its return
        // value is serialized with elements rendered as short tag descriptions.
        let body = """
        const __value = await (async function () {
        \(code)
        })();
        return JSON.stringify(__value === undefined ? null : __value, function (k, v) {
          if (v && v.nodeType === 1) {
            return '<' + v.localName + (v.id ? '#' + v.id : '') +
              (typeof v.className === 'string' && v.className ? '.' + v.className.trim().split(/\\s+/).join('.') : '') + '>';
          }
          return v;
        }, 1);
        """
        do {
            let result = try await call(body)
            return (result as? String) ?? String(describing: result)
        } catch {
            return "probe failed: \(error.localizedDescription)"
        }
    }
    #endif

    private func refAction(_ name: String, ref: NodeRef) async -> RefActionResult {
        let body = "if (!window.__tvali) { return { ok: false, reason: 'not-installed' }; } return window.__tvali.\(name)(documentKey, nodeKey);"
        do {
            let result = try await call(body, arguments: ["documentKey": ref.documentKey, "nodeKey": ref.nodeKey])
            guard let dict = result as? [String: Any] else { return .failed("Unexpected result") }
            if dict["ok"] as? Bool == true {
                return .ok(focused: dict["focused"] as? Bool ?? false)
            }
            switch dict["reason"] as? String {
            case "stale-document": return .staleDocument
            case "stale-node": return .staleNode
            case let reason?: return .failed(reason)
            case nil: return .failed("Unknown failure")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func call(_ functionBody: String, arguments: [String: Any] = [:]) async throws -> Any? {
        guard let webView else { return nil }
        return try await webView.callAsyncJavaScript(functionBody, arguments: arguments, in: nil, contentWorld: world)
    }

    // MARK: Incoming messages

    private struct Envelope: Decodable {
        let type: String
    }

    private struct PageModelMessage: Decodable {
        let model: PageModel
    }

    private struct HeadingMessage: Decodable {
        let documentKey: String
        let nodeKey: String?
    }

    private struct EditableMessage: Decodable {
        let editable: Bool
    }

    private struct ErrorMessage: Decodable {
        let message: String
        let stack: String?
    }

    private func handle(_ message: WKScriptMessage) {
        guard message.name == Self.handlerName, message.frameInfo.isMainFrame else { return }
        guard let string = message.body as? String else {
            onError?("Extractor sent a non-string message.")
            return
        }
        let data = Data(string.utf8)
        guard data.count <= PageModelDecoder.maxMessageBytes else {
            onError?(PageModelError.messageTooLarge(data.count).localizedDescription)
            return
        }
        let decoder = JSONDecoder()
        guard let envelope = try? decoder.decode(Envelope.self, from: data) else {
            onError?("Extractor message has no type.")
            return
        }
        switch envelope.type {
        case "pageModel":
            do {
                // Decode the inner model from the envelope, then validate it.
                let raw = try JSONSerialization.jsonObject(with: data)
                guard let dict = raw as? [String: Any], let modelObject = dict["model"] else {
                    onError?("Extractor message is missing the model.")
                    return
                }
                let modelData = try JSONSerialization.data(withJSONObject: modelObject)
                let (model, notes) = try PageModelDecoder.decode(modelData)
                onPageModel?(model, modelData, notes)
            } catch {
                onError?(error.localizedDescription)
            }
        case "currentHeading":
            if let payload = try? decoder.decode(HeadingMessage.self, from: data) {
                onCurrentHeading?(payload.nodeKey.map { NodeRef(documentKey: payload.documentKey, nodeKey: $0) })
            }
        case "editableFocus":
            if let payload = try? decoder.decode(EditableMessage.self, from: data) {
                onEditableFocus?(payload.editable)
            }
        case "error":
            let payload = try? decoder.decode(ErrorMessage.self, from: data)
            onError?("Extractor failed: \(payload?.message ?? "unknown error")")
        default:
            onError?("Unknown extractor message type “\(envelope.type)”.")
        }
    }
}

extension ExtractorBridge: WKScriptMessageHandler {
    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // WebKit delivers script messages on the main thread.
        MainActor.assumeIsolated {
            handle(message)
        }
    }
}

/// State of the page's own media element, as reported by the extractor world.
nonisolated struct PageMediaState: Equatable, Sendable {
    var paused: Bool
    var time: Double
    var duration: Double?
}

/// The page player's rect in layout-viewport CSS pixels, plus the visual viewport.
nonisolated struct PageMediaRect: Equatable, Sendable {
    var x: Double, y: Double, width: Double, height: Double
    var viewportLeft: Double, viewportTop: Double, scale: Double
}
