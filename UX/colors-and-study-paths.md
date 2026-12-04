# Mode colors and study paths

| Mode | Rim in light mode | Rim in dark mode | Study output |
|---|---|---|---|
| Questions | Dusty rose `#95697B` | `#C196A8` | Single-best-answer questions with rationales |
| Cards | Denim `#69889F` | `#8FAEC5` | Q&A, cloze and image-occlusion decks |
| Cases | Clay `#9B7459` | `#C6A185` | Fictional cases with clinical prioritization |
| OSCE | Sage `#738865` | `#A0B593` | One or two ordered, assessable checklists |
| Audio | Lavender `#857497` | `#AE9BC2` | A short spoken revision transcript |

Mode labels and symbols remain visible beside their rim colors. The shared styles use separate text colors, slim rims and recessed selection states. Press depth uses a small spring and respects Reduce Motion. The Home wordmark pairs a folded study card with an engraved ECG.

## Shortest paths

- Switch modes with one tap in the dock. Open **Switch mode** during a study session to jump to another shelf. Tap any set to open it. Tap **Study guide** from any shelf for searchable instructions grouped by feature.
- The primary action on Home opens due cards or an available quiz. Use the saved resume state to continue a quiz, station or transcript.
- Use the creation button above the dock to start with that mode selected. Paste notes, open a file or select applicable study images, then tap Generate. Review the draft and choose Save and study to enter it directly.
- Choose **Write** to author questions or decks manually. Compatible shared files open in the same review screen, with skipped items counted.

## AI request contracts

The server sends the instructions from [generation.mjs](../Server/generation.mjs) to Claude Opus 5.5. Each mode has its own schema and validates item counts, option keys and required fields before returning the draft. The iOS preview shows the items that will be written to the library. A selectable PDF sends its extracted text. The user action to generate makes the network request.

The GitHub workflow exercises the app with fixture responses. Live generation uses the deployed shared service and needs an Anthropic key on that server.
