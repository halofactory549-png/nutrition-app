# Status

## Current step: CI setup before Step 3. Written, waiting for a first run

Steps 1 and 2 are approved. Before Step 3, a manual GitHub Actions check was added so the app can be compiled and tested on a hosted Mac.

Nothing has been compiled or run yet. This machine is Windows with no Mac, Xcode or simulator, so every native check and the unit tests stay **unverified** until the workflow runs.

Do not start Step 3 until the reviewer approves it.

## CI setup (this run)

- **`.gitignore`**: ignores the generated `NutritionApp.xcodeproj` (project.yml is the source), Xcode user data, DerivedData, build output, `.xcresult` bundles, SwiftPM folders, and macOS, Windows and editor clutter.
- **`.github/workflows/ios-check.yml`**, which runs only when started by hand (`workflow_dispatch`) on `macos-latest`, with a 30-minute timeout. Its steps:
  1. Prints the Xcode version and installed simulator runtimes.
  2. Installs XcodeGen with Homebrew and runs `xcodegen generate`.
  3. Picks the newest installed iOS runtime that is 17.0 or later and the first iPhone simulator on it, and fails with a clear message if there is none.
  4. Runs `xcodebuild test` on the `NutritionApp` scheme, which builds the app and runs `NutritionAppTests`. Signing is turned off, since simulator builds don't need it.
  5. Uploads `TestResults.xcresult` as a download, kept 14 days, even when tests fail.
  6. Writes the Xcode version and simulator name and iOS version to the run summary, so they can be copied into this file.
- **SPEC.md** already named both accent shades (`#116E67` light, `#3FB5AA` dark) from the last run, so it didn't change.

### How to run it

1. This folder isn't a git repository yet, and I didn't create one or push anything. Create a GitHub repository, then commit and push this folder.
2. On GitHub, open **Actions → iOS check → Run workflow**.
3. When it finishes, read the summary for the Xcode and simulator versions, and download **TestResults** to see the details. Opening an `.xcresult` needs Xcode, but the log shows each test's pass or fail.

### Cost

macOS runners are free for public repositories. For a private repository, each macOS minute counts as 10 minutes of the free allowance, which is 2,000 minutes a month on the Free plan. Check the allowance under Settings → Billing before running, and leave paid usage (a spending limit above $0) off unless you've approved it. One run should take roughly 5–15 minutes. I haven't checked your account.

### Not verified

- [ ] The workflow itself has never run: the YAML, the simulator-picking script, and whether `macos-latest` has an iOS 17+ iPhone simulator.
- [ ] The first build will probably need compiler fixes, since the Swift code has never been compiled. Paste me the failing log and I'll fix it.
- [ ] No UI tests or screenshots yet. The spec's screenshots of the empty, partial and busy Today screens, in dark mode and larger text, need a UI-test target. Tell me if you want that before Step 3.

## Earlier: Step 2 (approved)

## Step 1 tweaks (as decided in review)

- **Light-mode accent** is now `#116E67`, and dark mode stays `#3FB5AA`. By calculation, `#116E67` is about 6.1:1 on white and 5.4:1 on the grey page background (`#F2F2F7`), which closes the 4.45:1 gap. White text on a `#116E67` fill is about 6.1:1.
- **`Meal.title` is optional.** `Meal.displayTitle` uses the title when it isn't blank. Otherwise it lists the highest-calorie foods: "A", "A and B", or "A, B, and N more". With no foods it uses the meal label. Two sample meals now have no title, so previews show the fallback. `SPEC.md` §5 now lists the optional title.
- Unchanged: XcodeGen, following the phone's locale for the week start, and the placeholder name and bundle ID.

## Step 2: what was built

- **First-launch setup** (`SetupView`):
  - The welcome screen has **Get started** and **Skip setup**.
  - It then asks up to four questions, each with **Next**, **Skip** and **Back**:
    1. What to track: calories, protein, carbohydrates, fat, water. Meals are always shown.
    2. Daily targets: a "Set daily targets" toggle. When it's on, a target field appears for each tracked total, and leaving one empty means no target.
    3. Drinks: the 8 fl oz cup and 24 fl oz bottle can be renamed and resized, and you can add a named bottle with its actual size. Swipe left on a shortcut to remove it.
    4. Water reminders: on/off, start, end and interval. If the end time isn't after the start, Finish stays disabled.
  - The drink and reminder questions only appear when water is tracked.
  - **Skip** on a question restores that question's earlier value and moves on. **Skip setup** finishes at once with the current choices, which are the defaults on first launch.
  - Nothing is saved until setup finishes, so quitting halfway brings setup back on the next launch.
  - No body measurements are asked for.
