# Status

## Current step: Step 4 (AI photo analysis end to end). Approved, waiting for a green CI run

Step 3 is approved and verified: 26 tests, 0 failures (see History).

The reviewer approved Step 4 on 19 Dec 2026, and it's committed and pushed as "Step 4: AI photo analysis flow and tests". It still needs its first CI run: the reviewer runs the iOS check and expects **52 tests passing** and the new Release check passing.

Do not start Step 5 until that run is green.

### Reviewer decisions (Step 4)

1. **Release build check**: added. After the tests, the iOS check now builds the **Release** configuration for a generic iOS Simulator (signing off). It then scans the Release binary for the demo recognizer's and sample data's type names and canned strings, and fails the run if any are found. A clean run posts the notice "Release build checked: no demo recognizer or sample data in the binary." Release compiles without `DEBUG`, so any production code still referring to those debug-only types would also fail to build.
2. **Real vision model**: left open on purpose. Steps 5 and 6 come first, then a real recognizer is plugged into `FoodRecognitionService` and tested on a real iPhone. Until then, the spec's "real photo of a mixed plate" check stays open, and the photo flow works only with the debug demo (`-DemoRecognition`).

### The guardrail: no simulated AI in production

No vision model or cloud service is connected yet, so production builds use `UnavailableRecognitionService`:
- It reports "Photo analysis isn't available in this version of the app yet" and **never returns results**.
- Because it says it's unavailable up front, **Take photo doesn't ask for camera access** in production. It explains this and offers **Enter manually**.
- The canned `DemoRecognitionService` lives in `Preview Content/` inside `#if DEBUG`. It's used only by SwiftUI previews and by debug simulator runs started with `-DemoRecognition`. Unit tests use their own stubs.

So the full photo flow can only be tried in a debug build with `-DemoRecognition`, until a real recognizer is chosen (SPEC.md Step 7).

## Step 4: what was built

### Recognition, kept separate from nutrition (`NutritionApp/Recognition/`)
- `FoodRecognitionService` is the replaceable protocol, with `availability` and `recognize(photoAt:) async throws -> RecognitionResult`.
- A result holds proposed foods (name, preparation, estimated amount, unit, optional food-list match), focused questions, notes on what the photo can't show, and an "unclear" flag.
- There are two kinds of question: **oil or sauce** (None, Add amount, Not sure) and **preparation**, such as grilled or breaded (each option maps to a food-list record, plus Not sure).
- The recognizer never calculates nutrition. After confirmation, `PhotoReview.makeDraft` turns the confirmed foods into an ordinary `MealDraft`, and the existing `NutritionCalculator` works out the values.
- Matching uses the recognizer's suggested food ID or an **exact** name match, never a fuzzy guess.
- Analysis is wrapped in a 30-second timeout.

### The photo flow (`NutritionApp/Photo/PhotoMealFlow.swift` and `Views/Photo/`)
`PhotoMealFlow` is a testable state machine that drives every screen:

1. **Take photo → permission.** Camera access is requested only in `start()`, which runs when the Take photo screen appears, never when Today or Log meal opens.
   - Denied: "Camera access is off", with Open Settings and Enter manually.
   - No camera, such as the simulator: Choose a photo (system photo picker, no permission needed) or Enter manually.
2. **Camera → preview.** The system camera takes one photo, scaled to 2048 px at most and saved as JPEG. The preview has **Analyze meal** and **Retake**.
3. **Analyzing**: a spinner, with Enter manually always available.
4. **Failure screens.** Each keeps the photo visible:
   - unclear or no foods: Retake or Enter manually;
   - timed out or failed: Try again, Retake or Enter manually;
   - unavailable: Retake or Enter manually.
5. **"What's on your plate?"** (`PhotoConfirmView`):
   - The photo stays pinned above the list.
   - Each food shows "About 150 g" with **Edit**; swipe to remove a wrong detection; **+ Add missing food**.
   - The focused questions follow, then "What the photo can't show".
   - **No calories or macros appear on this screen.** **Confirm foods and portions** is disabled until every food has a name and an amount.
   - **Edit** (`ProposedFoodEditor`) can change the name, preparation, amount and unit, and the **nutrition source**: choose from the food list or remove the match.
6. **Breakdown.** After confirming, the usual meal review screen opens with the photo at the top. It shows nutrition for each food and the total, plus an **Assumptions in this estimate** section (for example "Oil or sauce: not sure, so none is included"). Everything is still editable before **Save**.
   - An unmatched food is flagged by name ("No nutrition match found for 'Teriyaki glaze'…"). It blocks the total and saving until the user picks a food (a new **Choose from the food list** link in the food editor) or enters its values.
7. **Saving.** A new draft now has a stable ID, so repeated Save taps replace the same meal rather than adding more, on top of the existing disabled-while-saving guard. Nothing is saved before the user taps Save after confirming.

