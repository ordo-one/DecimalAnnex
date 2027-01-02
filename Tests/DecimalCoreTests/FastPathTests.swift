import Testing
@testable import DecimalCore

/// The fast paths for 64-bit significands give what the general ones give.
struct FastPathTests {
  @available(anyAppleOS 26.0, *)
  private static let specials: [Decimal128] = [
    .zero, -.zero, .infinity, -.infinity, .nan, -.nan, .signalingNaN,
    .greatestFiniteMagnitude, -.greatestFiniteMagnitude,
    .leastNonzeroMagnitude, -.leastNonzeroMagnitude, .leastNormalMagnitude,
    // Zeros with other exponents, and a significand that is not canonical.
    Decimal128(bitPattern: 0), Decimal128(bitPattern: 1 &<< 127),
    Decimal128(bitPattern: 0x2fff &<< 113),
    Decimal128(bitPattern: 6176 &<< 113 | (1 &<< 113 &- 1)),
  ]

  /// Exponents near the last one as often as others.
  @available(anyAppleOS 26.0, *)
  private static func random(
    _ rng: inout SystemRandomNumberGenerator, near exponent: inout UInt128
  ) -> Decimal128 {
    if UInt8.random(in: 0..<16, using: &rng) == 0 { return specials.randomElement(using: &rng)! }
    switch UInt8.random(in: 0..<8, using: &rng) {
    case 0: exponent = .random(in: 0..<0x3000, using: &rng)
    case 1: exponent = [0, 1, 0x2ffe, 0x2fff].randomElement(using: &rng)!
    case 2, 3: break
    default:
      let moved = Int(exponent) + .random(in: -22...22, using: &rng)
      exponent = UInt128(min(max(moved, 0), 0x2fff))
    }
    var digits = UInt128.random(in: 0..<(1 &<< .random(in: 1...113, using: &rng)), using: &rng)
    if Bool.random(using: &rng) { digits = min(digits, 1 &<< 64) }
    switch UInt8.random(in: 0..<8, using: &rng) {
    case 0: digits = UInt128(UInt64.max) &- UInt128.random(in: 0..<3, using: &rng)
    case 1: digits = (1 &<< 62) &- 1 &+ UInt128.random(in: 0..<3, using: &rng)
    case 2: digits = ._exp10(Int.random(in: 0...19, using: &rng))
    default: break
    }
    let sign: UInt128 = Bool.random(using: &rng) ? 1 &<< 127 : 0
    return Decimal128(bitPattern: sign | exponent &<< 113 | digits & (1 &<< 113 &- 1))
  }

  @available(anyAppleOS 26.0, *)
  private func check(_ x: Decimal128, _ y: Decimal128) -> Bool {
    guard (x == y) == x._isEqualToSlowPath(y), (x < y) == x._isLessThanSlowPath(y),
      (x <= y) == (x < y || x == y), (x > y) == (y < x), (x != y) == !(x == y)
    else { return false }
    for rule: _DecimalFloatingPointRoundingRule in [
      .toNearestOrEven, .toNearestOrAwayFromZero, .towardZero, .awayFromZero, .down, .up,
    ] {
      var (flags, expectedFlags) = (DecimalFloatingPointStatusFlags(), DecimalFloatingPointStatusFlags())
      let sum = x._adding(y, rounding: rule, &flags)
      let expected = x._addingSlowPath(y, rounding: rule, &expectedFlags)
      guard sum.bitPattern == expected.bitPattern, flags == expectedFlags else { return false }
    }
    return true
  }

  @Test
  @available(anyAppleOS 26.0, *)
  func testSpecialValues() {
    for x in Self.specials {
      for y in Self.specials {
        #expect(check(x, y), "\(x.bitPattern), \(y.bitPattern)")
      }
    }
  }

  @Test
  @available(anyAppleOS 26.0, *)
  func testRandomPairs() {
    var rng = SystemRandomNumberGenerator()
    var exponent: UInt128 = 6176
#if DEBUG
    let count = 1_000_000
#else
    let count = 50_000_000
#endif
    for _ in 0..<count {
      let x = Self.random(&rng, near: &exponent)
      var y = Self.random(&rng, near: &exponent)
      // The same number with more zeros, or one beside it.
      if UInt8.random(in: 0..<4, using: &rng) == 0, x.isFinite {
        let shift = Int.random(in: 0...20, using: &rng)
        let (digits, overflow) = x.significandBitPattern
          .multipliedReportingOverflow(by: ._exp10(shift))
        if !overflow, digits < ._1e34, x.exponentBitPattern >= shift {
          y = Decimal128(
            sign: x.sign, exponentBitPattern: x.exponentBitPattern - UInt(shift),
            significandBitPattern: digits + UInt128.random(in: 0...1, using: &rng))
        }
      }
      if !check(x, y) || !check(y, x) {
        Issue.record("\(x.bitPattern), \(y.bitPattern)")
        return
      }
    }
  }
}
