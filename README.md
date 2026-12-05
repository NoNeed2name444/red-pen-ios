# Stethoscore rebuild

Stethoscore is a native SwiftUI study workspace for medical exams. Home shows today’s progress and offers the next review or quiz. The library also contains patient cases and spoken transcripts. Study progress and material are stored on the device. The shared assistant helps with lecture-based question generation and answer walkthroughs.

[Browse the iPhone screenshots in light and dark mode.](Screenshots/README.md)

[Mode colors, study paths and Opus request contracts](UX/colors-and-study-paths.md)

## Run

Open Stethoscore.xcodeproj in Xcode 27.2 and select the Stethoscore app on an iOS simulator. The deployment target is iOS 17. From the library try **Anatomy warm-up** or choose **Questions → Write**, name the quiz, enter a stem and two distinct options, choose the correct option and save. Open the set, choose an answer, check it and view the results. Quit and relaunch to check saved material.

## Verification

The Swift compiler can check the independent session rules on Linux or macOS:

```sh
ci/test-study-core.sh
```

For an Apple SDK build on macOS:

```sh
DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer \
  xcodebuild -project Stethoscore.xcodeproj -scheme Stethoscore -configuration Debug \
  -sdk iphonesimulator27.2 -destination 'generic/platform=iOS Simulator' build
```

See the [core behavior comparison](Audit/core-parity.md), [source audit](Audit/README.md), [screenshot walkthrough](Audit/screens.md) and [UX and delivery plan](UX/plan.md). The interface uses shared SwiftUI controls with raised surfaces and recessed selection states. The Ideas feature appears only in the analysis of the original app.

The **iPhone build and screenshots** GitHub Actions workflow pins Xcode 27.2 and verifies the SDK before building for the iPhone 17 simulator. The simulator tests cover Home, the mode dock, answer feedback, Cards, Cases, OSCE, Audio, and the expanded library, exam, account, and review settings screens. Download the simulator app and light and dark PNGs from the run’s artifacts. On a Mac with Xcode 27.2 and the iOS 27.2 runtime, run the same capture with `ci/ios-screenshots.sh /tmp/stethoscore-output`.

## Library, voice and exams

Choose **Start walkthrough** at the end of setup to follow one guided tour through Today, Study, Create, Tools, and Settings. Practise on sample questions, cards, charts, stations, and audio as the guide highlights each control. Sample work stays separate from your study history. Open **Settings → Help → Live walkthrough** to replay it or use the searchable Study guide to look up a feature.

Open **Manage library** on Home to organize saved sets into folders, edit content, view source notes, and import a compatible original backup or Anki package. A device backup can include the library, study history, original source documents, recordings, the saved mock paper and supported study preferences. Restored preferences fill in settings that have yet to be set on this device. When an original Stethoscore backup includes the files, restored documents open from Sources and recordings play in their transcript. The transcript follows the recording where the original backup provides timing. Account sync carries sets and activity through the shared server. Documents and recordings travel with the device backup.

After a wrong answer, use **Why did you miss it?** to group similar mistakes in **Progress**. From a saved deck’s **Review options**, choose **Make a quiz from this deck** to preview, practise, or save questions made with the deck’s answers. A quiz or card menu also opens a report for the selected item.

Open **Exam prep** from Home to select an exam, check syllabus coverage, practise gaps, build a session, and sit a timed paper. The paper retains its question and option order, selections, flags, and section clock after you close the app. The clock pauses while you’re away. In **Settings → Card review**, switch from Classic to FSRS and set daily limits for new cards and reviews.

In **Audio**, record or import a file for on-device transcription, use Commute mode, or choose Explain it back to receive a score and revision cards. Open an OSCE set for spoken-patient practice and checklist feedback. Opus receives the written explanation or dialogue. iOS handles transcription and read-aloud.

**Settings → Reminders** manages notifications. **Settings → App Lock** manages Face ID or passcode unlocking. The widget shares study totals through an App Group. Focus timers are available as Live Activities.

## Accuracy checks

Open **Check accuracy** to see on-device rule results and saved checks. **Check with Opus** runs lecture comparison, reference lookup, literal proof, the original clinical-vignette checker, provenance and high-stakes checks, a review, and a blind solve for multiple-choice questions. Red Pen's original verdict engine evaluates these signals. The accuracy sheet exposes proof excerpts and grade reasons. Generation screens drafts before saving and shows why critical items were held. The Opus-only configuration can reach **Check this**. The original **Checked** and **Verified** rules require three independent passing model families.

From **Home → Your study → Accuracy**, choose a saved set and start a check of up to 12 items. The app sends groups of up to four while the screen is open. Completed reports are kept on the device by content hash for seven days. Enable Automatic checks in Library accuracy to continue checking while studying and during refresh opportunities scheduled by iOS. Incomplete reports can be retried in the set screen after four hours or on the item immediately. Library scans use at most a quarter of the shared daily Opus allowance, capped at 20 calls.

