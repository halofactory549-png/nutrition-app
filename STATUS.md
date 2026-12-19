# Status

## Current step: Step 6 (calendar and history). Written, waiting for review

**Step 5 is done and verified.** Run `50516582295` on commit `ccc9fd1` (19 Dec 2026) was a success: "Executed 68 tests, with 0 failures", and the Release check passed. I started this run myself, now that the GitHub CLI is signed in as `halofactory549-png`.

The Step 6 code and tests are written but **not yet compiled, committed or pushed**. The next iOS check is their first compile.

Do not start Step 7 until the reviewer approves Step 6.

## Step 6: what was built

Most of the plumbing already existed: the week strip and month calendar mark days through `AppState.hasEntries`, which reads the saved meals and drinks. This step makes other days safe to edit and the date unmistakable.

### Viewing another day
- **A banner on Today** whenever another date is selected. It shows the full date (for example "Thursday, December 17, 2026") and says "You're viewing an earlier day. Meals and drinks you add go to this date." It has a **Today** button.
  - This is in addition to the existing toolbar **Today** button, the weekday title and the date subtitle.
- **The water card** says "Drinks you add go to Thu, Dec 17". The VoiceOver labels on the buttons add "to Thursday, December 17".
- The **Undo bar** reads "Added 8 fl oz cup to Thu, Dec 17".
- **Custom amount** shows "Adding to Thursday, December 17" and its button reads **Add to Dec 17**.
- **Drink history** for another day is titled "Drinks, Dec 17" with the full date pinned at the top, and the edit sheet's button reads **Save to Dec 17**.
- **Meals**, already in place from Step 3:
  - Log meal says "Log a meal for Thursday, December 17".
  - The review screen shows the date and "This meal will be saved to this earlier day".
  - Save reads "Save to Dec 17".
  - Editing a saved meal keeps it on its own day.
- **Separate days**: changes on another date touch only that date. Reminders always use **today's** total, read from the clock, so water logged on yesterday can't stop today's reminders.

### Midnight
- `AppState.today` now moves forward through `handleDayChange(now:)`.
  - If you were looking at Today, you move to the new day.
  - If you were looking at another date, it stays selected.
  - Saved history isn't touched.
  - Reminders are re-planned for the new day.
