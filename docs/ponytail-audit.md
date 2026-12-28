What this repo does: Watt’s Inside displays battery percentage inside a native menu-bar icon and provides a small native battery menu. It optionally asks macOS for a temporary full-charge override and saves the original limit for verified restoration. Assumed load: one user, one menu-bar process, system battery notifications.

## Must fix — fixed in 1.1.2

1. **Restoration stalled after macOS ended an override** (`Sources/SmartCharge.swift`, `restoreIfFinished`).
   - What this is: Recovery restores the saved charge limit at completion or disconnect.
   - Problem: An inactive override with a mismatched limit, such as 80 instead of saved 95, skipped restoration forever unless the user selected Restore or quit.
   - Fix: Completion/disconnect checks no longer require the override still to be active. A regression test reproduces the mismatch.
   - If skipped: The user can remain on the wrong charge limit after automatic system restoration.

2. **Recovery failures could be hidden or lose their record** (`Sources/SmartCharge.swift`, `chargeToFullNow` and `restoreIfFinished`).
   - What this is: Failed system calls must preserve the original limit and report failure.
   - Problem: An unreadable state silently returned success to the menu, and a rejected override discarded its record even if the reported limit had changed. A pending retry also unnecessarily required battery telemetry.
   - Fix: Failed state queries throw when recovery is outstanding. Clear rejected-request records only after verifying the unchanged original limit. Retry an already-started restoration without requiring battery telemetry. Tests cover all three cases.
   - If skipped: Recovery can be hidden, delayed, or become impossible after a partial mutation.

3. **Binary downloads lacked license notices** (`build.sh`).
   - What this is: The app includes an MIT-licensed charging adapter.
   - Problem: Notices existed in the source repo but were absent from the distributed app.
   - Fix: Copy both project license and third-party notices into bundle Resources before signing. Compare bundled files against originals during release checks.
   - If skipped: Binary recipients would not receive the required attribution.

## Should fix — fixed in 1.1.2

4. **Below-full charge could be announced as Fully Charged** (`Sources/Battery.swift`, `status`).
   - What this is: The tooltip and accessibility label use the basic battery status.
   - Problem: macOS can report its charged flag at a configured limit below 100.
   - Fix: Require displayed 100 as well as the charged flag for Fully Charged. Preserve explicit limit/hold details in the menu; add a regression test.
   - If skipped: The icon’s spoken label and tooltip could contradict the charge-limit menu.

## Verification and scope

Read every production Swift file, tests, build/test scripts, README, design notes, charging test record, prototype source/documentation, ignore rules, and license notices. No external dependencies or network code. Production has no Accessibility use, shell execution, privileged helper, or polling timer. Scratch probes and research clones outside the repository are not shipped.

Passed regression suite, optimized build, strict bundle signature validation, license-content comparisons, icon rendering checks (0, 9, 85, 100, unknown; charging and connected), and native menu inspection on Apple silicon/macOS 26.5.2. Earlier real-device override/restoration and SIGKILL/reopen results are documented separately; new edge cases use a fake private client and do not alter hardware policy. Live readback remains 100 with no active override or saved recovery record.

Installation and login startup use normal macOS controls, documented in README. No custom installer, updater, settings window, or login helper added. Quit/restore before deleting the app so an outstanding recovery record is not abandoned.

Verdict: All concrete audit findings fixed. Suitable for local daily use with the documented private-API and platform-validation limits; not a signed/notarized public-distribution guarantee.

Not checked: physical full-charge or unplug cycles, sleep/wake, login/reboot startup, OBC-only hold, physical VoiceOver/right-click use, Intel, older macOS, multiple displays, or long-duration energy measurements. Private PowerUI calls are synchronous and can change with macOS updates. A force-quit needs reopening for recovery; finish or restore an app-owned override before changing the limit elsewhere.

## Follow-up audit — 1.1.10, November 13, 2026

Reviewed current production sources, regression tests, build/test scripts, current README and linked verification/charging docs, license packaging, and GitHub repository/release metadata. GitHub main matched the local commit; no open issues or pull requests. The 1.1.9 local release archive SHA-256 matched GitHub’s published asset digest.

**Fixed:** missing or unrecognized IOKit power-source state was interpreted as battery power. That could trigger charge-limit restoration on an incomplete reading. The shared Battery parser now accepts only explicit AC or Battery state; other values return unavailable. The added test verifies both missing/unknown states and proves incomplete telemetry does not issue a restoration call or discard the saved 95% limit. Previously started recovery still retries according to the existing tested behavior.

Passed the full regression suite, optimized build, shell syntax checks, strict installed-bundle signature check, bundled license comparisons, all repository Markdown local-link checks, and live menu opening after installation. Existing slow-charger and all-percentage width checks passed. Live policy before and after installation: limit 100%, no active override, no saved restoration record. Tests use an isolated fake charging client and isolated notification name; this audit did not change real charging policy.

No dependencies, polling, helper, architecture changes, or cosmetic redesign added. No other concrete blocking defect found in the reviewed scope. The release binary is Apple silicon; Intel users must build from source and remain untested.

Not repeated: the ten-minute idle run, real force-quit charging override, physical charger transitions/full-charge cycle, VoiceOver interaction, login/reboot, Intel, or older macOS. Private macOS charging interfaces remain the principal compatibility risk; source-build/notarization limitations still apply.

## Share-readiness check — 1.2.1, November 13, 2026

Downloaded all three assets from the public GitHub 1.2.1 release. The extracted application bundle matches the installed Applications bundle byte-for-byte; its strict code signature validates. The release icon PNG and README banner match the current repository files byte-for-byte. Bundle version/build are 1.2.1/14 and both icon keys identify AppIconGraphite. Graphite/silver palette, app name, tagline, repository description, and brand guide agree. Earlier green release notes remain historical records.

The full regression suite passed. A fresh source tree exported from Git built and signed successfully using the committed icon assets, with no untracked files required. All local Markdown and image links resolve. No new runtime bug or branding mismatch was found. Clarified in README that the prebuilt download is arm64 only; Intel source builds remain untested.

Ready to share as an open-source utility with the stated installation limits. It is not a notarized, friction-free consumer download: Gatekeeper may block the ad-hoc-signed binary, and private charging interfaces can change. No charging policy was changed during this pass.

Not repeated: physical charging/recovery cycles, long idle run, Intel/older macOS, or tinted appearance modes. No additional dependencies or features added.

## Follow-up audit — December 27, 2026 (unreleased)

Reviewed all production sources, tests, scripts, and docs, plus the published 1.2.1 archive contents.

**Fixed:**

- A failed charge-limit restoration canceled every quit request, including logout. Quitting now offers Quit Anyway or Cancel and keeps the saved limit for the next launch.
- Alerts opened from the menu did not bring the app forward. They now do.
- The menu’s information block had no accessibility name. It now exposes its text as the item title.
- `build.sh` kept leftover files from earlier builds in the signed app. It now starts clean.
- Each test run left another empty preferences file in `~/Library/Preferences`. Tests now reuse one name.
- `notarize.sh` produced a filename that did not match the README download link.
- Quit was available only by right-click or Control-click, with no keyboard or VoiceOver route. It is now also the last item in the main menu.
- Added a GitHub Actions workflow for tests and the build. It has not run yet.

The quit, alert, and menu-label fixes were checked in a scratch build with a separate bundle identifier and the private charging client disabled. No real charging policy was changed.

**Open:** if someone changes the charge limit in System Settings during an override, the app later puts the older saved limit back.

Not repeated: physical charging cycles, real VoiceOver use, sleep/wake, login/logout, Intel, or older macOS.
