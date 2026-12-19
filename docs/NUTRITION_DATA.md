# Bundled nutrition data

`NutritionApp/Resources/FoodDatabase.json` is a small starter list of 26 common foods for manual logging.

## What each record holds

- `per100g`: calories (kcal), protein, carbohydrates and fat in grams, per 100 g of the food **as prepared** (for example, cooked rice rather than dry rice).
- `servings`: documented household measures with their weight in grams, such as `1 cup = 158 g` for cooked white rice. These are the only household conversions the app uses. A unit with no listed serving, such as "slice" of rice, isn't guessed: the app asks for a weight, a listed serving, or manual values.
- Any food also accepts g, kg, oz (28.349523125 g) and lb (453.59237 g).

## Calculation

nutrient = value per 100 g × confirmed weight in grams ÷ 100

Meal and daily totals add the unrounded values, and numbers are rounded only for display. Each saved food stores the values used at save time, so changing this file never alters meals already logged.

## Source and status

The values are **approximate**, written from USDA FoodData Central (SR Legacy / Foundation Foods) reference values and rounded to one decimal. They have **not yet been checked record by record** against FoodData Central, and the file doesn't record FDC IDs.

Before release:

1. Match each record to its FoodData Central entry, then record the FDC ID and the data type.
2. Replace the values with the exact published figures.
3. Confirm the redistribution terms. USDA FoodData Central data is in the public domain (CC0), but any other dataset added later needs its own check (see SPEC.md, Step 7).
