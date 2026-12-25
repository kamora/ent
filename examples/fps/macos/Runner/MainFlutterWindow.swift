import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
	private let mouse = Mouse()

	override func awakeFromNib() {
		let flutterViewController = FlutterViewController()
		let windowFrame = self.frame
		self.contentViewController = flutterViewController
		self.setFrame(windowFrame, display: true)
		self.acceptsMouseMovedEvents = true

		RegisterGeneratedPlugins(registry: flutterViewController)
		mouse.attach(to: flutterViewController.engine.binaryMessenger)

		super.awakeFromNib()

		// The game opens full screen.
		self.collectionBehavior.insert(.fullScreenPrimary)
		DispatchQueue.main.async {
			self.toggleFullScreen(nil)
		}
	}

	override func resignKey() {
		super.resignKey()
		mouse.release()
	}
}

/// Captures the mouse for looking around: while captured the cursor is hidden and held still, and each move's raw
/// distance goes to Dart on the event channel "fps/mouse/moves" as [dx, dy] in points. Dart captures and releases it
/// with "capture" and "release" on the method channel "fps/mouse"; leaving the window releases it too, and Dart hears
/// that as "released" on the method channel.
class Mouse: NSObject, FlutterStreamHandler {
	private var channel: FlutterMethodChannel?
	private var sink: FlutterEventSink?
	private var monitor: Any?
	private var captured = false

	func attach(to messenger: FlutterBinaryMessenger) {
		let channel = FlutterMethodChannel(name: "fps/mouse", binaryMessenger: messenger)
		channel.setMethodCallHandler { [weak self] call, result in
			switch call.method {
			case "capture":
				self?.capture()
				result(nil)
			case "release":
				self?.release()
				result(nil)
			default:
				result(FlutterMethodNotImplemented)
			}
		}
		self.channel = channel
		FlutterEventChannel(name: "fps/mouse/moves", binaryMessenger: messenger).setStreamHandler(self)
		monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) {
			[weak self] event in
			if let self = self, self.captured {
				self.sink?([Double(event.deltaX), Double(event.deltaY)])
			}

			return event
		}
	}

	func capture() {
		if captured {
			return
		}

		captured = true
		NSCursor.hide()
		CGAssociateMouseAndMouseCursorPosition(0)
	}

	func release() {
		if !captured {
			return
		}

		captured = false
		CGAssociateMouseAndMouseCursorPosition(1)
		NSCursor.unhide()
		channel?.invokeMethod("released", arguments: nil)
	}

	func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
		sink = events
		return nil
	}

	func onCancel(withArguments arguments: Any?) -> FlutterError? {
		sink = nil
		return nil
	}
}
