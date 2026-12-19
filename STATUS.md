# Status

## Current step: Step 5 (hydration and reminders). Approved, waiting for a green CI run

**Step 4 is done and verified.** Run `50447726976` on commit `beeda5e` (19 Dec 2026) succeeded: "Executed 52 tests, with 0 failures", and the Release build check reported "no demo recognizer or sample data in the binary". The reviewer approved moving on to Step 5.

The reviewer approved Step 5 on 19 Dec 2026, and it's committed and pushed as "Step 5: hydration logging and local reminders". This is its first CI run: the reviewer runs the iOS check and expects **68 tests passing**, plus the Release check.

Do not start Step 6 until the reviewer confirms that run is green.

### Reviewer decision (Step 5)

**Keep the 60-reminder cap.** iOS allows at most 64 pending local notifications per app, so planning at most 60 is the usual approach. Active users stay topped up because the schedule is rebuilt:
- when the app opens (`RootView.onAppear`);
- **every time it returns to the foreground** (`scenePhase` becomes `.active`, in `NutritionApp.swift`);
- after any change to settings or drinks.

So reminders only run out if the app isn't opened for about 2 days at a 30-minute interval, or about 7 days at 90 minutes.

## Step 5: what was built

### Drinks are saved now
- A new SwiftData model, `SavedWaterEntry`, holds each drink's ID, time, day, volume (US fl oz) and name. `WaterStore` saves, edits and deletes drinks, in the same pattern as `MealStore`.
- **One shared container.** `LogStorage.container(inMemory:)` holds meals, foods and drinks, and both stores use it. Adding the new model to the existing store is a lightweight SwiftData migration, so saved meals stay.
- Each drink copies its shortcut's size and name when logged, so changing a shortcut later never changes past drinks (the Step 2 check still holds).
- If storage can't open, drinks fall back to memory too. The warning now reads "Meals and drinks can't be saved right now".

### Logging water on Today
- **One tap on a cup or bottle** adds that volume to the selected day straight away. An earlier day gets the drink at noon.
- **Immediate feedback**: a success haptic, a VoiceOver announcement ("Added 24 fluid ounces. Total 32 fluid ounces."), and an **"Added 24 fl oz bottle · Undo"** bar at the bottom.
  - The bar hides after 5 seconds, or 12 with VoiceOver on.
  - **Undo** deletes exactly the drink just added.
- **Custom** now opens a small sheet: an amount in fl oz and an optional name. Add is disabled until the amount is above 0. The hint suggests it for part of a bottle, such as 12 fl oz.
- The Custom placeholder and the `PendingFeature` placeholder type are gone.

### Drink history
- Tap a drink to edit its amount, name or time; the time stays on that drink's day. The editor has **Delete drink** with a confirmation, and you can also swipe left to delete.
- Amounts must be above 0.

### Water reminders (`NutritionApp/Reminders/`)
- **`ReminderPlanner`** is pure and tested. It plans reminders from the start time to the end time (both included), every interval, from now on, for up to 7 days.
  - It stays within 60 pending requests, because iOS allows 64.
  - Once today's water goal is met, it **skips the rest of today** and starts again at tomorrow's start time.
  - Reminder IDs come from the time (`water-reminder-YYYYMMDD-HHmm`), so planning twice gives the same IDs.
- **`ReminderCoordinator`** keeps the scheduled reminders in line with the settings.
  - Every sync first **removes all of this app's pending water reminders**, then adds the new plan. Syncs run one at a time, so changing the schedule never leaves old or duplicate reminders.
  - It **asks for notification permission only when reminders are on** and the app hasn't asked yet. Opening the app with reminders off never asks.
