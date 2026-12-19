# Status

## Current step: Step 3 (food log and nutrition calculations). Review decisions applied, waiting for a final green CI run

Steps 1 and 2 are approved, and their build and unit tests passed on GitHub Actions (details below).

**Step 3 builds and passes its unit tests on GitHub Actions.** Run `50443851624` on commit `406d538` was a success: "Executed 25 tests, with 0 failures". That covers 8 preference tests, 4 meal-title tests, 8 calculator tests and 5 meal-storage tests. The screens themselves haven't been tried on a simulator or device.

Since that run, the storage-failure warning and one test for it have been added. That brings the expected count to **26 tests**, but the new code hasn't been through CI yet. The reviewer runs the iOS check on the pushed commit before Step 4.

Do not start Step 4 until the reviewer confirms that run is green.

## Verified on GitHub Actions (Steps 1 and 2)

- **Run** `50441521537` on commit `eec20c9`, 19 Dec 2026, was a **success**. Every step passed: XcodeGen, project generation, simulator choice, build, and all unit tests.
- **Environment**: Xcode 26.6 (`/Applications/Xcode_26.6.app`), iPhone 17 Pro simulator, iOS 26.5. I took these from the first run's log. The run summary page also lists them.
- **Verified**:
  - [x] The app builds for an iOS simulator.
  - [x] Step 2 unit tests in `NutritionAppTests/PreferencesTests.swift` pass. The test step succeeded, but the run didn't report how many tests ran; the next run will. The tests cover: skipping setup gives usable defaults, water can be tracked without a calorie goal, preferences survive a simulated relaunch, Settings edits are saved, changing a bottle size leaves logged drinks unchanged, older saved data decodes with defaults, and Run setup again keeps choices.
  - [x] Meal title fallback tests pass.