- It runs **at midnight while the app is open** (the system's day-changed notification) and **every time the app returns to the foreground**.
- An injectable `clock` in `AppState` lets tests control "now".

### Calendar
- Month arrows use the new `AppState.month(byAdding:to:)` and `startOfMonth`, which work across year boundaries (December 2026 → January 2027 and back).
- The calendar's **Today** button and the Today banner both return to the current day from any month or year.

## Files changed in Step 6

- **New**
  - `NutritionApp/Views/Today/OtherDayBanner.swift`
  - `NutritionAppTests/HistoryTests.swift`
- **Changed**
  - `NutritionApp/State/AppState.swift`: `today` can move forward, an injectable `clock`, `handleDayChange(now:)`, `startOfMonth`, `month(byAdding:to:)`, `isSameMonth`; reminders read the current time from `clock`.
  - `NutritionApp/App/NutritionApp.swift`: midnight and return-to-foreground rollover.
  - `NutritionApp/Views/Today/TodayView.swift`: the banner, and the date passed to water actions.
  - `NutritionApp/Views/Today/WaterCardView.swift`: the "Drinks you add go to…" line and VoiceOver labels.
  - `NutritionApp/Views/Water/DrinkToast.swift`: the day in the Undo bar and the Custom sheet.
  - `NutritionApp/Views/Water/DrinkHistoryView.swift`: the date in the title and header, and "Save to Dec 17" in the editor.
  - `NutritionApp/Views/Calendar/MonthCalendarView.swift`: uses the month helper.
  - `STATUS.md`

## Step 6 checks

### Unit tests written (`HistoryTests.swift`, 9 tests, not yet run)

| Spec acceptance check | Tests |
|---|---|
| Selecting yesterday updates meals, nutrition and water together | `testSelectingYesterdayUpdatesMealsNutritionAndWaterTogether` |
| Adding water to yesterday leaves today's total unchanged | `testAddingWaterToYesterdayLeavesTodayUnchanged`. It also checks that the drink is dated yesterday, that editing and deleting it leave today alone, and that **today's reminders are still scheduled** even though yesterday reached the goal. |
| Crossing midnight starts a fresh day and preserves history | `testCrossingMidnightStartsAFreshDayAndKeepsHistory`, `testMidnightKeepsAnotherSelectedDate` and `testMidnightAcrossYearEnd` |
| Changing months and returning to Today works across year-end | `testMonthNavigationAcrossYearEndAndBackToToday` (December 2026 → January 2027, whose grid has 31 days starting Friday → back, −12 months to 2025, select 2 Jan 2027, then Today) and `testWeekStripSpansTheYearEnd` |

Also covered: days with only a meal or only water are marked (`testDaysWithMealsOrWaterAreMarked`), and editing or deleting a past meal changes only that day.

If everything passes, the expected total is **77 tests**: 68 earlier plus 9 new.

### Not run / can't be verified yet

- [ ] Build, tests and the Release check on GitHub Actions: needs a commit and push. I can start and read the run myself.
- [ ] By hand:
  - the banner and the "go to Thu, Dec 17" labels on a simulator;
  - leaving the app open past midnight, and coming back the next morning;
  - larger text on the banner.

## For the reviewer to inspect

1. **Future dates** can be selected in the week strip and calendar, and you can log on them. The banner then says "a later day". Should future days be read-only, or hidden?
2. **Midnight while you're looking at another date** keeps that date selected. Only someone on Today moves to the new day.
3. **The banner's wording and look**: an accent outline and the full date. It appears on Today only; Log meal and the save buttons show the date their own way.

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

- The Step 6 code has never been compiled, so expect a round of fixes on the first CI run.
- Still open:
  - no real photo recognizer yet (decided: after Steps 5 and 6, then a real-iPhone test);
  - "Clear local data" is disabled (Step 7);
  - the food values need checking before release;
  - there are no UI tests or screenshots, and no real app icon.

## Next step

Commit and push Step 6, then run the iOS check (I can start it and read the result) and fix any failures. Then the reviewer reviews Step 6. Step 7 (privacy and keeping the app free) starts only after approval.

## History

- **Step 1** (approved): Today, week strip, month calendar, meal detail, drink history, Settings and sample data. Light accent `#116E67`, dark `#3FB5AA`. The week starts on the locale's first day. `Meal.title` is optional.
- **Step 2** (approved): skippable first-launch setup (what to track, targets, drinks, reminders); preferences saved in UserDefaults; every choice editable in Settings. Skip keeps the previous choice. Reminder choices are saved but nothing is scheduled (Step 5).
- **CI** (verified): a manual `ios-check.yml` on `macos-latest` runs XcodeGen, then builds and tests on the newest iOS 17+ iPhone simulator and uploads results. Errors appear in the run summary and as annotations. The repository is `halofactory549-png/nutrition-app` (public).
- **Step 3** (approved and verified): Log meal offers Take photo or Enter manually, and both lead to one review screen. There's a bundled 26-food list with values per 100 g and documented servings, and a separate `NutritionCalculator`: unrounded sums, and missing data never counts as zero. Meals are saved with SwiftData, keeping the values they were saved with, and can be edited and deleted. There's a warning when storage fails. Run `50444941398` on `71b8954` executed 26 tests with 0 failures. Decisions: check food values before release; manual foods need all four values; reopened manual foods scale with their amount; listed foods are marked as estimates.
- **Step 4** (approved and verified): Take photo asks for the camera only after it's tapped. Draft photos are only temporary files, deleted on retake, cancel, manual entry and save, and cleaned up at launch. They never go into SwiftData. A replaceable `FoodRecognitionService` is kept separate from the nutrition calculator. Production uses `UnavailableRecognitionService`, which never returns results, so Take photo offers manual entry; the demo recognizer exists only in `#if DEBUG`. "What's on your plate?" lets the user correct foods, answer questions (with Not sure), and confirm before any calories appear. Unmatched foods are named and block saving, and repeated Save taps can't duplicate a meal. The iOS check also builds Release and scans the binary for demo or sample code. Run `50447726976` on `beeda5e` executed 52 tests with 0 failures and passed the Release check. Decision: the real vision model stays open until after Steps 5 and 6 and a real-iPhone test.
- **Step 5** (approved and verified): drinks are saved with SwiftData in a container shared with meals. One tap adds a drink, with a haptic, a VoiceOver announcement and an Undo bar. Custom takes any amount above 0, and drink history can be edited and deleted. Local water reminders run between the start and end times; permission is asked only when they're turned on. Every sync replaces all pending water reminders, so there are no duplicates, and the rest of the day is skipped once the goal is met. Reminders are capped at 60 and topped up when the app opens or returns to the foreground. Run `50516582295` on `ccc9fd1` executed 68 tests with 0 failures and passed the Release check. Decision: keep the 60 cap.