### Temporary photos (`NutritionApp/Photo/DraftPhotoStore.swift`)
- Photos are only ever files in `tmp/MealPhotoDrafts/`, with complete file protection. **They never enter SwiftData**: `Meal`, `FoodItem`, `SavedMeal` and `SavedFoodItem` have no image or file field.
- The previous photo is deleted on **retake** and on capturing again. The photo is deleted on **cancel**, **Enter manually**, **save** and **Back**. Swipe-to-close is turned off during Take photo, so those buttons are the only ways out.
- **At launch**, `makeForLaunch` deletes the whole draft folder, which cleans up after an interrupted review.
- Library photos are re-encoded, so their metadata (such as location) isn't kept.
- Photos are never sent anywhere, and nothing is logged.

### Other changes
- `project.yml` adds the camera usage text: "Take a photo of your meal so you can check its foods and portions. The photo stays on your iPhone and is deleted after review."
- The Take photo placeholder from Step 3 is gone.

## Files changed in Step 4

- **New**
  - `NutritionApp/Recognition/FoodRecognition.swift`: protocol, result types, `UnavailableRecognitionService`, timeout helper.
  - `NutritionApp/Recognition/PhotoReview.swift`: the confirm step and the confirmed-foods → draft conversion.
  - `NutritionApp/Photo/DraftPhotoStore.swift`
  - `NutritionApp/Photo/CameraAccess.swift`
  - `NutritionApp/Photo/PhotoMealFlow.swift`
  - `NutritionApp/Views/Photo/PhotoMealFlowView.swift`
  - `NutritionApp/Views/Photo/PhotoConfirmView.swift`
  - `NutritionApp/Views/Photo/ProposedFoodEditor.swift`: also holds `FoodMatchList`.
  - `NutritionApp/Views/Photo/CameraPicker.swift`: also holds `PhotoEncoding` and `MealPhotoView`.
  - `NutritionApp/Preview Content/DemoRecognitionService.swift` (`#if DEBUG`)
  - `NutritionAppTests/PhotoFlowTests.swift`
- **Changed**
  - `NutritionApp/Nutrition/MealDraft.swift`: `draftID`, `assumptions`, `DraftItem.lookupFailed`.
  - `NutritionApp/Nutrition/NutritionCalculator.swift`: the `.noMatch(name:)` reason.
  - `NutritionApp/Nutrition/FoodDatabase.swift`: `exactMatch(name:preparation:)`.
  - `NutritionApp/State/AppState.swift`: `recognizer`, `photoStore`, `makePhotoFlow()`.
  - `NutritionApp/App/NutritionApp.swift`: draft cleanup at launch, `-DemoRecognition`.
  - `NutritionApp/Views/LogMeal/LogMealView.swift`: the real Take photo flow, plus photo cleanup on close.
  - `NutritionApp/Views/LogMeal/MealReviewView.swift`: optional photo, the assumptions section.
  - `NutritionApp/Views/LogMeal/FoodItemEditor.swift`: Choose from the food list for manual and unmatched foods.
  - `project.yml`: camera usage description.
  - `.github/workflows/ios-check.yml`: a Release build step, plus the no-demo/no-sample binary check.
  - `STATUS.md`

## Step 4 checks

### Unit tests written (`PhotoFlowTests.swift`, 26 tests, not yet run)