- **Saving**: `PreferencesStore` saves the preferences as JSON in **UserDefaults**, plus a "setup completed" flag.
  - I chose UserDefaults over SwiftData because this is one small settings record. SwiftData is left for meals and drinks when logging is built.
  - Missing keys decode to defaults at every level (UserPreferences, TrackedMetrics, ReminderSettings, DrinkPreset), so adding a field later won't wipe saved choices.
  - `AppState` saves through a `didSet` on `preferences`, which should also fire for nested edits such as `preferences.goals.calories`. `testSettingsEditsAreSaved` checks this.
- **Number fields**: the decimal pad has no Return key, so setup and Settings put a **Done** button above the keyboard. Next and Finish also end editing first, so a goal typed just before tapping them is kept.
- **Settings** now edits the saved preferences directly: what's shown on Today, daily goals (only for tracked totals), drink shortcuts (rename, resize, add, swipe to delete), and reminders. **Run setup again** reopens setup with your current choices. "Clear local data" is still a disabled placeholder.
- **Today follows the choices**:
  - Untracked totals are hidden, and the nutrition card disappears if no nutrition total is tracked.
  - The water card appears only when water is tracked.
  - Quick-add buttons come from your shortcuts. "cup", "bottle" and "drink" are shown in lowercase, as in "+ 8 oz cup"; custom names keep their capitals.
- **Past drinks don't change** when a shortcut changes, because each drink entry copies the shortcut's name and size when it's logged. Drinks are still in memory only, since saving them belongs to Step 5.
- **Reminders are saved, but nothing is scheduled.** No notification permission is requested and nothing is sent; that's Step 5. The setup and Settings footers say so.
- **Debug-only launch arguments**:
  - `-ResetPreferences` clears saved preferences, so setup shows again.
  - `-UseSampleData` shows the sample days and doesn't save anything.

## Files changed

- **New**
  - `NutritionApp/Models/Preferences.swift`: TrackedMetrics, Goals, DrinkPreset, ReminderSettings (times stored as minutes after midnight), UserPreferences (tolerant decoding) and PreferencesStore.
  - `NutritionApp/Views/Setup/SetupView.swift`
  - `NutritionApp/Views/Shared/PreferenceRows.swift`: rows shared by setup and Settings, covering tracked totals, goals (empty, zero or negative means none), drink shortcuts and reminders.
  - `NutritionAppTests/PreferencesTests.swift`: XCTest unit tests (preferences and meal titles).
- **Changed**
  - `project.yml`: adds the `NutritionAppTests` unit-test target to the app scheme.
  - `NutritionApp/App/NutritionApp.swift`: adds `RootView` (setup or Today), loads saved preferences, and handles the debug launch arguments.
  - `NutritionApp/State/AppState.swift`: saves preferences and setup state, adds `completeSetup` and `restartSetup`, and drinks use the shortcut's display name.
  - `NutritionApp/Models/LogModels.swift`: preference types moved to `Preferences.swift`, `Meal.title` made optional with `displayTitle`, and a comment that drink entries copy their size.
  - `NutritionApp/Views/Settings/SettingsView.swift`: rewritten on the shared rows; adds tracked totals, adding and deleting shortcuts, and Run setup again.
  - `NutritionApp/Views/Today/TodayView.swift`, `NutritionSummaryView.swift`, `WaterCardView.swift`, `MealsSectionView.swift`, `NutritionApp/Views/Meal/MealDetailView.swift`: follow the tracked totals and use `displayTitle`.
  - `NutritionApp/Preview Content/SampleData.swift`: two sample meals have no title; the November sample meal now has two foods.
  - `NutritionApp/Resources/Assets.xcassets/AccentColor.colorset/Contents.json`: light teal is now `#116E67`.
  - `SPEC.md`: §5 Meal now lists the optional title.
  - `STATUS.md`

