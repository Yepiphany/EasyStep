struct Stability {
  private var window = [Double]()
  private var previous: Double?
  mutating func sample(x: Double, y: Double, z: Double, time: Double) -> String {
    // rotationRate is in radians per second. Discard delayed samples across interruptions.
    if let previous, time <= previous || time - previous > 0.25 { window.removeAll() }
    previous = time
    window.append(x * x + y * y + z * z)
    if window.count > 10 { window.removeFirst() }
    guard window.count == 10 else { return "测量中" }
    let rms = (window.reduce(0, +) / Double(window.count)).squareRoot()
    return rms < 0.15 ? "手机转动较小" : (rms > 0.55 ? "手机正在转动" : "手机略有转动")
  }
}
