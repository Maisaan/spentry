import SpentryCore
import os
import UIKit
import UserNotifications
import UserNotificationsUI

final class NotificationViewController: UIViewController, UNNotificationContentExtension, UITextFieldDelegate {
  private let titleLabel = UILabel()
  private let detailLabel = UILabel()
  private let recipientField = FormField(label: "Paid to", placeholder: "Name")
  private let amountField = FormField(label: "Amount", placeholder: "MVR 0.00")
  private let notTransferButton = UIButton(configuration: .glass())
  private let saveButton = UIButton(configuration: .prominentGlass())

  private var smsMessage: String?
  private var notificationId: String?

  override var canBecomeFirstResponder: Bool { true }

  override func viewDidLoad() {
    super.viewDidLoad()

    titleLabel.font = .preferredFont(forTextStyle: .headline)
    detailLabel.font = .preferredFont(forTextStyle: .subheadline)
    detailLabel.textColor = .secondaryLabel

    recipientField.textField.autocapitalizationType = .words
    recipientField.textField.returnKeyType = .next
    amountField.textField.keyboardType = .numbersAndPunctuation
    amountField.textField.returnKeyType = .done
    for field in [recipientField, amountField] {
      field.textField.delegate = self
      field.textField.addTarget(self, action: #selector(updateSaveButton), for: .editingChanged)
    }

    notTransferButton.configuration?.title = "Not a transfer"
    notTransferButton.addTarget(self, action: #selector(dismissAsNotTransfer), for: .touchUpInside)
    saveButton.configuration?.title = "Save"
    saveButton.addTarget(self, action: #selector(save), for: .touchUpInside)
    updateSaveButton()

    let buttons = UIStackView(arrangedSubviews: [notTransferButton, saveButton])
    buttons.distribution = .fillEqually
    buttons.spacing = 8

    let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel, recipientField, amountField, buttons])
    stack.axis = .vertical
    stack.spacing = 8
    stack.setCustomSpacing(2, after: titleLabel)
    stack.setCustomSpacing(14, after: detailLabel)
    stack.setCustomSpacing(16, after: amountField)
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
      buttons.heightAnchor.constraint(equalToConstant: 46),
    ])
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    guard view.bounds.width > 0 else { return }
    let fittingHeight = view.systemLayoutSizeFitting(
      CGSize(width: view.bounds.width, height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
    if abs(preferredContentSize.width - view.bounds.width) > 0.5 || abs(preferredContentSize.height - fittingHeight) > 0.5 {
      preferredContentSize = CGSize(width: view.bounds.width, height: fittingHeight)
    }
  }

  func didReceive(_ notification: UNNotification) {
    smsMessage = notification.request.content.userInfo[PossibleTransferNotificationIds.smsMessageUserInfoKey] as? String
    notificationId = notification.request.identifier
    titleLabel.text = notification.request.content.title
    detailLabel.text = "One-time password at \(notification.date.formatted(date: .omitted, time: .shortened))"
    detailLabel.textColor = .secondaryLabel
    extensionContext?.notificationActions = []
    recipientField.textField.becomeFirstResponder()
  }

  func textFieldShouldReturn(_ textField: UITextField) -> Bool {
    if textField === recipientField.textField {
      amountField.textField.becomeFirstResponder()
    } else if saveButton.isEnabled {
      save()
    }
    return false
  }

  @objc private func updateSaveButton() {
    // The app reads the reply with the same parser, so a reply this accepts is never dropped.
    saveButton.isEnabled = !recipient.isEmpty && parseAmount(amount) != nil
  }

  @objc private func save() {
    finish(.log(text: "\(recipient), \(amount)"))
  }

  @objc private func dismissAsNotTransfer() {
    finish(.dismiss)
  }

  private func finish(_ action: TransferReplyEntry.Action) {
    guard let smsMessage else { return }
    do {
      try TransferReplyStore().append(TransferReplyEntry(smsMessage: smsMessage, action: action))
    } catch {
      Logger(category: "TransferReply").error("Couldn't save the reply: \(error, privacy: .public)")
      detailLabel.text = "Couldn’t save. Open Spentry to log it."
      detailLabel.textColor = .systemRed
      return
    }
    view.endEditing(true)
    if let notificationId {
      UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notificationId])
    }
    extensionContext?.dismissNotificationContentExtension()
  }

  private var recipient: String { recipientField.textField.text?.trimmingCharacters(in: .whitespaces) ?? "" }
  private var amount: String { amountField.textField.text?.trimmingCharacters(in: .whitespaces) ?? "" }
}

private final class FormField: UIView {
  let textField = UITextField()

  init(label: String, placeholder: String) {
    super.init(frame: .zero)
    backgroundColor = .tertiarySystemFill
    layer.cornerRadius = 14
    layer.cornerCurve = .continuous

    let title = UILabel()
    title.text = label
    title.font = .preferredFont(forTextStyle: .subheadline)
    title.textColor = .secondaryLabel
    title.setContentHuggingPriority(.required, for: .horizontal)
    title.widthAnchor.constraint(equalToConstant: 72).isActive = true

    textField.placeholder = placeholder
    textField.font = .preferredFont(forTextStyle: .body)

    let row = UIStackView(arrangedSubviews: [title, textField])
    row.spacing = 8
    row.alignment = .center
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)
    NSLayoutConstraint.activate([
      heightAnchor.constraint(equalToConstant: 46),
      row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      row.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