**Home** uses quiet teal-gray. Dusty rose, denim, clay, sage and lavender distinguish the study modes. Raised surfaces indicate actions, and pressed controls and active selections sit in recessed surfaces. The in-app wordmark uses prescription-style handwriting. Its compact version pins above search as Home scrolls. The iOS launch icon uses the original white, graphite and tinted artwork. [Original icon catalog](https://github.com/NoNeed2name444/red-pen-ios/tree/e433ca15cfa98c6ebef384503e95dbc8db1a5256/ios/RedPen/Assets.xcassets/AppIcon.appiconset)

The **Antigravity design review** uses Claude-Code's AAHP handoff and pinned worker in a read-only GitHub job. Its only inputs are the review packet, four simulator screenshots, and the two SwiftUI files for the menu and dock. The job runs Gemini 4 Neon at high effort using this repository's `AGY_AUTH` secret. [Review packet](UX/antigravity-handoff.md) · [Original AAHP loop](https://github.com/NoNeed2name444/Claude-Code/blob/4846cb6137597fb26094aaa8ca5781f3b953e8b6/docs/AAHP-LOOP.md)

See the [verification and fixes audit](Audit/verification-and-fixes.md) for the original README findings, implemented checks and remaining gaps.

## Shared study assistant

Ask a study question, generate content for any of the five study modes from lecture notes, or request a walkthrough after checking an answer. The SwiftUI app sends tutoring requests directly and puts study-set generation in a durable server queue. On the **Free tier**, the server runs your **local MedGemma 2** model instantly with per-day caps of **40 questions**, **40 cards**, or **10 cases**. On the **Pro tier**, a **Gemini 4 Neon** (`gemini-4-neon`) orchestrator plans non-overlapping shards, runs **parallel Gemini 3.5 Flash-Lite** (`gemini-3.5-flash-lite`, the model directly under `gemini-4-hydrogen`) workers concurrently, and runs a **Gemini 4 Neon** reviewer afterward for fast, precise verified outputs.

In **Questions**, open **Generate quiz** and follow **Material → Coverage → Instructions**. The material picker accepts PDFs with selectable text, Word documents, PowerPoint slides and plain text. Word and PowerPoint import reads editable text. Choose **Easy**, **Medium**, or **Hard**. Leave the count blank to generate one question per distinct source concept. A typed count takes precedence over a count in the instructions. Select multiple presets, write your own prompt, or use both. The optional instructions can use up to 16,000 characters. Opus maps the concepts first, then writes and verifies the questions before showing the draft for review.

Cards, Cases, OSCE and Audio use **Material → Instructions** when generating a set. Each has its own presets and the same prompt editor. In the creation screens and patient cases, numbered progress stays above the scrolling content and primary actions stay near the bottom. Cards and OSCE also keep their main study actions in reach.

In **Cards → New deck**, choose **Q&A**, **Cloze deletion**, **Image occlusion**, or **Mixed** and provide material. Add labelled images for occlusion and Opus writes a question for each assessed region. A diagram can create several cards. Every region stays covered during recall, and revealing the answer uncovers only the target. The **Write** tab also supports manual and pasted cards. In Audio, tap a word to start there and follow the highlighted text as it’s spoken. Reading notes saved before the removal of Textbook open in Audio.

In **Cases**, use notes or study images to make a fictional prioritization exercise. Each assessment spends simulated time and the debrief scores the order of actions. Stable cases allow recovery from mistakes. Time-critical cases may end after a dangerous decision or delay. An image-based card’s review menu can generate a related case from the same image.

The Home wordmark shrinks as it scrolls out of view and appears in the top navigation bar above search. Scrolling back restores the full wordmark. The dock stays on the library shelves, with creation actions directly above it. In a study session, open **Switch mode** to jump to another shelf. Presses, dock selection and screen transitions use short springs. Reduce Motion keeps the wordmark fade and disables its movement. Mode illustrations appear on Home and at the start of set creation, with matching icon badges in the study, editing, planning and verification flows. [Apple HIG on motion](https://developer.apple.com/design/human-interface-guidelines/motion) · [Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/)

Deploy the `Server` directory with its Dockerfile, run `npm --prefix Server run start:local` (or `docker compose -f Server/docker-compose.local-medgemma.yml up --build`) for a turnkey **local MedGemma 2 + Stethoscore** stack, or run `npm start` inside `Server/` with Node 22.13 or later. For the **Free / Local tier (instant)**, set `LOCAL_LLM_BASE_URL` (for example `http://127.0.0.1:11434/v1` with `ollama pull medgemma2`; defaults to `medgemma2,google/medgemma-2-E4B-it,google/medgemma-2-26B-A4B-it`, override with `LOCAL_LLM_MODELS` / `LOCAL_LLM_MODEL`, optional `LOCAL_LLM_API_KEY`, and `LOCAL_LLM_VISION=false` for text-only local models). Free-tier instant generation defaults to `FREE_INSTANT_MODE=on` with strict limits of **40 questions** (`FREE_MAX_QUESTIONS=40`), **40 cards** (`FREE_MAX_CARDS=40`), and **10 cases** (`FREE_MAX_CASES=10`). You can also configure optional free cloud fallbacks with `FIREBASE_API_KEY` + `FIREBASE_PROJECT_ID` (Firebase AI Logic) and/or `CLOUDFLARE_ACCOUNT_ID` + `CLOUDFLARE_API_TOKEN` (Cloudflare Workers AI). For the **Pro tier**, set `PAID_GEMINI_API_KEY` (or `GEMINI_API_KEY` on a paid Google AI Studio project) to run the **Gemini 4 Neon** orchestrator (`PAID_ORCHESTRATOR_MODEL=gemini-4-neon`, `NEON_ORCHESTRATOR_THINKING=medium`) → **parallel Gemini 3.5 Flash-Lite** workers (`PAID_WORKER_MODEL=gemini-3.5-flash-lite`, `PAID_WORKER_THINKING=low`, `PAID_PARALLEL_WORKERS=12`, automatically scaling up to 20 concurrent workers for 200-question single-wave generation) → **Gemini 4 Neon** reviewer (`PAID_REVIEW_MODEL=gemini-4-neon`, `NEON_REVIEW_THINKING=high`, running parallel 20-item audit + blind-solve batches). Optionally set `STUDY_PRO_ACCESS_TOKENS` to restrict the paid lane to Pro tokens and route other requests to the instant free tier automatically. The server listens on `PORT` or 8080 and enforces daily request budgets (`DAILY_REQUEST_LIMIT=500`, `FREE_DAILY_REQUEST_LIMIT=40`, `FREE_GLOBAL_DAILY_LIMIT=1000`). Set `VERIFY_GENERATED=off` to skip the model and reference passes during generation while keeping structural, rule and source checks.

Set `STUDY_JOB_DIRECTORY` to a writable directory on a persistent volume, shared across restarts of **one** server instance. The Docker image defaults to `/var/lib/stethoscore/generation-jobs`. A file-backed iOS background upload submits each draft with a stable ID. The worker writes and verifies the draft even while the phone is asleep. On return, open the draft above the Home dock to review and save it. Keep the directory and its encryption key together when moving the service. Finished results are retained on the server for seven days or until removed. Results downloaded by the app remain available locally. A worker interrupted during generation retries the draft and may repeat a provider call.

Set `STUDY_API_BASE_URL` to the server’s HTTPS origin in Xcode build settings or in the repository's Actions variables. Keep that address public to clients and the Anthropic credential on the server. `GET /health` reports whether the key is configured, and a valid request to `POST /v1/study` verifies the credentials and model access. Existing saved question sets remain available offline.

Run `npm --prefix Server test` to verify request construction, validation, and the shared allowance. The simulator workflow exercises the same HTTP routes with fixture answers for repeatable screenshots.

### Accounts and App Store services

[App Store handoff and production checks](Release/app-store.md). Set the public support address with `STUDY_SUPPORT_EMAIL`. The server serves the listing’s privacy and support pages at `/privacy` and `/support`. First use of a remote AI tool requests permission to share study material. Students can revoke permission in Settings → Privacy and AI.

The account service uses a dedicated persistent volume and a single server instance. Set `STUDY_ACCOUNT_STORAGE_PATH` to a writable file path on the volume and `STUDY_ACCOUNT_STORAGE_KEY` to a base64-encoded 32-byte secret. Keep the same key across restarts. For Sign in with Apple set `APPLE_CLIENT_ID` to the registered iOS bundle identifier, and configure `APPLE_TEAM_ID`, `APPLE_KEY_ID` and `APPLE_PRIVATE_KEY` in the service. Register `app.stethoscore.rebuild` and `app.stethoscore.rebuild.widgets` with the Apple team, and enable their shared App Group with the bundled entitlements. Set `STUDY_SUBSCRIPTION_PRODUCT_IDS` to the comma-separated App Store subscription identifiers. Existing subscription status, management and restoration use StoreKit.

Support tickets are encrypted in the account store. Run `node account.mjs support-inbox` on the server with access to the account volume and key to read submitted tickets.

### Motion artwork

The desk entrance, setup planner and results stamp draw ink on the moving surfaces in Blender. The feeder projects its scan marks from the exposed sheet into a separate tintable layer using the same camera for every frame. To regenerate the bundled atlases with Blender and Pillow, run `blender -b -P Design/Motion/render.py -- /tmp/study-motion` and then `python3 Design/Motion/compose.py /tmp/study-motion`. The iOS view plays each sequence locally, tints the feeder ink for the current mode, and shows a still pose when Reduce Motion is enabled.

### Third-party licenses & anatomical models

The 3D heart, brain, and respiratory tract illustrations (`StudyArt-heart3d`, `StudyArt-brain3d`, `StudyArt-anatomy3d`) are rendered from open-access, commercially usable **CC BY 4.0** 3D reference meshes published by the **NIH HuBMAP Consortium Human Reference Atlas** (Visible Human Project & Allen Human Brain Atlas v2.0). See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for complete source references, license links, and modification notes.
