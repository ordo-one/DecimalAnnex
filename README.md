# DecimalAnnex

This module provides `Decimal128`, a 128-bit decimal floating-point type with 34 significant decimal digits defined by the [IEEE 754] specification.

[IEEE 754]: https://ieeexplore.ieee.org/document/8766229

```swift
import DecimalAnnex

let x: Decimal128 = 1/10
let y: Decimal128 = 2/10

x + y == 3/10  // true
```

`Decimal128` supports signed zeros, subnormal values, infinities, and NaNs, along with familiar operations for classification, comparison, and rounding.
It conforms to the standard library `FloatingPoint` protocol, making it usable in generic floating-point algorithms.

The module is written in native Swift and has no obligate dependency on Foundation.
Conversions to and from `Foundation.Decimal` are made available by enabling the package trait `FoundationInterop`.

This implementation has been validated against a corpus of published test suites in a [companion repository][DecimalCheck],
and it benchmarks favorably against reference implementations.

[DecimalCheck]: https://github.com/xwu/DecimalCheck

| 'Everyday' operands<br>(ns/op)[^1] | DecimalAnnex<br>`9314ae2` | Intel<br>2.0U5 | Boost<br>`0d9bab7` | Go fork<br>`5032fd7` | Foundation<br>macOS 26.7 |
|:-----------------------------------|--------------------------:|---------------:|-------------------:|---------------------:|-------------------------:|
| Add                                |                   **2.2** |           28.9 |             13.8   |                5.4   |                    468.9 |
| Subtract                           |                   **2.2** |           29.9 |             14.0   |                5.5   |                    473.4 |
| Multiply                           |                     1.9   |           27.4 |              4.6   |              **1.6** |                    335.6 |
| Divide                             |                  **10.9** |           53.0 |             84.2   |               13.7   |                    960.8 |
| Fused multiply-add                 |                   **3.4** |           52.5 |             40.2   |               11.1   |                        — |
| Square root                        |                  **32.5** |           97.9 |             37.2   |             1217.4   |                        — |
| IEEE remainder                     |                   **3.2** |           20.0 |             21.0   |                9.8   |                        — |
| Round to integer, ties away        |                   **2.1** |           16.6 |             12.3   |                3.0   |                    319.2 |

| Wide operands<br>(ns/op)[^2]       | DecimalAnnex<br>`9314ae2` | Intel<br>2.0U5 | Boost<br>`0d9bab7` | Go fork<br>`5032fd7` | Foundation<br>macOS 26.7 |
|:-----------------------------------|--------------------------:|---------------:|-------------------:|---------------------:|-------------------------:|
| Add                                |                  **15.4** |           36.3 |             22.6   |               19.3   |                    715.1 |
| Subtract                           |                  **15.6** |           37.1 |             23.3   |               19.7   |                    719.4 |
| Multiply                           |                  **13.6** |           58.1 |             20.1   |               14.1   |                    980.6 |
| Divide                             |                  **21.9** |           50.9 |             85.7   |               29.2   |                   1121.0 |
| Fused multiply-add                 |                  **25.2** |           90.7 |             56.8   |               35.7   |                        — |
| Square root                        |                  **33.4** |          100.6 |             40.6   |             1344.4   |                        — |
| IEEE remainder                     |                  **22.9** |          200.8 |             38.9   |               37.5   |                        — |
| Round to integer, ties away        |                   **6.0** |           17.9 |             23.2   |               11.3   |                    933.4 |

[^1]: Each operand pool contains 65,536 signed values, with independently shuffled copies for the second and third operands.
      (Square root uses the operand’s magnitude.)
      Tables show median nanoseconds per operation (ns/op) on Apple M2 Pro sampled in full batches of 4,096 operations.
      'Everyday' operands are sampled from: amounts in cents (50%), whole numbers (25%),
      and fractions of magnitude less than one with 2–8 decimal places (25%).
[^2]: Wide operands have 17–34 significand digits.
      In 7/8 of draws, the adjusted exponent is sampled uniformly from −6 through +16;
      in 7/64, the adjusted exponent is sampled uniformly from −24 through +64; and
      in 1/64, the quantum exponent is sampled uniformly from −6176 through +6111.

## Representation

Decimal floating-point values have a *quantum*: the power of ten associated with their integer significand (coefficient).
This distinguishes representations such as `1.0` and `1.00` that compare equal to each other and hash identically.
For arithmetic operations, IEEE 754 "preferred exponent" rules determine the representation of their results;
use `quantized(by:)` to select a quantum explicitly.

To avoid loss of precision and preserve meaningful trailing zeros, `Decimal128` doesn't conform to `ExpressibleByFloatLiteral`.
Instead, values can be created using decimal float literals by calling a macro,
which will also warn if creating a value from the literal argument requires inexact rounding.

```swift
let a = #Decimal128(1.0)
let b = #Decimal128(1.00)

print(a)                // 1.0
print(b)                // 1.00
a == b                  // true
a.quantum == b.quantum  // false
```

You can omit the macro (and its dependencies) by disabling the package trait `Macros`.

## Rounding direction and status flags

Operations that may round their result can take a `FloatingPointRoundingRule` argument for non-default rounding direction.
Callers can also provide an `inout` value to accumulate IEEE floating-point arithmetic status flags.
The flags distinguish invalid operations, division by zero, overflow, underflow, and inexact results.

```swift
var flags: DecimalFloatingPointStatusFlags = []
_ = (1 as Decimal128).divided(by: 3, rounding: .toNearestOrEven, &flags)

flags.contains(.inexact)  // true
```