- **Still not verified** (they need the simulator UI, previews or a device, which CI doesn't cover yet):
  - Step 1: no camera prompt on open, larger-text wrapping, VoiceOver, and no sample data in a real launch.
  - Step 2: the setup flow by hand, number fields committing on Next or Done, and preferences after a real relaunch.
- **Getting here took two fixes**: CI now turns build errors into public annotations, so I can read them without signing in, and a placeholder `AppIcon` set was added (Xcode requires one).

## Step 3: what was built

### Log meal
- **Log meal** on Today opens a choice: **Take photo** or **Enter manually**.
  - **Take photo** is a placeholder for Step 4. It says photo analysis isn't ready and offers **Enter manually instead**. There is still no camera code, no permission request, and no camera usage key in Info.plist.
  - **Enter manually** opens the meal review screen.
- **Meal review screen** (`MealReviewView`), the same screen for new and edited meals:
  - Shows the day it saves to. On an earlier day it says so, and the button reads "Save to Dec 17".
  - Time, an optional meal label (suggested from the time of day), and an optional name.
  - A food list: tap a food to edit it, swipe left to remove it, and **Add food** to add one.
  - A meal total. It appears only when every food is complete; otherwise it names the foods that still need details.
  - **Save** is disabled until every food is complete. It saves once, so repeated taps don't create duplicates.
  - **Cancel** asks before discarding changes. Swipe-to-close is blocked while there are unsaved changes. Nothing is written until Save.
- **Add food** (`FoodPickerView`) has a searchable list of the bundled foods, plus **Enter a food manually**.
- **Food editor** (`FoodItemEditor`):
  - For a listed food: amount, plus a unit picker with g, oz and the food's documented servings, each showing its weight, such as "cup (158 g)". The calories, protein, carbs, fat, weight and source update live.
  - **Enter values manually instead** converts a listed food into a manual entry and keeps the current values.
  - For a manual entry: name, optional preparation, amount, unit, and the four values for that portion. An empty field is **missing**, not zero, and the meal can't be saved until it's filled in; type 0 for a real zero. When you reopen a manual food that already has all four values, changing its amount scales them.
  - A "Portion is an estimate" switch, which is on by default for listed foods.
- **Meal detail**: a ⋯ menu with **Edit meal**, which reopens the review screen with the saved values, and **Delete meal**, which asks for confirmation.

### Nutrition calculator (`NutritionApp/Nutrition/`)
- `NutritionCalculator` only derives values from confirmed amounts and food data. It never guesses foods or portions, so photo recognition can be added in Step 4 as a separate service.
- The calculation is the value per 100 g × weight in grams ÷ 100.
- **Household measures** use only the food's documented servings, so 1 cup of white rice is 158 g. Plurals ("2 cups") and g, kg, oz and lb work for any food.
- **No conversion**, such as "slice" for rice: the food is flagged and the editor asks for a weight, a listed serving, or manual values.
- **Missing information is never zero.** A missing amount, a missing value, an unknown food or a missing conversion each leave the food *unresolved*. The meal then has no total and can't be saved.
- **Rounding**: totals add unrounded values, and rounding happens only on screen.

### Bundled food list
- `NutritionApp/Resources/FoodDatabase.json` has 26 common foods, including chicken (grilled and breaded), salmon, eggs, rice, pasta, oats, bread, vegetables, fruit, yogurt, milk, cheese, granola, peanut butter, olive oil and butter.
- Each food has values per 100 g as prepared, plus documented servings.
- `docs/NUTRITION_DATA.md` documents the format and the calculation.
- **Caveat**: the values are approximate USDA FoodData Central figures, not yet checked record by record, and there are no FDC IDs yet. That's listed as a pre-release task.

### Saving (SwiftData)
- `SavedMeal` and `SavedFoodItem` (`NutritionApp/Storage/SavedMeal.swift`) store each meal's ID, time, day, label, optional title and foods.
- Each food keeps its name, preparation, amount, unit, weight, source, food ID, all four values and the estimate flag.
- **Values are saved as calculated.** Reopening an old meal shows the saved values until you change that food or its amount. A newer food list never silently changes old meals.
- `MealStore` handles save, edit and delete, and keeps an in-memory copy by day for the screens. Saving uses the meal's ID, so the same meal is never stored twice.
- Photos never go through this code. That holds for Step 4 too.
- Preferences stay in UserDefaults. **Water is still in memory only**, because saving water is Step 5.
- Previews and `-UseSampleData` don't use SwiftData, so sample meals never reach real saved data.
- A debug-only `-InMemoryMeals` launch argument uses a throwaway store.

## Files changed in Step 3

- **New**
  - `NutritionApp/Nutrition/FoodDatabase.swift`
  - `NutritionApp/Nutrition/NutritionCalculator.swift`
  - `NutritionApp/Nutrition/MealDraft.swift` (MealDraft, DraftItem, ManualNutrients, PreservedValues)
  - `NutritionApp/Storage/SavedMeal.swift`
  - `NutritionApp/Storage/MealStore.swift`
  - `NutritionApp/Resources/FoodDatabase.json`
  - `NutritionApp/Views/LogMeal/LogMealView.swift`
  - `NutritionApp/Views/LogMeal/MealReviewView.swift` (also holds `NutrientRows`)
  - `NutritionApp/Views/LogMeal/FoodItemEditor.swift`
  - `NutritionApp/Views/LogMeal/FoodPickerView.swift`
  - `NutritionAppTests/MealLogTests.swift`
  - `docs/NUTRITION_DATA.md`
- **Changed**
  - `NutritionApp/Models/LogModels.swift`: Nutrients is Codable and can be multiplied; FoodItem gains `sourceID`; FoodItem and Meal IDs can be set; adds the meal label suggestion.
  - `NutritionApp/State/AppState.swift`: meal store, food list, `newMealDraft`, `meal(id:)`, `saveMeal`, `deleteMeal`; `log(for:)` reads saved meals.
  - `NutritionApp/App/NutritionApp.swift`: opens the SwiftData store; adds `-InMemoryMeals`.
  - `NutritionApp/Views/Today/TodayView.swift`: Log meal opens the new sheet; meal links use IDs.
  - `NutritionApp/Views/Today/MealsSectionView.swift`: meal links use IDs.
  - `NutritionApp/Views/Meal/MealDetailView.swift`: looks the meal up by ID; adds Edit and Delete; new estimate wording.
  - `NutritionApp/Views/Shared/Theme.swift`: meal routes use IDs; the Log meal placeholder is removed.
  - `NutritionApp/Views/Settings/SettingsView.swift`: Data footer text.
  - `NutritionApp/Preview Content/SampleData.swift`: sample days are built once, so meal IDs stay stable in previews.
    - `.github/workflows/ios-check.yml`: a new step posts the "Executed N tests" line as a notice and in the summary, so a green run shows how many tests ran.
  - `STATUS.md`

## Step 3 checks

### Unit tests (in `MealLogTests.swift`, all passed in run 50443851624)

- [x] **Acceptance: a 150 g serving at 200 cal per 100 g contributes 300 cal**, both directly and through a food item. Also 1 cup (150 g) gives 300, "2 cups" gives 600, and oz converts correctly.
- [x] **Acceptance: editing a portion updates all four values**: 100 g gives 200/10/30/5, and 250 g gives 500/25/75/12.5.
- [x] **Acceptance: saving, editing and deleting a meal updates the correct day**:
  - saving to yesterday changes yesterday only;
  - editing to 50 g replaces the meal (still one meal, 100 cal);
  - a simulated relaunch keeps it;
  - deleting empties yesterday;
  - today stays at 0 throughout.
- [x] **Acceptance: cancelling a draft leaves daily totals unchanged**, for both an abandoned new meal and a cancelled edit, including after a simulated relaunch.
- [x] Missing data is never zero: a missing value, an unknown food or a missing amount leaves no total, the meal can't be saved, and the food is named.
- [x] A missing conversion asks for a weight instead of guessing; an explicit 0 counts as a value.
- [x] Unrounded sums: 100.4 + 100.4 shows as 201, where rounding each food first would give 200.
- [x] Saving the same meal twice keeps one meal.
- [x] Saved values stay the same with a newer food list, and only change when the amount is edited.
- [x] The bundled food list loads, IDs are unique, values aren't negative, and servings are positive.
- [x] Meals are kept in memory when no store is given (the preview path).

### Not run

- [ ] By hand on a simulator or device: the Log meal flow, adding and editing foods, the unit picker, the manual fields, Save to an earlier day, Cancel and discard, Edit and Delete from detail, saved meals after a real relaunch, larger text, VoiceOver and dark mode on the new screens.

## Review decisions (Step 3, approved by the reviewer)

1. **Food values**: keep the approximate list for now, and check every record against FoodData Central, with FDC IDs, **before release**.
2. **Manual foods** keep requiring all four values; 0 is allowed.
3. **Scaling**: reopening a complete manual food and changing its amount scales its values. New entries are never rescaled.
4. **Estimate flag**: on by default for listed foods, off for manual ones.
5. **Take photo** stays a placeholder until Step 4.
6. **Storage failure now shows a warning.** If the on-device meal store can't open, Today shows a warning card: "Meals can't be saved right now… Meals you log will be lost when the app closes." The review screen also says the meal will only be kept until the app closes.
   - Files: `NutritionApp/Views/Shared/StorageWarningView.swift` (new), plus `AppState.mealStorageFailed`, `NutritionApp.swift`, `TodayView.swift` and `MealReviewView.swift`.
   - Test: `testStorageFailureFlagIsCarriedToTheState`.
   - Not verified: how the warning looks on a device. A real storage failure can't easily be forced, so check it in the "Today with warning" preview.

**Still open from earlier steps**: water is in memory only and Custom drink is a placeholder (Step 5); "Clear local data" is disabled (Step 7); there are no UI tests or screenshots yet.

## Open issues

- The Step 3 screens have only been compiled, not used. Try them on a simulator or device before release.
- The food list needs checking against its source before release.
- There is no real app icon yet, only the empty placeholder set.

## Next step

The reviewer runs the iOS check on the commit "Step 3: food log and nutrition calculations". If it's green with 26 tests, Step 3 is done. Start Step 4 (AI photo analysis) only after the reviewer approves.

## History

- **Step 1** (approved): Today, week strip, month calendar, meal detail, drink history, Settings and sample data. Light accent `#116E67`, dark `#3FB5AA`. The week starts on the locale's first day. `Meal.title` is optional.
- **Step 2** (approved): skippable first-launch setup (what to track, targets, drinks, reminders); preferences saved in UserDefaults; every choice editable in Settings. Skip keeps the previous choice. Reminder choices are saved but nothing is scheduled (Step 5).
- **CI** (verified): a manual `ios-check.yml` on `macos-latest` runs XcodeGen, then builds and tests on the newest iOS 17+ iPhone simulator and uploads results. Errors appear in the run summary and as annotations. The repository is `halofactory549-png/nutrition-app` (public).
