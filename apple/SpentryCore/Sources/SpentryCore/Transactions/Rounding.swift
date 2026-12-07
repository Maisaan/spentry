extension Double {
  /// Halves round toward +∞ (2.5 → 3, -2.5 → -2), unlike `rounded()`, so shown totals and timings keep their rounding.
  public func roundedHalfUp() -> Double {
    let floor = rounded(.down)
    return self - floor >= 0.5 ? floor + 1 : floor
  }
}
