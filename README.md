<p align="center">
  <img src="Sources/CalculatorPlus/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="128" alt="Calculator+ icon">
</p>

<h1 align="center">Calculator+</h1>

<p align="center">
  One native macOS calculator that scales from quick arithmetic to 3D surface plotting.<br>
  Basic · Scientific · 2D Graphing · 3D Surfaces · Wolfram|Alpha Solver
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26+-blue" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <img src="https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-purple" alt="SwiftUI + Liquid Glass">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
</p>

---

Calculator+ keeps the look and muscle memory of the traditional macOS
Calculator — dark translucent window, orange operators, tight key grid —
and rebuilds it with Liquid Glass on macOS 26, then keeps going: a full
scientific key set, a Desmos-inspired grapher with parameter sliders, a
SceneKit surface plotter, and a pseudo-LaTeX equation solver backed by
Wolfram|Alpha.

## Modes

| Basic | Scientific |
|---|---|
| ![Basic mode](docs/images/basic.png) | ![Scientific mode](docs/images/scientific.png) |

| 2D Graphing | 3D Surfaces |
|---|---|
| ![Graph mode](docs/images/graph.png) | ![3D surface mode](docs/images/surface.png) |

**Basic & Scientific** — the classic layouts, driven by a real expression
engine: type or click `2(3+4)!`, `sin(45)`, `√(e^2)`, get live previews as
you type, browse history (⌘Y), use memory keys, toggle Rad/Deg, and pull
alternate functions with **2nd**.

**Graph** — add any number of expressions in `x`. Free variables become
**parameter sliders automatically** (type `a x^2 + b` and drag `a` and `b`).
Two-finger scroll pans, pinch or ⌥-scroll zooms about the cursor, grid steps
snap to 1-2-5, and curves break cleanly at asymptotes. Toggle
**Show intersections** to highlight roots, y-intercepts, and curve–curve
crossings as labeled points (found numerically by sign-scan + bisection,
so they work for any expression).

**3D** — plot **any number of surfaces** `z = f(x, y)` together, each with
its own color and visibility toggle, over an adjustable domain and mesh
resolution with orbit/zoom/pan camera, wireframe overlay, and built-in
presets (ripple, saddle, Gaussian…). One surface colors by height; several
use their swatch colors. **Show intersections** traces each surface's
x = 0 / y = 0 cross-sections, its z = 0 level set, and — the fun part —
the **intersection curves between surfaces** (marching squares on the
shared sample grid), drawn right on the geometry.

**Solver** — build equations **visually**: fractions, roots, powers,
integrals, sums, limits, and matrices are real structured blocks with
typeable slots laid out like textbook math — and they **nest**: focus a
slot and insert another block to put a fraction inside an integral. Blocks
validate sensibly (indefinite integrals with empty bounds, unbounded sums,
default variables all just work), and the pane always previews the exact
query. A raw LaTeX/text mode is one click away. Queries go to the
**Wolfram|Alpha Full Results API**, and results come back as typeset math
rendered dark-on-dark to match the app. Add your free App ID in
*Settings → Solver* (2,000 queries/month at
[developer.wolframalpha.com](https://developer.wolframalpha.com)).

![Solver mode](docs/images/solver.png)

## Expression language

The on-device engine (used by Basic, Scientific, Graph, and 3D modes)
supports:

- Operators: `+ − × ÷ ^ ! % °` with mathematically standard precedence
  (`-x^2 = -(x²)`, `2^3^2 = 512`, right-associative `^`)
- **Implicit multiplication**: `2π`, `3x`, `2(x+1)`, `x sin(x)`
- Prefix roots `√` `∛`, scientific notation `1.5E-2` (via the **EE** key)
- Functions: trig + inverses + hyperbolic (`sin`…`atanh`), `sec csc cot`,
  `ln`, `log` (base 10 or `log(b, x)`), `log2`, `exp`, `sqrt`, `cbrt`,
  `root(x, n)`, `abs`, `floor`, `ceil`, `round`, `sign`, `mod`, `atan2`,
  `min max avg sum` (variadic), `ncr npr gcd`, `rand()`
- Constants: `π`, `τ`, `e`, `phi`, `∞`; the previous result is `ans`
- Odd real roots of negatives: `(-8)^(1/3) = -2`
- Angle mode applies to circular trig only, exactly like Apple's calculator

## Keyboard

Everything is typeable: digits and operators as-is, `⏎`/`=` to evaluate,
`⎋` to clear, `⌫` to delete (function names delete atomically), `p` for π.
`⌘1`–`⌘5` switch modes, `⇧⌘R` (or the Deg/Rad toolbar button) toggles the
angle unit, `⌘Y` shows history, `⇧⌘C` copies the current result,
`⌥⌘V` pastes an expression.

## Building

Requirements: **macOS 26 (Tahoe)** and **Xcode 26**.

```bash
git clone https://github.com/pirouzsr/calculator-plus.git
cd calculator-plus
open CalculatorPlus.xcodeproj   # ⌘R to run, ⌘U for tests
```

Or from the command line:

```bash
xcodebuild -project CalculatorPlus.xcodeproj -scheme CalculatorPlus \
  -configuration Release CODE_SIGN_IDENTITY=- build
```

The project file is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen)
from `project.yml` (`xcodegen generate` after adding files). The app icon is
drawn in code — regenerate it with `./scripts/make_icons.sh`.

## Architecture

- **Engine/** — a dependency-free lexer → Pratt parser → AST evaluator with
  a pretty/plain result formatter. Compiled into both the app and the test
  bundle; covered by Swift Testing suites (`⌘U`).
- **Models/** — `@Observable` view models with `UserDefaults` persistence
  (history, graph state, angle mode survive relaunch).
- **Views/** — SwiftUI throughout; Liquid Glass keys and overlays; AppKit
  drops in only where SwiftUI has no equivalent (scroll-wheel/pinch capture,
  SceneKit hosting).

See [docs/DESIGN.md](docs/DESIGN.md) for the full design rationale.

## Privacy

Everything computes on-device. The only network traffic is the Solver's
explicit request to Wolfram|Alpha when you press **Solve**, using your own
App ID. The app is sandboxed with the network-client entitlement only.

## Roadmap

- Polar and parametric plots; implicit curves
- Complex numbers and unit conversions
- Points-of-interest tracing on 2D curves (roots, intersections)
- Export graphs as PNG/SVG, surfaces as USDZ

## License

[MIT](LICENSE) © 2026 Pirouz Ruppert
