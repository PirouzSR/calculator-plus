# Calculator+ — Design Notes

## Goals

One native, lightweight macOS app that spans the whole range from quick
arithmetic to advanced visualization:

1. **Basic** — the muscle-memory layout of the traditional macOS Calculator.
2. **Scientific** — the full Apple scientific key set (trig, logs, roots,
   memory, 2nd functions, EE, Rad/Deg).
3. **Graph** — a Desmos-inspired 2D grapher: multiple expressions, automatic
   parameter sliders for free variables, smooth pan/zoom.
4. **3D** — a surface plotter for z = f(x, y) with orbitable camera.
5. **Solver** — pseudo-LaTeX input with building blocks, solved by the
   Wolfram|Alpha Full Results API (user-supplied App ID).

Non-goals for 1.0: CAS/symbolic algebra on-device, complex numbers, unit
conversion, parametric/polar plots (see Roadmap in the README).

## Aesthetic

- Carries the **traditional macOS Calculator look**: dark translucent window,
  rounded-rectangle keys with 2 pt gutters, light-gray function keys, orange
  operators, thin-weight display digits.
- Modernized with **Liquid Glass** (macOS 26): every key is a
  `glassEffect(.regular.interactive())` surface inside a
  `GlassEffectContainer`; overlays (zoom controls, coordinate chip, solver
  cards) are glass, and the window uses an ultra-thin material container
  background.
- The whole app commits to dark appearance, like the system Calculator.

## Architecture

```
Sources/CalculatorPlus/
├── Engine/          Pure Swift math engine (no UI imports; shared with tests)
│   ├── Lexer        String → [Token]; accepts ×÷−√∛π° Unicode and E-notation
│   ├── Parser       Pratt parser → Expr AST; implicit multiplication,
│   │                right-assoc ^, postfix ! % °, prefix √ ∛ −
│   ├── Evaluator    Tree-walking eval; function table, constants, angle mode
│   └── ResultFormatter  Pretty display (grouping, ×10ⁿ superscripts) and
│                    plain lexer-round-trippable output
├── Models/          @Observable view models, persistence via UserDefaults
│   ├── CalculatorViewModel   expression editing, memory, history, 2nd/angle
│   ├── GraphModel            expression list, viewport math, slider variables
│   ├── SurfaceModel          mesh sampling, normals, height-gradient colors
│   └── SolverModel           LaTeX blocks + Wolfram|Alpha client
├── Views/           SwiftUI, one file per surface
└── App/             Entry point, commands, settings, app-level state
```

### Engine decisions

- **Binding powers**: `+ -` (10) < `* /` & implicit-mul (20) < unary `-`/`√`
  (26) < `^` (40, right-assoc) < postfix `! % °` (50). This yields
  `-x^2 = -(x²)`, `2^3^2 = 512`, `2^3! = 64`, `(-2)x = -2x`.
- **Implicit multiplication** triggers when a number/identifier/paren/√
  directly follows a complete operand — `2π`, `3x`, `2(x+1)`, `x sin(x)`.
- `E` (uppercase, inside a numeric literal only) is scientific notation;
  lowercase `e` is Euler's constant. `%` is Desmos-style (`50% = 0.5`).
- Odd real roots of negatives are supported: `(-8)^(1/3) = -2`, `root(-8, 3)`.
- Angle mode affects circular trig only (matching Apple's calculator);
  hyperbolic functions always take raw arguments.

### Graphing decisions

- The viewport keeps a single points-per-unit scale (square units) with
  free panning; zoom anchors under the cursor.
- Grid steps snap to {1, 2, 5}×10ⁿ; minor divisions are 4 for steps with
  mantissa 2, otherwise 5. Axis labels clamp to the window edges when the
  origin scrolls offscreen (Desmos behavior).
- Curves sample ~1.5 px apart; segments break on non-finite values and
  near-vertical jumps to avoid drawing asymptotes.
- Every free variable that isn't `x` or a constant automatically gets a
  **parameter slider** (type `a x^2` and drag `a`).
- Trackpad: two-finger scroll pans, pinch or ⌥-scroll zooms; mouse wheel
  zooms; drag pans. Implemented in an AppKit `NSView` overlay because SwiftUI
  has no scroll-wheel gesture on macOS.

### 3D decisions

- SceneKit over RealityKit: mature vertex-color mesh support, built-in orbit
  camera (`allowsCameraControl`), trivial embedding via `NSViewRepresentable`.
- Mesh: n×n height grid → shared-vertex triangle list; normals by central
  differences; per-vertex cool-to-warm gradient by normalized height; quads
  touching non-finite samples are skipped; |z| clamps at 4×domain so
  asymptotic surfaces stay legible.
- Geometry rebuilds are debounced (250 ms) and swap into the existing scene
  so the user's camera survives slider drags.

### Solver decisions

- Input is intentionally plain-text pseudo-LaTeX: Wolfram|Alpha parses
  `\frac{1}{2}`, `\int`, `\sqrt{…}` etc. natively, so no local LaTeX engine
  is needed. Building blocks insert snippets with `☐` placeholders at the
  caret via `TextSelection`.
- The Full Results API (`output=json&format=plaintext,image`) returns pods
  rendered as glass cards: plaintext where available, pod images otherwise.
- The App ID lives in `UserDefaults` (Settings → Solver) and never leaves the
  machine except in the API request itself. The app sandbox grants
  `network.client` only.

## Testing

The engine is UI-free and compiled directly into the test bundle
(no app host). Swift Testing suites cover precedence, Unicode operators,
implicit multiplication, angle modes, combinatorics, error paths, and
formatter round-trips.
