# Status

## Current step: Step 7 (privacy and keeping the app free). Built, pushed, waiting for CI and review

Step 6 was approved and verified (77 tests, see History). This run made the Step 6 cleanup and built Step 7. It was committed as "Step 7: privacy controls, clear data, and offline checks" and pushed to `main`; the CI result is recorded below once the run finishes.

This is the last build step in SPEC.md. The release review (SPEC.md §6) needs a Mac and a real iPhone.

## Step 6 cleanup: future dates are blocked

- `AppState.canSelect(_:)` allows only today and earlier, and `select(_:)` ignores future days.
- In the week strip and month calendar, future days are dimmed and can't be tapped. VoiceOver reads them as "Not available yet".
- Because a future day can never be selected, nothing can be logged on it.
- After midnight, the new day becomes selectable.

## Step 7: what was built

### Clear all local data (Settings → Data)
- **Clear all local data** asks first: "This deletes every meal, drink and setting on this iPhone. It can't be undone." The button is **Clear everything**.
- `AppState.clearAllData()` deletes:
  - every saved meal and food item, and every drink, from SwiftData (new `deleteAll()` on both stores);
  - the in-memory logs;
  - all draft photos;
  - saved preferences and the setup flag (the UserDefaults keys themselves are removed);
  - all pending water reminders, because default preferences have reminders off.
- The app then opens first-launch setup, as on a fresh install.
- **Deleting single records** (meals from meal detail, drinks from drink history) is unchanged and now covered by a dedicated test.

### Privacy and free use
- **Settings has a new Privacy section**:
  - everything stays on the iPhone, with no account and nothing sent anywhere;
  - meal photos are temporary;
  - logging, water and history work offline;
  - the app is free, with no subscription, payment or credits.
- **When analysis needs a connection**: `RecognitionAvailability.needsConnection` and `RecognitionError.noConnection` were added for a future online recognizer. Both show the same message, "Photo analysis needs an internet connection. Connect and try again, or enter the meal manually. Logging, water and history all work offline."
  - If the service needs a connection, this is shown **before** the camera is requested.
  - If the connection drops during analysis, it's shown with Try again, Retake and Enter manually.
- **A new CI privacy check** runs first in the iOS check. It fails the run if app code contains networking, diagnostic logging, tracking/advertising or StoreKit:
  - networking: `URLSession`, `Network`, URLs;
  - logging: `print`, `NSLog`, `os_log`, `Logger`;
  - tracking/advertising: `AdSupport`, `AppTrackingTransparency`;
  - payments: `StoreKit`.
  
  The current code has none of these, so meal photos, food names and health details can't reach any log or network.
- **No simulated AI in production**: the Release build check from Step 4 still runs on every CI run.

## Files changed in this run

- **New**
  - `NutritionAppTests/PrivacyTests.swift`
- **Changed**
  - `NutritionApp/State/AppState.swift`: `canSelect`, future-proof `select`, `clearAllData()`.
  - `NutritionApp/Storage/MealStore.swift`, `NutritionApp/Storage/WaterStore.swift`: `deleteAll()`, `storedRecordCount()`.
  - `NutritionApp/Views/Today/WeekStripView.swift` (`DayCell.isFuture`), `NutritionApp/Views/Calendar/MonthCalendarView.swift`: future days disabled.
  - `NutritionApp/Views/Settings/SettingsView.swift`: Clear all local data with confirmation, the Privacy section.
  - `NutritionApp/Recognition/FoodRecognition.swift`: `needsConnection`, `noConnection`, `RecognitionMessages`.
  - `NutritionApp/Photo/PhotoMealFlow.swift`: the connection cases.
  - `NutritionAppTests/HistoryTests.swift`: the month test now uses a past date, and checks that a future one is ignored.
  - `.github/workflows/ios-check.yml`: the privacy check step.
  - `STATUS.md`

## Step 7 checks

### Unit tests (`PrivacyTests.swift`, 6 tests)

| Spec acceptance check | How it's checked |
|---|---|
| Core logging and history work offline | The app has no networking code, which the CI privacy check enforces. Every logging, water and history test runs with no network and no account. |
| No payment or credit balance is required for photo analysis | `testNoPhotoAnalysisMessageAsksForPaymentOrCredits` (no analysis message mentions a subscription, payment, credits, a trial, upgrading or unlocking), and the CI check that StoreKit isn't imported |
| The app explains when photo analysis needs a connection | `testAnalysisNeedingAConnectionIsExplainedBeforeTheCamera` and `testLosingTheConnectionDuringAnalysisOffersRetryAndManual` |
| Users can delete individual records and clear their local data | `testIndividualMealsAndDrinksCanBeDeleted` and `testClearAllDataLeavesNothingBehind`. The second checks there are zero meal, food and drink records, the preference keys are gone, there are no draft photos and no pending reminders, setup is reset, and a relaunch starts fresh. |
| Production builds contain no simulated AI results | The existing Release build and binary check |

Also: `testFutureDatesCantBeSelectedOrLoggedOn` (Step 6 cleanup).

The expected total is **83 tests**: 77 earlier plus 6 new.

### Needs a Mac or a real iPhone (can't be done from CI)

