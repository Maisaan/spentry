// What iOS keeps for notifications the Expo build delivered. The category also has to match
// UNNotificationExtensionCategory in the TransferReply extension's Info.plist.
public enum PossibleTransferNotificationIds {
  public static let category = "POSSIBLE_TRANSFER"
  public static let logAction = "LOG_TRANSFER"
  public static let dismissAction = "NOT_A_TRANSFER"
  public static let smsMessageUserInfoKey = "smsMessage"
}
