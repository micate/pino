import AppKit
import ApplicationServices

enum AntigravityNavigation {
    private static let navigation = OperationQueue()
    // Desktop 2.41.1 renders conversation rows as anchors in the local Hub.
    // Follow the existing link in Electron, never send its URL to a browser.
    static func matches(_ url:URL, document:URL, thread:String) -> Bool {
        guard Hook.valid(thread), document.scheme == "https", document.host == "127.0.0.1",
              document.port != nil, url.scheme == document.scheme, url.host == document.host,
              url.port == document.port, url.user == nil, url.password == nil,
              url.fragment == nil, url.path(percentEncoded:true) == "/c/" + thread,
              let components = URLComponents(url:url,resolvingAgainstBaseURL:false) else {return false}
        return (components.queryItems ?? []).allSatisfy { $0.name == "project" }
    }

    private static func attribute(_ element:AXUIElement,_ key:String) -> CFTypeRef? {
        var value:CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,key as CFString,&value) == .success else {return nil}
        return value
    }

    static func select(_ thread:String,in app:NSRunningApplication) {
        guard app.bundleIdentifier == TaskHost.desktop[.antigravity], AXIsProcessTrusted() else {return}
        navigation.cancelAllOperations()
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation] in
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root,0.2)
            // Chromium may only expose its accessibility tree after this request.
            AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
            let deadline = DispatchTime.now() + 1.5
            while operation?.isCancelled == false && DispatchTime.now() < deadline {
                guard app.isActive else {
                    Thread.sleep(forTimeInterval:0.1)
                    continue
                }
                if let window = attribute(root,kAXFocusedWindowAttribute),
                   CFGetTypeID(window) == AXUIElementGetTypeID(),
                   let operation,
                   pressLink(in:window as! AXUIElement,thread:thread,app:app,deadline:deadline,operation:operation) {return}
                Thread.sleep(forTimeInterval:0.15)
            }
        }
        navigation.addOperation(operation)
    }

    private static func pressLink(in window:AXUIElement,thread:String,app:NSRunningApplication,
                                  deadline:DispatchTime,operation:Operation) -> Bool {
        var queue:[(AXUIElement,URL?)] = [(window,nil)]
        var index = 0
        while index < queue.count && !operation.isCancelled && DispatchTime.now() < deadline {
            let (node,origin) = queue[index]
            index += 1
            let role = attribute(node,kAXRoleAttribute) as? String
            var document = origin
            if role == "AXWebArea" {
                guard origin == nil, let url = attribute(node,kAXURLAttribute) as? URL,
                      url.host == "127.0.0.1" else {continue}
                document = url
            } else if role == "AXLink" {
                if let document, let url = attribute(node,kAXURLAttribute) as? URL,
                   matches(url,document:document,thread:thread), app.isActive,
                   !operation.isCancelled, DispatchTime.now() < deadline,
                   let focused = attribute(AXUIElementCreateApplication(app.processIdentifier),kAXFocusedWindowAttribute),
                   CFEqual(focused,window),
                   AXUIElementPerformAction(node,kAXPressAction as CFString) == .success {return true}
                continue
            }
            guard queue.count < 2000, let children = attribute(node,kAXChildrenAttribute) as? [AXUIElement] else {continue}
            queue += children.prefix(2000 - queue.count).map { ($0,document) }
        }
        return false
    }
}
