// MIB texts each transfer with its amount, so its one-time password adds nothing to review.
const MIB_ONE_TIME_PASSWORD = /^Your FaisaMobile OTP is \d{4,8}\b/;

export function isIgnoredSms(body: string): boolean {
  return MIB_ONE_TIME_PASSWORD.test(body.trim());
}