| Spec acceptance check | Tests |
|---|---|
| A photo of a mixed plate produces an editable food list | `testUserConfirmsFoodsBeforeSeeingTheBreakdown` and `testRemovingADetectionAndAddingAMissingFood`. Both use a stub result, not a real photo; see below. |
| The user confirms foods before seeing the breakdown | `testUserConfirmsFoodsBeforeSeeingTheBreakdown` and `testConfirmIsRefusedWhenAFoodHasNoAmount` |
| Correcting a mistaken food changes the nutrition source | `testCorrectingAFoodChangesTheNutritionSource` (roasted → breaded gives a new source and 390 cal), `testPreparationAnswerSwitchesTheFoodRecord`, and `testCorrectingAFoodRetiresItsPreparationQuestion` (an earlier "Grilled" answer can't undo a correction to salmon) |
| An unclear photo offers a retake or manual entry | `testUnclearPhotoOffersRetakeOrManual` and `testEmptyResultIsTreatedAsUnclear` |
| Denied camera, timeout and unavailable analysis each leave a manual path | `testDeniedCameraLeavesManualPath`, `testTimeoutOffersRetryAndManual`, `testUnavailableAnalysisNeverRequestsCameraAndOffersManual` and `testUnavailableDuringAnalysisOffersManual` |
| A failed lookup identifies the unresolved food | `testFailedLookupIdentifiesTheUnresolvedFood` |
| Repeated taps on Save create only one meal | `testRepeatedSaveCreatesOneMeal` |
| No meal is saved without explicit confirmation | `testNothingIsSavedByTheFlowItself` |
| Temporary photos never enter SwiftData; retake, save and cancel remove them | Removal: `testRetakeDiscardsThePreviousPhoto`, `testCapturingAgainWithoutRetakeStillKeepsOnePhoto`, `testCancelDeletesThePhoto`, `testManualFallbackDeletesThePhoto`, `testSavingDeletesThePhotoAndNeverStoresIt` and `testLaunchCleanupRemovesAbandonedDraftPhotos`. The SwiftData side holds **by construction**: `SavedMeal` and `SavedFoodItem` have no image or file field. The test inspects the `Meal` and `FoodItem` values read back from the store, not the SwiftData classes themselves. |
| Opening Today never asks for permission (Step 1) | `testCameraIsRequestedOnlyAfterTakePhoto` and `testOpeningTodayNeverTouchesTheCamera` |
| No simulated AI results in production (Step 7 rule) | `testProductionRecognizerNeverReturnsResults`; release-build exclusion of the demo relies on `#if DEBUG`, which the tests can't check |

Also covered: the oil question (`testOilQuestionAnswers`) and the no-camera library path (`testNoCameraOffersLibraryChoice`).

If everything passes, the expected total is **52 tests**: 26 earlier plus 26 new.

### Not run / can't be verified yet

- [ ] Build, tests (expected 52) and the Release check on GitHub Actions: pushed, waiting for the reviewer to run it.
- [ ] **A real photo of a mixed plate** (the spec's first Step 4 check) **can't pass yet**, because there's no real recognizer. It stays open until a model is chosen; this is a reviewer decision.
- [ ] **The first thing to try by hand**, in a debug simulator run with `-DemoRecognition`: tap Take photo, then Choose a photo, and check it lands on the preview with Analyze meal and Retake, rather than going back to the Log meal choice. After that: choose a library photo, Analyze, edit, remove and add foods, answer the questions, confirm, check the breakdown and assumptions, save, then check the draft folder is empty.
- [ ] On a real iPhone: the camera permission prompt, denying it, the camera itself, retake, and memory use with full-size photos.
- [ ] **Release build**: the check is now in CI (see Reviewer decisions) but has never run.
- [ ] VoiceOver, larger text and dark mode on the new screens.

## For the reviewer to inspect

1. **Recognizer choice**: deliberately left open until after Steps 5 and 6 and a real-iPhone test (see Reviewer decisions).
2. **Take photo in production** explains that analysis isn't available and offers manual entry, without asking for the camera. The alternative is to let people take a photo, then fail at Analyze. Is that the behaviour you want?
3. **Choose a photo** from the library appears only when there's no camera, such as on the simulator. Should it also be offered on real iPhones?
4. **An unanswered question counts as "Not sure"**: nothing is added, and the assumption is listed.
5. **"Add amount" for oil** adds 1 tbsp of olive oil, which can be edited on the breakdown screen.
6. **Assumptions aren't saved with the meal.** They're shown during review only, and saved meals keep the estimate flag on each food. Should saved meals keep the assumption notes too?
7. **Timeout** is 30 seconds. It returns promptly only if a future recognizer honours task cancellation; the protocol's doc comment requires that.
8. ~~Release-build check~~: added (see Reviewer decisions).

## Open issues

- The Step 4 code has never been compiled, so expect a round of fixes on the first CI run.
- There's no real recognizer, so the photo flow is honest but not useful in production yet.
- Still open from earlier steps: water is in memory only and Custom drink is a placeholder (Step 5); "Clear local data" is disabled (Step 7); the food values need checking before release; there are no UI tests or screenshots; there's no real app icon.

## Next step

The reviewer runs the iOS check on "Step 4: AI photo analysis flow and tests". If it fails, I read the errors from the annotations and fix them. Once it's green with 52 tests and the Release check passes, Step 5 (hydration and reminders) can start when the reviewer asks.

## History

- **Step 1** (approved): Today, week strip, month calendar, meal detail, drink history, Settings and sample data. Light accent `#116E67`, dark `#3FB5AA`. The week starts on the locale's first day. `Meal.title` is optional.
- **Step 2** (approved): skippable first-launch setup (what to track, targets, drinks, reminders); preferences saved in UserDefaults; every choice editable in Settings. Skip keeps the previous choice. Reminder choices are saved but nothing is scheduled (Step 5).
- **CI** (verified): a manual `ios-check.yml` on `macos-latest` runs XcodeGen, then builds and tests on the newest iOS 17+ iPhone simulator and uploads results. Errors appear in the run summary and as annotations. The repository is `halofactory549-png/nutrition-app` (public).
- **Step 3** (approved and verified): Log meal offers Take photo or Enter manually, and both lead to one review screen. There's a bundled 26-food list with values per 100 g and documented servings, and a separate `NutritionCalculator`: unrounded sums, and missing data never counts as zero. Meals are saved with SwiftData, keeping the values they were saved with, and can be edited and deleted. There's a warning when storage fails. Run `50444941398` on `71b8954` executed 26 tests with 0 failures. Decisions: check food values before release; manual foods need all four values; reopened manual foods scale with their amount; listed foods are marked as estimates.