- **When it syncs**: after any change to preferences, after any drink is added, edited, deleted or undone (which is how reaching the goal stops today's reminders), and whenever the app comes to the foreground (which tops up the days ahead).
- **Notification text is generic**, "Time for some water / A quick drink keeps your day on track.", with no amounts or goals, because it can show on the lock screen.
- **Notifications denied**: Settings shows "Notifications are turned off for this app, so no reminders will be sent. Water logging still works." with **Open Settings**. Logging water is unaffected.
- **Wording**: the Settings and setup footers now describe how reminders actually behave. Setup says permission is asked when you finish setup with reminders on.
- **No reminders when water isn't tracked.**

## Files changed in Step 5

- **New**
  - `NutritionApp/Storage/LogStorage.swift`
  - `NutritionApp/Storage/WaterStore.swift` (`SavedWaterEntry` and `WaterStore`)
  - `NutritionApp/Reminders/ReminderPlanner.swift`
  - `NutritionApp/Reminders/ReminderScheduler.swift` (`NotificationCenterClient`, `SystemNotificationCenter`, `ReminderInput`, `ReminderCoordinator`)
  - `NutritionApp/Views/Water/DrinkToast.swift` (the Undo bar and `CustomDrinkView`)
  - `NutritionAppTests/WaterTests.swift`
- **Changed**
  - `NutritionApp/State/AppState.swift`: `waterStore`, `reminders`; `addWater` and `addCustomWater` (throwing, returning the entry for Undo), `water(id:)`, `updateWater`, `deleteWater`, `refreshReminders`; preference changes resync reminders.
  - `NutritionApp/App/NutritionApp.swift`: opens one shared container, passes the water store and reminders, refreshes reminders on appear and on returning to the foreground.
  - `NutritionApp/Storage/MealStore.swift`: uses `LogStorage`.
  - `NutritionApp/Models/LogModels.swift`: `WaterEntry.id` can be set.
  - `NutritionApp/Views/Today/TodayView.swift`: logging feedback, Undo, the Custom sheet, error alert.
  - `NutritionApp/Views/Water/DrinkHistoryView.swift`: editing and deleting.
  - `NutritionApp/Views/Settings/SettingsView.swift`: the notifications-off note, new reminder footer.
  - `NutritionApp/Views/Setup/SetupView.swift`: new reminder footer.
  - `NutritionApp/Views/Shared/StorageWarningView.swift`: wording covers drinks.
  - `NutritionApp/Views/Shared/Theme.swift`: the `PendingFeature` placeholder is removed.
  - `NutritionAppTests/PreferencesTests.swift`: two tests use `try` with the now-throwing `addWater`.
  - `STATUS.md`

## Step 5 checks

### Unit tests written (`WaterTests.swift`, 16 tests, not yet run)

| Spec acceptance check | Tests |
|---|---|
| One 8 oz cup and one 24 oz bottle total 32 fl oz | `testCupAndBottleTotalThirtyTwo` (also checks they're saved) |
| Undoing the bottle leaves 8 fl oz | `testUndoingTheBottleLeavesEight` |
| A partial bottle can be logged as a custom amount | `testPartialBottleAsCustomAmount` (12.5 fl oz; 0 and negative amounts are refused) |
| Changing the schedule replaces old reminders without duplicates | `testChangingTheScheduleReplacesOldRemindersWithoutDuplicates` (the same schedule twice, then a new one: only the new plan is left, with no duplicate IDs and no old 8:00 reminders) |
| Denying notifications leaves water logging fully usable | `testDenyingNotificationsLeavesWaterLoggingUsable` (permission denied, nothing scheduled; adding, undoing and custom amounts still work) |

Also covered:
- the planner's times, past times skipped, and the request limit with unique IDs;
- reaching the goal stops today's reminders and resumes tomorrow at the start time;
- nothing is planned when reminders are off or the hours are invalid;
- turning reminders off removes them all;
- permission is asked for only when reminders are on;
- nothing is scheduled when water isn't tracked;
- editing and deleting a drink keeps it on its day, and the change is saved;
- a drink on an earlier day goes to that day.

If everything passes, the expected total is **68 tests**: 52 earlier plus 16 new.

### Not run / can't be verified yet

- [ ] Build, tests (expected 68) and the Release check on GitHub Actions: pushed, waiting for the reviewer to run it.
- [ ] **On a real iPhone or simulator**:
  - the notification permission prompt appears only after turning reminders on;
  - reminders actually arrive at the chosen times and stop after reaching the goal;
  - the Undo bar, the haptic and the VoiceOver announcement;
  - larger text and dark mode on the new sheets.
- [ ] **Reminders while the app is open**: iOS doesn't show a local notification while the app is in the foreground, because no notification delegate is set. Test reminders with the app in the background or the phone locked.
- [ ] **Rescheduling on a device**: after changing the schedule, the number of pending reminders should match the plan. The unit test uses a fake notification centre, so it doesn't prove this on a real device.
- [ ] **Upgrading an existing store**: adding `SavedWaterEntry` to an install that already has saved meals should migrate automatically. CI starts from an empty store every time, so it can't check this.

## For the reviewer to inspect

1. ~~How far ahead reminders reach~~: decided. Keep the 60 cap, and refresh on foreground (see Reviewer decision).
2. **Notifications denied**: the reminder switch stays on, and Settings explains that notifications are off. An alternative is to switch reminders off automatically. Which do you prefer?
3. **Drinks on an earlier day** are logged at noon. Showing that date prominently, including on the save action, is part of Step 6.
4. **The Undo bar** shows for 5 seconds, or 12 with VoiceOver on.
5. **The notification wording** is generic on purpose, so nothing personal shows on the lock screen.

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

- The Step 5 code has never been compiled, so expect a round of fixes on the first CI run.
- Still open from earlier steps:
  - no real photo recognizer yet (decided: after Steps 5 and 6);
  - "Clear local data" is disabled (Step 7);
  - the food values need checking before release;
  - there are no UI tests or screenshots, and no real app icon.

## Next step

The reviewer runs the iOS check on "Step 5: hydration logging and local reminders". If it fails, I read the errors from the annotations and fix them. Once it's green with 68 tests and the Release check passes, Step 6 (calendar and history) can start when the reviewer asks.

## History

- **Step 1** (approved): Today, week strip, month calendar, meal detail, drink history, Settings and sample data. Light accent `#116E67`, dark `#3FB5AA`. The week starts on the locale's first day. `Meal.title` is optional.
- **Step 2** (approved): skippable first-launch setup (what to track, targets, drinks, reminders); preferences saved in UserDefaults; every choice editable in Settings. Skip keeps the previous choice. Reminder choices are saved but nothing is scheduled (Step 5).
- **CI** (verified): a manual `ios-check.yml` on `macos-latest` runs XcodeGen, then builds and tests on the newest iOS 17+ iPhone simulator and uploads results. Errors appear in the run summary and as annotations. The repository is `halofactory549-png/nutrition-app` (public).
- **Step 3** (approved and verified): Log meal offers Take photo or Enter manually, and both lead to one review screen. There's a bundled 26-food list with values per 100 g and documented servings, and a separate `NutritionCalculator`: unrounded sums, and missing data never counts as zero. Meals are saved with SwiftData, keeping the values they were saved with, and can be edited and deleted. There's a warning when storage fails. Run `50444941398` on `71b8954` executed 26 tests with 0 failures. Decisions: check food values before release; manual foods need all four values; reopened manual foods scale with their amount; listed foods are marked as estimates.
- **Step 4** (approved and verified): Take photo asks for the camera only after it's tapped. Draft photos are only temporary files, deleted on retake, cancel, manual entry and save, and cleaned up at launch. They never go into SwiftData. A replaceable `FoodRecognitionService` is kept separate from the nutrition calculator. Production uses `UnavailableRecognitionService`, which never returns results, so Take photo offers manual entry; the demo recognizer exists only in `#if DEBUG`. "What's on your plate?" lets the user correct foods, answer questions (with Not sure), and confirm before any calories appear. Unmatched foods are named and block saving, and repeated Save taps can't duplicate a meal. The iOS check also builds Release and scans the binary for demo or sample code. Run `50447726976` on `beeda5e` executed 52 tests with 0 failures and passed the Release check. Decision: the real vision model stays open until after Steps 5 and 6 and a real-iPhone test.