- [ ] **Offline by hand**: in airplane mode, log meals and water, browse history, and open Take photo, which should show the unavailable or connection message.
- [ ] **Clear all local data** on a device, then relaunch: setup should appear with nothing logged and no reminders pending.
- [ ] **Privacy check**: the CI check scans app code only. Linked system frameworks aren't inspected; there are no third-party packages.
- [ ] **SPEC.md Step 7 items for later**:
  - choosing and testing a real recognizer, on-device first;
  - model and nutrition-data redistribution rights;
  - memory, speed and device coverage;
  - and, if a hosted option is ever needed, cost per analysis and **consent before a photo leaves the phone**.
- [ ] **Release review (SPEC.md §6)**: real-iPhone tests with simple and mixed meals, measured errors and costs, and the oldest supported hardware.

## For the reviewer to inspect

1. **What Clear all data does**: it also resets preferences and returns to setup. Should it keep the settings and delete only the logged data?
2. **Future days** are dimmed and can't be tapped. The banner's "later day" text is now unreachable but harmless.

**Still open from Step 5**:
- When notifications are denied, the reminder switch stays on and Settings explains why. Should it switch reminders off instead?
- Device checks:
  - reminders arrive at the chosen times and stop after the goal is reached;
  - none show while the app is open (no notification delegate is set);
  - the pending count matches the plan after a schedule change;
  - an existing store with saved meals upgrades to include drinks.

**Still open from Step 4's review**:
- In production, Take photo explains that analysis isn't available and offers manual entry, without asking for the camera. Is that the behaviour you want?
- Choosing a library photo is offered only when there's no camera. Should real iPhones offer it too?
- The assumption notes are shown during review but not saved with the meal.

**Hand checks still open from Steps 1–4**:
- No camera prompt on opening the app, larger-text wrapping, VoiceOver, and no sample data in a real launch.
- The setup flow by hand, and number fields committing when you tap Next or Done.
- The Log meal screens and editing.
- With `-DemoRecognition`: Choose a photo should land on the preview, not bounce back to the Log meal choice.

## Open issues

- No real photo recognizer yet. That's the next decision, followed by a real-iPhone test.
- The food values need checking against FoodData Central before release.
- There are no UI tests or screenshots yet, and no real app icon.

## Next step

Wait for the iOS check (expected: 83 tests plus the privacy and Release checks). Then the reviewer reviews Step 7. After that, the work moves to the real-device release review in SPEC.md §6.

## History

- **Step 1** (approved): Today, week strip, month calendar, meal detail, drink history, Settings and sample data. Light accent `#116E67`, dark `#3FB5AA`. The week starts on the locale's first day. `Meal.title` is optional.
- **Step 2** (approved): skippable first-launch setup (what to track, targets, drinks, reminders); preferences saved in UserDefaults; every choice editable in Settings. Skip keeps the previous choice. Reminder choices are saved but nothing is scheduled (Step 5).
- **CI** (verified): a manual `ios-check.yml` on `macos-latest` runs XcodeGen, then builds and tests on the newest iOS 17+ iPhone simulator and uploads results. Errors appear in the run summary and as annotations. The repository is `halofactory549-png/nutrition-app` (public).
- **Step 3** (approved and verified): Log meal offers Take photo or Enter manually, and both lead to one review screen. There's a bundled 26-food list with values per 100 g and documented servings, and a separate `NutritionCalculator`: unrounded sums, and missing data never counts as zero. Meals are saved with SwiftData, keeping the values they were saved with, and can be edited and deleted. There's a warning when storage fails. Run `50444941398` on `71b8954` executed 26 tests with 0 failures. Decisions: check food values before release; manual foods need all four values; reopened manual foods scale with their amount; listed foods are marked as estimates.
- **Step 4** (approved and verified): Take photo asks for the camera only after it's tapped. Draft photos are only temporary files, deleted on retake, cancel, manual entry and save, and cleaned up at launch. They never go into SwiftData. A replaceable `FoodRecognitionService` is kept separate from the nutrition calculator. Production uses `UnavailableRecognitionService`, which never returns results, so Take photo offers manual entry; the demo recognizer exists only in `#if DEBUG`. "What's on your plate?" lets the user correct foods, answer questions (with Not sure), and confirm before any calories appear. Unmatched foods are named and block saving, and repeated Save taps can't duplicate a meal. The iOS check also builds Release and scans the binary for demo or sample code. Run `50447726976` on `beeda5e` executed 52 tests with 0 failures and passed the Release check. Decision: the real vision model stays open until after Steps 5 and 6 and a real-iPhone test.
- **Step 5** (approved and verified): drinks are saved with SwiftData in a container shared with meals. One tap adds a drink, with a haptic, a VoiceOver announcement and an Undo bar. Custom takes any amount above 0, and drink history can be edited and deleted. Local water reminders run between the start and end times; permission is asked only when they're turned on. Every sync replaces all pending water reminders, so there are no duplicates, and the rest of the day is skipped once the goal is met. Reminders are capped at 60 and topped up when the app opens or returns to the foreground. Run `50516582295` on `ccc9fd1` executed 68 tests with 0 failures and passed the Release check. Decision: keep the 60 cap.
- **Step 6** (approved and verified): Today shows a banner when another date is selected, and every meal and water save names the date. Edits on a past day touch only that day, and reminders always go by today's total. Midnight starts a fresh Today (while the app is open, and on returning to it) without touching history. Month navigation works across year-end. Run `50517981109` on `08e14ca` executed 77 tests with 0 failures. Decision: block future dates (done at the start of Step 7).

