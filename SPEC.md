# iPhone nutrition and hydration app
## Claude Code build spec · Version 1 · Review draft

## 1. Product goal

Make it easy to see what I’ve eaten, how much water I’ve had, and
how my day is going. When I take a picture of a meal, AI should
do most of the work of identifying the food and estimating portions.
I should be able to check its work before anything goes into my log.

The app is free for everyone. All core features, including AI photo
analysis, are available without a subscription, paid credits, or a
trial that expires.

## 2. Core design requirements

- Design for iPhone. Use Onmode as a reference for simplicity.
  Give this app its own layout, colors, icons, and wording.
- Open to Today after setup. The camera is an option inside Log meal.
- Make daily nutrition, water, and meals easy to scan in that order.
- Use a clear type hierarchy, generous spacing, and muted teal as
  the single accent color: #116E67 in light mode and #3FB5AA in
  dark mode (adaptive shades of one color, chosen for 4.5:1 text
  contrast; the original #147D75 was retired for that reason).
  Keep secondary information behind a tap. Check contrast in both
  light and dark mode.
- Give users control over goals, drink sizes, and reminders.
- Treat AI analysis as a core release feature. Every meal photo
  submitted for analysis goes through the recognition flow.
- Label nutrition estimates honestly. A photo alone cannot establish
  precise weights, hidden ingredients, or the amount of oil used.

## 3. Proposed Today screen

Example data only. These numbers are not default goals.

  Today                                      Settings
  December 2026                              Calendar

  Mon    Tue    Wed    Thu    Fri    Sat    Sun
   14     15     16     17    [18]    19     20

  1,240 calories logged
  Protein 78 g      Carbs 142 g      Fat 40 g

  Water                                  32 / 64 fl oz
  [==============              ]
  [+ 8 oz cup]     [+ 24 oz bottle]     [Custom]

  Meals                                    [+ Log meal]
  Breakfast    Oatmeal and berries             380 cal
  Lunch        Chicken rice bowl               620 cal
  Snack        Yogurt and granola              240 cal

Tapping a day updates the entire screen. Tapping a meal opens its
ingredients, portions, and nutrition breakdown. Tapping the water
total opens the day's drink history.

On an empty day, show zero totals and a short invitation to log a
meal. Keep water controls available. Hide goal progress when the
user has not set a goal.

## 4. Build sequence

### Execution rule — one step per run

Start with Step 1 only. Build the sample-data UI and the minimum
project setup needed to run it. Do not scaffold Steps 2–7.

At the end of each step, update STATUS.md with the completed work,
files changed, checks passed or failed, checks not run and why,
and anything the reviewer should inspect. Then stop for review.
Begin the next step only after the reviewer approves moving on.

If a Mac is unavailable, record native build and simulator checks
as unverified. Keep the review pause in place.

### Step 1 — Build the interface with sample data

Create Today, the week strip, a monthly calendar, a meal detail
view, and Settings. Use sample data in development previews so the
layout can be reviewed before connecting the AI.

Include empty, partially logged, and busy days. Support light and
dark mode, larger text, and VoiceOver. Keep common actions reachable
without navigating through several menus.

Acceptance checks
- [ ] Opening Today never launches the camera or asks for permission.
- [ ] Nutrition, water, and meal logging are easy to find.
- [ ] Larger text wraps without hiding amounts or buttons.
- [ ] No sample meals appear in a real user's history.

### Step 2 — Add personal setup

Keep first launch short. Ask what the person wants to track,
whether they want daily targets, what they usually drink from,
and whether water reminders would help.

Offer calories, protein, carbohydrates, fat, and water. Allow users
to enter their own targets or track totals without targets. Offer
an 8 fl oz cup and a 24 fl oz bottle as editable shortcuts. Let
users name a bottle and enter its actual capacity.

Make optional questions skippable. Every choice remains editable
in Settings. Avoid collecting body measurements that have no
defined purpose in this version.

Acceptance checks
- [ ] Skipping setup still leads to a usable Today screen.
- [ ] A user can track water without a calorie goal.
- [ ] Preferences survive closing and reopening the app.
- [ ] Changing a bottle size leaves previous entries unchanged.

### Step 3 — Build the food log and nutrition calculations

Make Log meal open a choice between Take photo and Enter manually.
Both routes lead to the same editable meal review screen.

Each meal contains a date, time, optional meal label, and one or
more food items. Each item has a name, quantity, unit, nutrition
source, and values for calories, protein, carbohydrates, and fat.

Use a documented nutrition database for food values. Match the
food and preparation method where possible. Convert portions into
the units used by the source before calculating nutrition.

For values listed per 100 g, multiply each nutrient by the
confirmed weight in grams divided by 100. Use a documented serving
conversion for household measures. If a conversion is unavailable,
ask for a weight, serving size, or manual entry.

Sum unrounded values for meal and daily totals. Round for display.
Never silently count missing nutrition information as zero.

Acceptance checks
- [ ] A 150 g serving of a food with 200 calories per 100 g
      contributes 300 calories.
- [ ] Editing a portion updates all four nutrition values.
- [ ] Saving, editing, and deleting a meal updates the correct day.
- [ ] Cancelling a draft leaves daily totals unchanged.

### Step 4 — Make AI photo analysis work end to end

Request camera access only after the user chooses Take photo.
Show a preview with Retake and Analyze meal.

Hold temporary photos in memory or the app's temporary directory.
Never store photos or temporary file references in SwiftData.
Discard the previous image on retake. Release in-memory images
and delete temporary files when review ends or the user cancels.
Clean up abandoned draft files on the next launch after an interruption.

After submission, AI proposes individual foods, estimated portions,
and any uncertainty that could materially affect the result.
Keep the photo visible during review so the user can compare it
with the proposed list.

Example interaction

  What’s on your plate?
  Chicken breast       About 150 g            Edit
  White rice           About 1 cup            Edit
  Broccoli             About ½ cup            Edit
  + Add missing food

  Was there oil or sauce?
  [None]    [Add amount]    [Not sure]

  [Confirm foods and portions]

Allow the user to correct a food, change a portion, add an item,
or remove an incorrect detection. Ask focused questions when a
detail matters, such as grilled versus breaded chicken. Let users
mark uncertain details as unknown and explain which assumptions
remain in the estimate.

After confirmation, match the reviewed items to nutrition records.
Show estimated calories and macros for each item and the whole
meal. Allow further edits before Save meal.

The recognition model proposes foods and portions. The nutrition
calculator derives totals from confirmed quantities and food data.
Keep those responsibilities separate so each can be tested.

Acceptance checks
- [ ] A real photo of a mixed plate produces an editable food list.
- [ ] The user confirms the foods before seeing the breakdown.
- [ ] Correcting a mistaken food changes the nutrition source.
- [ ] An unclear photo offers a retake or manual entry.
- [ ] Denied camera access, timeout, and unavailable analysis each
      leave a usable manual path.
- [ ] A failed lookup identifies the unresolved food.
- [ ] Repeated taps on Save create only one meal.
- [ ] No meal is saved without explicit confirmation.
- [ ] Temporary photos never enter SwiftData. Retaking, saving,
      and cancelling remove the corresponding temporary images.

### Step 5 — Add hydration and reminders

A single tap on a cup or bottle adds that volume to the selected
day. Custom accepts a positive amount. Show immediate feedback
and an Undo action. Drink history supports edits and deletion.

Let users enable reminders, choose a start time, end time, and
interval, and turn them off at any time. Request notification
permission when reminders are enabled. Schedule reminders locally.
Stop remaining reminders for the day when a configured goal is met.
Resume the next day during the chosen hours.

Acceptance checks
- [ ] One 8 oz cup and one 24 oz bottle total 32 fl oz.
- [ ] Undoing the bottle leaves 8 fl oz.
- [ ] A partial bottle can be logged as a custom amount.
- [ ] Changing the schedule replaces old reminders without duplicates.
- [ ] Denying notifications leaves water logging fully usable.

### Step 6 — Connect the calendar and history

Show a week strip on Today and a full month when Calendar is tapped.
Mark dates with logged entries. Include a shortcut back to Today.

When viewing an earlier date, show that date prominently on the
screen and in the save action. Allow additions and corrections for
that date. Keep past records separate from today's reminders.

Acceptance checks
- [ ] Selecting yesterday updates meals, nutrition, and water together.
- [ ] Adding water to yesterday leaves today's total unchanged.
- [ ] Crossing midnight starts a fresh day and preserves history.
- [ ] Changing months and returning to Today works across year-end.

### Step 7 — Protect privacy and keep the app free

Technical approach

- Native iPhone app using Swift and SwiftUI.
- Minimum deployment target of iOS 17.0 (iOS 17+).
- SwiftData for local records.
- Local notifications for water reminders.
- A replaceable food recognition service and a separate nutrition
  lookup service.
- Evaluate an on-device vision model and a locally cached nutrition
  dataset first. Check model and data redistribution rights.
- Keep the first version usable without creating an account.
- Hold meal photos only in memory or the app's temporary directory
  during review. Never save images or temporary file references in
  SwiftData. Discard photos after review and persist only confirmed
  meal data. Keep photos and health details out of diagnostic logs.

Development environment and Windows workaround

Claude Code can write the Swift files on Windows. Compiling the
native iPhone app, using SwiftUI previews, and running the iOS
Simulator require Xcode on a Mac. That Mac can be remote.

For Step 1 review from Windows, the proposed workflow is a manually
triggered GitHub Actions job on a hosted macOS runner. With an
approved repository and available compute allowance, the job can
build the simulator target, run UI tests against sample data, and
save screenshots and test results for download on Windows.

Capture the empty, partially logged, and busy Today screens.
Include dark mode and larger text. Keep test fixtures separate from
production data. Record the actual Xcode and simulator versions in
STATUS.md alongside the results.

For live interaction, use remote desktop access to a Mac with Xcode
and the iOS Simulator. Automated screenshots support visual review.
Live gestures, navigation, and SwiftUI previews require an interactive
session. Use a real iPhone for final camera and performance tests.

Check the available build allowance before running hosted jobs.
Keep paid usage disabled unless separately approved. If no hosted
runner or remote Mac is available, record which checks remain open.
Do not substitute a web app for the native SwiftUI implementation.

Free access is a product requirement. Operating cost is an open
engineering question. Test real recognition quality, memory use,
speed, and device coverage before choosing a model.

If on-device analysis falls short, document the accuracy gap,
estimated cost per analysis, and funding needed for a hosted option.
Any cloud processing requires clear disclosure and user consent
before a photo leaves the phone. Keep provider secrets off the phone.
Do not introduce a user paywall to resolve an infrastructure cost.

Acceptance checks
- [ ] Core logging and history work offline.
- [ ] No payment or credit balance is required for photo analysis.
- [ ] The app explains when photo analysis needs a connection.
- [ ] Users can delete individual records and clear their local data.
- [ ] Production builds contain no simulated AI results.

## 5. Suggested data model

- UserPreferences — visible metrics, optional daily goals, drink
  presets, reminder hours, interval, and enabled state.
- Meal — unique ID, date and time, local log date, optional title
  (when empty, shown as the main food items), label, food items.
- FoodItem — confirmed name, preparation, quantity, unit, weight
  when known, source reference, nutrient values, estimate status.
- WaterEntry — unique ID, date and time, local log date, volume.
- MealDraft — transient review state outside SwiftData. Holds
  proposed foods, unanswered questions, user corrections, and an
  in-memory image or a reference to a file in the app's temporary
  directory. Excluded from saved totals. Discarded after review.
  Neither the image nor its temporary path enters SwiftData.

Calculate daily totals from saved entries. Preserve the nutrient
values used at save time so a later database update does not
silently change old meals.

## 6. Release review

Test on a real iPhone with simple meals, mixed plates, overlapping
foods, poor lighting, sauces, drinks, and non-food photos. Include
meals with weighed ingredients and known nutrition references.

Record food identification errors, missed items, portion errors,
calorie error before and after corrections, time to review, and
cost per analysis. Report results by meal type so simple foods
cannot mask poor performance on mixed dishes.

The first release is ready for review when all acceptance checks
pass, the full photo flow works with real images, and measured
quality, device support, privacy, and operating costs are documented.
The deployment minimum is fixed at iOS 17. Accuracy thresholds and
performance on the oldest supported hardware remain open until
the first device trial.

## 7. Scope boundaries

Version 1 focuses on the daily dashboard, personal setup, AI meal
analysis, nutrition breakdowns, hydration, reminders, and calendar
history. Voice logging, barcode scanning, a separate AI coach,
social features, and wearable apps can wait.

The first review milestone is the working Today screen with sample
data and an updated STATUS.md. Stop there for review. The separate
real-photo recognition test belongs to Step 4, after Steps 1–3 have
been reviewed and approved.