## Checks

### Done (by reading the code and searching it)

- There is still no camera, notification, permission-request or SwiftData code. Sample data is only referenced inside `#if DEBUG`.
- Contrast by calculation: `#116E67` passes 4.5:1 on both white and `#F2F2F7`.

### Written but not run (no Mac)

These are in `NutritionAppTests/PreferencesTests.swift`. Each test gets its own `UserDefaults` suite.

- [ ] First launch shows setup, and skipping finishes with defaults: water tracked, 8 and 24 oz shortcuts, no goals.
- [ ] Water can have a 64 oz goal with no calorie goal, and logging a cup gives 8 fl oz.
- [ ] Setup choices survive a simulated relaunch (a new `AppState` from the same store).
- [ ] Settings edits (calorie goal, bottle size) survive a relaunch.
- [ ] Resizing or renaming the bottle after logging it leaves the logged entry at 24 fl oz, named "Bottle".
- [ ] Older saved data with missing fields decodes with defaults, including missing fields inside nested types.
- [ ] Run setup again keeps the saved choices.
- [ ] Meal title fallback: title used when present; blank title gives "Chicken, Rice, and 2 more"; two foods give "Granola and Yogurt"; no foods give the label.

### Not run (no Mac / Xcode / simulator)

- [ ] **First simulator check, number fields**: type a goal or bottle size, then tap Next, Finish, Done or Add bottle without pressing anything else. The value should stick. The keyboard Done button and ending editing on Next and Finish are meant to handle this, but I couldn't confirm when SwiftUI commits a number field: unverified.
- [ ] `xcodegen generate`, the build and the unit tests: unverified.
- [ ] Previews: setup (light, and dark at a large text size), Settings, and Today with only some totals tracked: unverified.
- [ ] Simulator: setup flow, skipping, relaunch keeps choices, Run setup again: unverified.
- [ ] Dynamic Type and VoiceOver on setup and Settings: unverified.
- [ ] Step 1 checks are still unverified on a device: no camera prompt on open, larger-text wrapping, no sample data in a real launch.

### Step 2 acceptance checks (unit tests written, none run)

- [ ] Skipping setup still leads to a usable Today screen.
- [ ] A user can track water without a calorie goal.
- [ ] Preferences survive closing and reopening the app. This needs a real relaunch on the simulator, beyond the unit test.
- [ ] Changing a bottle size leaves previous entries unchanged.

## For the reviewer to inspect

1. **Run it**: run `xcodegen generate`, then Product → Test, then launch with `-ResetPreferences` to see setup. Skip setup once, then run it again from Settings.
2. **UserDefaults for preferences**: is that acceptable, rather than SwiftData?
3. **What Skip means**: confirmed. Skip on a question keeps that question's earlier value (the defaults on first launch), and "Skip setup" keeps all current choices, so running setup again never wipes saved settings.
4. **Turning water off** hides the drink and reminder questions in setup, the water card on Today, and those sections in Settings. The saved shortcuts and reminder choices are kept.
5. **No minimum tracked totals**: you can turn off every total, and Today then shows only the week strip and meals.
6. **Shortcut limits**: there's no cap on the number of shortcuts. With three or more plus Custom, the water buttons stack vertically. You can also delete every shortcut, which leaves only Custom.
7. **Size fields** ignore zero or negative values and keep the old size. Clearing a goal field removes that goal.
8. **Reminder interval choices** are 30 min, 1 h, 90 min and 2 h. The validation only checks that the end is after the start; it doesn't allow overnight windows.
9. **Accent color in the spec**: resolved. SPEC.md §2 now names `#116E67` (light) and `#3FB5AA` (dark).
10. **Still open from Step 1**: the + cup and + bottle buttons only add drinks in memory, and Log meal and Custom still open the "not built yet" sheet.

## Open issues and questions

- Nothing has been compiled. Expect a round of compiler fixes on the first Xcode build.
- There is no app icon and no git repository yet. CI exists but has never run.

## Next step

Push to GitHub and run the iOS check, then fix any build or test failures. Start Step 3 (food log and nutrition calculations) only after the reviewer approves.
