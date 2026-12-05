---
name: Finora
description: A local-first personal finance interface with lavender glass, charcoal dark mode, and a layout built around account balances and cash flow.
---

# Finora design

Desktop light mode uses a lavender atmosphere beneath white translucent cards. The violet balance card leads into income history and spending. The secondary column holds projected account balances and recent transactions so that actionable detail has a consistent place.

Desktop dark mode uses a near-black canvas and graphite cards with fine borders. Lavender marks selection and income. Warm coral distinguishes expenses. Income and expenses use filled area lines on this surface and paired bars in the light theme.

Android uses a violet atmosphere under softly layered glass. The balance stays first and pairs the current total with a ring for the share of recorded income. Forecasts and spending stay close to the balance. The More button sits at the top right. Add transaction sits at the right edge of the Dashboard dock.

Use Manrope for readable amounts and compact labels. Shared primitives in `lib/app/glass.dart` provide surfaces, shape, input and button states. Use platform focus traversal, the keyboard shortcut dialog, and directional alignment for English and Arabic. The touch action placement specified above is physical in both directions. Honor high contrast, reduced transparency, and reduced motion preferences.
