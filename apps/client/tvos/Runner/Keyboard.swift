import Flutter
import UIKit

/// Has a line typed with the keyboard of tvOS, which fills the screen. It also takes what somebody says to the remote or
/// types on their iPhone, and knows their passwords. The names are those of `lib/platform/tvos/tvos_keyboard.dart`.
final class Keyboard: NSObject, UITextFieldDelegate {
  private let channel: FlutterMethodChannel
  private let findPage: () -> UIView?
  private var field: UITextField?
  private var answer: FlutterResult?

  init(_ messenger: FlutterBinaryMessenger, on findPage: @escaping () -> UIView?) {
    self.findPage = findPage
    channel = FlutterMethodChannel(name: "client/keyboard", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [unowned self] call, result in
      switch (call.method, call.arguments) {
      case ("type", let line as [String: Any]):
        type(line, result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func type(_ line: [String: Any], _ result: @escaping FlutterResult) {
    finish(nil)
    let isSecret = line["isSecret"] as! Bool
    let field = UITextField()
    field.text = line["text"] as? String
    field.placeholder = line["title"] as? String
    field.isSecureTextEntry = isSecret
    field.textContentType = isSecret ? .password : nil
    field.keyboardType = line["isAddress"] as! Bool ? .URL : .default
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.returnKeyType = .done
    field.keyboardAppearance = .dark
    field.delegate = self
    field.inputAccessoryView = makeNote(line["detail"] as! String, below: line["title"] as! String)
    (self.field, answer) = (field, result)
    findPage()?.addSubview(field)
    if !field.becomeFirstResponder() {
      finish(nil)
    }
  }

  /// A word of help above the keys. It takes the place of what tvOS shows there by itself, which is the title.
  private func makeNote(_ text: String, below title: String) -> UIView? {
    guard !text.isEmpty else { return nil }

    let lines = NSMutableAttributedString(
      string: title + "\n", attributes: [.font: UIFont.preferredFont(forTextStyle: .title2), .foregroundColor: UIColor.label])
    lines.append(
      NSAttributedString(
        string: text,
        attributes: [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.secondaryLabel]))
    let note = UILabel()
    note.attributedText = lines
    note.textAlignment = .center
    note.numberOfLines = 0
    note.sizeToFit()
    return note
  }

  func textFieldShouldReturn(_ field: UITextField) -> Bool {
    field.resignFirstResponder()
    return true
  }

  /// With the Back button nothing was typed.
  func textFieldDidEndEditing(_ field: UITextField, reason: UITextField.DidEndEditingReason) {
    if field === self.field {
      finish(reason == .cancelled ? nil : field.text ?? "")
    }
  }

  private func finish(_ text: String?) {
    let (field, answer) = (self.field, self.answer)
    (self.field, self.answer) = (nil, nil)
    field?.removeFromSuperview()
    answer?(text)
  }
}
