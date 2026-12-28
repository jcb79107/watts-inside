# A battery icon, with a familiar native menu

The primary interaction is a native NSMenu anchored to our status item. Quit is the last item in the menu, so keyboard and VoiceOver users can reach it; right-click or Control-click also exposes it. No onboarding, preferences window, Accessibility prompt, charts, or helper process.

## What people need

1. Check charge without clicking: number inside the battery; fill that drops with the charge; bolt for charging; connected/held details in the menu.
2. Understand why charging stopped: distinguish explicit macOS hold/limit state from generic Not Charging. Never infer optimized charging from the percentage alone.
3. Leave with a full battery: offer Charge to Full Now only when the system reports that the action is meaningful and allowed. Revalidate at activation, let macOS own the temporary override, show failures.
4. Extend battery life: show Low Power Mode when it is on, and offer Battery Settings for the actual system control. Do not add a password prompt or administrator helper for a toggle.
5. Diagnose a problem: report the system's basic health category and provide Battery Settings. Do not fabricate a significant-energy app list from CPU usage.

## State precedence

Charging/Finishing Charge comes before full-charge detection. Fully Charged requires the system flag, external power, and displayed 100; the flag alone can also be set at a lower charge limit. Explicit optimized charging engagement overrides generic Not Charging. A reported charge limit is described as reached only when charge is within two percentage points of that limit and charging has stopped. Missing data is unavailable, never assumed full or empty.

## Charging API decision

A guarded, runtime-loaded private PowerUI client supports the temporary action without Accessibility. This is a pragmatic direct-download compatibility tradeoff, documented in the README. Unknown raw states, failed queries, missing methods, absent power, and denied overrides never enable the command. The exact original limit is saved before a temporary override. On completion, disconnect, normal quit, or explicit Restore, the app ends the override and verifies the limit; if macOS restored a different limit, one corrective write restores the saved value. A durable recovery record survives failure or force-quit. No SMC manipulation.

## Rejected native-menu handoff

The Accessibility prototype proved that hiding the native battery icon removes its direct action, but the Battery tile in Control Center can still open Apple's real panel. That intermediate panel opens in Control Center's location and requires Accessibility plus tile setup. The user chose a native menu under our own icon instead. The probe is retained for reproducibility, not shipped or used by the app.

## Visual reference

The supplied Apple website analysis reinforces system typography, restrained hierarchy, and minimal decoration. Website-specific display sizes, blue pill buttons, and marketing-page spacing do not apply to this native utility. NSMenu supplies system spacing, selection, colors, and appearance; only the battery glyph and heading weight are custom.

## Reference-led icon refinement (1.1.4)

The supplied Better Battery 2 reference sets the proportions: a soft solid battery body, rounded terminal, generous rounded numerals, and an internal charging bolt. Use the rounded system font at 13 points/heavy within a 16-point-tall body, with native template coloring. The number stays visible while charging. No extra state glyph for merely being connected. Layout expands only enough for the digits and bolt.

### Menu-bar scale correction (1.1.5)

The enlarged reference proportions were too prominent beside real menu-bar controls. Reduce the body from 16 to 13 points high, rounded digits from 13 to 11 points, and horizontal padding from 8 to 6 points. Reduce the terminal and charging bolt proportionally. Keep AppKit's standard status-item hit target and external spacing.

### Balanced status-item padding (1.1.6)

Set the status-item length to rendered image width plus 12 points and disable image scaling. A native AppKit layout probe measured a 44-point button containing the 32-point 100% image at x=6: exactly 6 points on both sides, including the terminal. Neighboring apps retain their own padding.

### Visible-gap verification (1.1.7)

A direct desktop capture at 2× scale, with Apple's battery on the left and Wi-Fi on the right, measured 44 empty pixels left and 48 right. Add a two-point leading inset to the image and reduce the button's remaining padding by two points, keeping total item width unchanged. This shifts visible artwork one point right. A fresh direct capture measured 46 empty pixels on each side: Apple terminal ended at x=2313, our artwork occupied x=2360…2425, Wi-Fi started at x=2472. This is verified for this arrangement; neighboring items may have their own optical insets. Do not add desktop scanning to the app.

### Lighter menu-bar weight (1.1.8)

Reduce the body to 11 points high and rounded digits to 10-point bold; scale the bolt and terminal vertically. Preserve the optical leading inset and click-target padding. Direct screenshot verification beside Apple's battery and Wi-Fi measured approximately 48 and 47 empty physical pixels at 2× scale, balanced within antialiasing/rounding precision. The smaller body sits at the native icons' visual scale.

### Readable native menu and compact width (1.1.9)

The information block uses native static text with `labelColor`, preserving readable contrast without implying that status text is an action. Menu actions keep AppKit’s native selection and keyboard behavior. Slow Charger comes from the same system notification state as Control Center and appears only on external power; it does not replace charge-limit or hold information. No wattage heuristic or polling was added. See [live verification](docs/slow-charger-and-menu.md).

Keep the approved 1.1.8 icon geometry and optical spacing. Measured live status-item widths, including macOS padding, are 59 pt for ours and 71 pt for Apple’s battery plus percentage at 99% charging (16.9% less space).

### Battery level and menu cleanup (1.3.0)

The icon body now fills from the left in proportion to the charge, as on iPhone. The empty part and the terminal draw at 50% strength, which keeps the cut-out digits readable; the terminal is solid only at 100%. Unknown charge draws no fill. Digits stay one color across the fill edge: a two-tone version was harder to read near 50%. The approved 1.1.8 body size, digits, and spacing are unchanged.

The menu updates while open, but only when something visible changed, because a rebuild drops the highlight. Restore failures are readable text with a warning symbol, not a dimmed item. Low Power Mode appears only when on; its old item opened the same page as Battery Settings. On battery, the menu no longer repeats the power source. Information text aligns with the menu’s separators at 14 points. Charge to Full Now and Restore get icons on macOS 26, where the system adds them to Settings and Quit.

### Color, health, and login (1.3.0)

As on iPhone, the fill is yellow in Low Power Mode, green while charging, and red at 20% or less, in that order. Colored states draw black digits, which read on every tint in light and dark menu bars; other states stay a monochrome template. The menu states the same information in words, so color is never the only signal.

Maximum capacity and cycle count come from `system_profiler`, read at launch and when the menu opens. Raw IOKit capacity gave 90% on a Mac where System Settings shows 93%. Launch at Login uses `SMAppService` with the standard menu checkmark, so there is no helper or settings window.
