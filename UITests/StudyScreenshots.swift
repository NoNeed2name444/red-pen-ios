import XCTest

final class StudyScreenshots: XCTestCase {
    @MainActor
    func testClassicArrangements() {
        continueAfterFailure = false
        let examDate = Calendar.current.date(byAdding: .day, value: 8, to: .now) ?? .now
        let app = launchRedesign(additionalArguments: ["-examDate", String(examDate.timeIntervalSince1970)])
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["home.review"].isHittable)
        XCTAssertTrue(app.staticTexts["8 days to your exam"].exists)
        capture("classic-today")

        app.buttons["tab.study"].tap()
        let quiz = app.buttons["mode.mcq"]
        XCTAssertTrue(quiz.waitForExistence(timeout: 5))
        capture("classic-study")
        quiz.tap()
        let warmUp = app.buttons["library.warmup"]
        tapVisible(warmUp, in: app)
        XCTAssertTrue(app.buttons["Check answer"].waitForExistence(timeout: 5))
        capture("classic-quiz")

        app.navigationBars.buttons.firstMatch.tap()
        openTourMode("narrate", in: app)
        tapVisible(button(startingWith: "Lecture · acid", in: app), in: app)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        capture("classic-player")
        app.buttons["Transcript"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["audio.transcript"].waitForExistence(timeout: 5))
        capture("classic-transcript")

        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tab.create"].tap()
        XCTAssertTrue(app.buttons["create.mcq"].waitForExistence(timeout: 5))
        capture("classic-create")
        app.buttons["tab.tools"].tap()
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 5))
        capture("classic-tools")
    }

    @MainActor
    func testChangesShowcase() {
        continueAfterFailure = false
        let openingApp = XCUIApplication()
        openingApp.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-captureOpeningMidFlight"]
        openingApp.launch()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.45))
        capture("classic-opening")
        openingApp.terminate()

        let firstRunApp = XCUIApplication()
        firstRunApp.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        firstRunApp.launchEnvironment["STUDY_TEST_SERVER"] = "http://127.0.0.1:18764"
        firstRunApp.launch()
        XCTAssertTrue(firstRunApp.staticTexts["onboarding.welcomeTitle"].waitForExistence(timeout: 15))
        let continueSetup = firstRunApp.buttons["onboarding.continue"]
        let register = firstRunApp.buttons["account.register"]
        XCTAssertTrue(register.waitForExistence(timeout: 5))
        XCTAssertTrue(continueSetup.exists)
        XCTAssertTrue(firstRunApp.textFields["account.email"].isHittable)
        XCTAssertLessThanOrEqual(register.frame.maxY, continueSetup.frame.minY)
        capture("classic-signup")

        let signInTab = firstRunApp.buttons["account.tab.signin"]
        XCTAssertTrue(signInTab.isHittable)
        signInTab.tap()
        let signIn = firstRunApp.buttons["account.login"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertTrue(firstRunApp.textFields["account.email"].isHittable)
        XCTAssertLessThanOrEqual(signIn.frame.maxY, continueSetup.frame.minY)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        capture("classic-signin")

        continueSetup.tap()
        XCTAssertTrue(firstRunApp.staticTexts["Set your pace"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.60))
        capture("classic-setup-motion")

        XCTAssertTrue(firstRunApp.buttons["onboarding.skip"].waitForExistence(timeout: 5))
        firstRunApp.buttons["onboarding.skip"].tap()
        XCTAssertTrue(firstRunApp.buttons["mode.home"].waitForExistence(timeout: 12))
        firstRunApp.terminate()

        let examDate = Calendar.current.date(byAdding: .day, value: 8, to: .now) ?? .now
        let app = launchRedesign(additionalArguments: ["-examDate", String(examDate.timeIntervalSince1970)])
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 12))
        capture("classic-today")

        app.buttons["tab.study"].tap()
        let quiz = app.buttons["mode.mcq"]
        XCTAssertTrue(quiz.waitForExistence(timeout: 5))
        capture("classic-study")
        quiz.tap()
        tapVisible(app.buttons["library.warmup"], in: app)
        XCTAssertTrue(app.buttons["Check answer"].waitForExistence(timeout: 5))
        app.buttons["quiz.option.0"].tap()
        app.buttons["Check answer"].tap()
        XCTAssertTrue(app.buttons["Next question"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        capture("classic-quiz")

        app.navigationBars.buttons.firstMatch.tap()
        openTourMode("anki", in: app)
        tapVisible(button(startingWith: "Cardiology · blood flow", in: app), in: app)
        app.buttons["Reveal answer"].tap()
        XCTAssertTrue(app.buttons["cards.rating.good"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        capture("classic-cards")

        app.navigationBars.buttons.firstMatch.tap()
        openTourMode("narrate", in: app)
        tapVisible(button(startingWith: "Lecture · acid", in: app), in: app)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        capture("classic-player")
    }

    @MainActor
    private func openTourMode(_ mode: String, in app: XCUIApplication) {
        app.buttons["tab.study"].tap()
        let shelf = app.buttons["mode." + mode]
        XCTAssertTrue(shelf.waitForExistence(timeout: 8))
        tapVisible(shelf, in: app)
    }


    @MainActor
    func testLightStudyAndSaveSet() { studyAndSaveSet(theme: "light") }

    @MainActor
    func testDarkStudyAndSaveSet() { studyAndSaveSet(theme: "dark") }

    @MainActor
    func testLightLibraryRedesign() { libraryRedesign(theme: "light") }

    @MainActor
    func testDarkLibraryRedesign() { libraryRedesign(theme: "dark") }

    @MainActor
    func testLightPracticeRedesign() { practiceRedesign(theme: "light") }

    @MainActor
    func testDarkPracticeRedesign() { practiceRedesign(theme: "dark") }

    @MainActor
    func testLightExpandedStudy() { expandedStudy(theme: "light") }

    @MainActor
    func testDarkExpandedStudy() { expandedStudy(theme: "dark") }

    @MainActor
    func testLightFirstRun() { firstRun(theme: "light") }

    @MainActor
    func testDarkFirstRun() { firstRun(theme: "dark") }

    @MainActor
    func testMotionSetupSteps() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        let next = app.buttons["onboarding.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["onboarding.welcomeTitle"].waitForExistence(timeout: 10))
        capture("light-motion-welcome")
        next.tap()
        XCTAssertTrue(app.staticTexts["Set your pace"].waitForExistence(timeout: 8))
        capture("light-motion-planning")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["Set your pace"].waitForExistence(timeout: 8))
        next.tap()
        let finish = app.buttons["onboarding.finish"]
        XCTAssertTrue(finish.isHittable)
        finish.tap()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 10))
        capture("light-motion-home")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["onboarding.skip"].exists)
    }

    @MainActor
    func testFirstRunWalkthroughAndSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }

        let next = app.buttons["onboarding.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 12))
        next.tap()
        XCTAssertTrue(app.staticTexts["Set your pace"].waitForExistence(timeout: 8))
        next.tap()
        let tour = app.buttons["onboarding.walkthrough"]
        XCTAssertTrue(tour.waitForExistence(timeout: 8))
        tour.tap()
        let tip = app.staticTexts["coach.title"]
        let advance = app.buttons["coach.advance"]
        let completion = app.staticTexts["coach.complete"]
        let panel = app.descendants(matching: .any)["coach.tip"]

        func expect(_ title: String) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "coach.title", title))
                .firstMatch.waitForExistence(timeout: 12), "Expected \(title), got \(tip.exists ? tip.label : "no tip")")
            XCTAssertFalse(completion.exists)
        }

        func nextTip(_ title: String) {
            expect(title)
            XCTAssertEqual(advance.label, "Next step")
            advance.tap()
        }

        func use(_ title: String, _ button: XCUIElement) {
            expect(title)
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            scrollTo(button, in: app)
            XCTAssertFalse(panel.frame.intersects(button.frame), "The guide covered \(title)")
            button.tap()
        }

        expect("Find a set or tool")
        let search = app.textFields["library.search"]
        let keyboard = app.keyboards.firstMatch
        search.tap()
        if !keyboard.waitForExistence(timeout: 6) { search.tap() }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 12))
        app.typeText("Mock")
        XCTAssertEqual(search.value as? String, "Mock")
        XCTAssertFalse(panel.frame.intersects(search.frame))
        XCTAssertFalse(advance.frame.intersects(keyboard.frame))
        XCTAssertTrue(advance.isHittable)
        capture("tour-search")
        advance.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        nextTip("See what’s next today")
        use("Open your study modes", app.buttons["tab.study"])
        nextTip("Pick a way to study")
        use("Bring in your own material", app.buttons["tab.create"])
        nextTip("Choose your starting point")
        use("Find the rest in Tools", app.buttons["tab.tools"])

        expect("Pick an answer")
        captureGuide("tour-choices")
        use("Pick an answer", app.buttons["quiz.option.0"])
        use("Tell us how sure you are", app.buttons["quiz.confidence.maybe"])
        use("Save it for another look", app.buttons["quiz.flag"])
        use("Check your reasoning", app.buttons["quiz.primary"])
        expect("Read the explanation")
        let feedback = app.descendants(matching: .any)["quiz.feedback"]
        XCTAssertTrue(feedback.isHittable)
        XCTAssertLessThanOrEqual(feedback.frame.maxY, app.buttons["quiz.primary"].frame.minY)
        captureGuide("tour-quiz")
        advance.tap()
        use("Keep practising", app.buttons["quiz.primary"])

        use("Try to recall it first", app.buttons["Reveal answer"])
        use("Choose when the card returns", button(startingWith: "Good", in: app))
        use("Change your last rating", app.buttons["cards.undo"])

        use("Open Jordan’s chart", button(startingWith: "Jordan", in: app))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "two days of vomiting")).firstMatch.exists)
        use("Collect a finding", button(startingWith: "Ask about fluid intake and losses", in: app))
        use("Move from findings to a decision", app.buttons["case.decision"])
        use("Rank your differential", app.buttons["Volume depletion"])
        use("Choose what you’d do next", app.buttons["Assess hydration and review whether fluids can be taken orally"])
        use("Finish the case", app.buttons["case.finish"])
        expect("Learn from the debrief")
        capture("tour-case")
        advance.tap()

        use("Open a practice station", button(startingWith: "Blood pressure measurement", in: app))
        use("Say the step, then check it", app.buttons["Reveal step"])
        use("Give the same step another try", app.buttons["Redo step"])
        use("Check your second try", app.buttons["Reveal step"])
        use("Move through the checklist", app.buttons["I got it"])
        nextTip("Practise against the clock")
        nextTip("Listen to your material")
        use("Follow along with Transcript", app.buttons["Transcript"])
        XCTAssertTrue(app.descendants(matching: .any)["audio.transcript"].waitForExistence(timeout: 5))
        nextTip("Find a comfortable pace")
        use("Return to the player", app.buttons["Listen"])

        use("Start with some material", app.buttons["Use sample anatomy notes"])
        use("Move to coverage", app.buttons["creator.continue"])
        use("Set the challenge", app.buttons["creator.difficulty.exam"])
        nextTip("Decide how many questions you want")
        use("Continue to instructions", app.buttons["creator.continue"])
        nextTip("Tell the quiz what to focus on")
        nextTip("Start generation when you’re ready")

        for title in ["Focus & goals", "Ask tutor", "Progress", "Rules", "Question twins", "Study Lens",
                      "Clinical reasoning", "Ward Pocket", "Manage library", "Sources", "Accuracy", "Exam prep", "Mock paper"] {
            nextTip(title)
        }
        for title in ["Focus & goals", "Card review", "Reminders", "Example sets", "Appearance", "Account and sync",
                      "Privacy and AI", "App Lock", "Support"] {
            nextTip(title)
        }
        XCTAssertTrue(completion.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Choose another lesson"].exists)
        capture("tour-complete")
        app.buttons["coach.done"].tap()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 10))
        XCTAssertFalse(tip.exists)
        XCTAssertFalse(completion.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 12))
        XCTAssertFalse(tip.exists)
        XCTAssertFalse(app.buttons["onboarding.walkthrough"].exists)
    }

    @MainActor
    func testInterruptedWalkthroughResumesItsChapter() {
        let app = launchRedesign()
        defer { app.terminate() }
        app.buttons["home.guide"].tap()
        app.buttons["guide.live"].tap()
        let title = app.staticTexts["coach.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["coach.advance"].tap()
        app.buttons["coach.advance"].tap()
        app.buttons["coach.advance"].tap()
        let quizStep = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "coach.title", "Pick an answer")).firstMatch
        XCTAssertTrue(quizStep.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        let resume = app.buttons["home.resumeWalkthrough"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(quizStep.waitForExistence(timeout: 10))
        app.buttons["coach.end"].tap()
        XCTAssertFalse(resume.exists)
    }

    @MainActor
    func testLiveGuideAdvancesWithRealQuizControls() {
        let app = launchRedesign()
        defer { app.terminate() }
        app.buttons["home.guide"].tap()
        app.buttons["guide.live"].tap()
        let tip = app.staticTexts["coach.title"]
        XCTAssertTrue(tip.waitForExistence(timeout: 10))
        XCTAssertEqual(tip.label, "Find a set or tool")
        app.buttons["coach.advance"].tap()
        XCTAssertEqual(tip.label, "See what’s next today")
        app.buttons["coach.advance"].tap()
        XCTAssertEqual(tip.label, "Open your study modes")
        XCTAssertEqual(app.buttons["coach.advance"].label, "Skip chapter")
        app.buttons["coach.advance"].tap()
        let quizTip = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "coach.title", "Pick an answer")).firstMatch
        XCTAssertTrue(quizTip.waitForExistence(timeout: 10))
        capture("light-live-quiz-choice")
        tapVisible(app.buttons["quiz.option.1"], in: app)
        XCTAssertEqual(tip.label, "Tell us how sure you are")
        capture("light-live-quiz-confidence")
        // Checking early removes the confidence and flag controls.
        app.buttons["quiz.primary"].tap()
        XCTAssertEqual(tip.label, "Read the explanation")
        app.buttons["coach.advance"].tap()
        XCTAssertEqual(tip.label, "Keep practising")
        app.buttons["quiz.primary"].tap()
        let nextChapter = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "coach.title", "Try to recall it first")).firstMatch
        XCTAssertTrue(nextChapter.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["coach.complete"].exists)
        app.buttons["coach.end"].tap()
        XCTAssertTrue(tip.waitForNonExistence(timeout: 8))
    }

    @MainActor
    func testBackgroundDraftSurvivesRelaunch() {
        let app = launchRedesign()
        defer { app.terminate() }
        openTourMode("anki", in: app)
        tapVisible(app.buttons["library.create"], in: app)
        type("Motion queue fixture. The pulmonary veins return blood to the left atrium.", in: "creator.material", app: app)
        if app.buttons["creator.keyboardDone"].isHittable { app.buttons["creator.keyboardDone"].tap() }
        tapVisible(app.buttons["creator.continue"], in: app)
        tapVisible(app.buttons["creator.generate"], in: app)
        XCTAssertTrue(app.buttons["creator.keepStudying"].waitForExistence(timeout: 8))
        capture("light-motion-generation")
        app.buttons["creator.keepStudying"].tap()
        openTourMode("cases", in: app)
        XCTAssertTrue(app.buttons["mode.cases"].isSelected)
        app.terminate()
        app.launch()
        let inbox = app.buttons["generation.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 12))
        inbox.tap()
        let save = app.buttons["Save deck"]
        XCTAssertTrue(save.waitForExistence(timeout: 90))
        capture("light-motion-recovered-draft")
        tapVisible(save, in: app)
        XCTAssertTrue(app.buttons["mode.anki"].waitForExistence(timeout: 10))
        XCTAssertFalse(inbox.exists)
    }

    @MainActor
    func testAIConsentBeforeDraftUpload() {
        let app = launchRedesign(allowAI: false)
        defer { app.terminate() }
        openTourMode("anki", in: app)
        tapVisible(app.buttons["library.create"], in: app)
        type("Motion queue fixture. The pulmonary veins return blood to the left atrium.", in: "creator.material", app: app)
        if app.buttons["creator.keyboardDone"].isHittable { app.buttons["creator.keyboardDone"].tap() }
        tapVisible(app.buttons["creator.continue"], in: app)
        let generate = app.buttons["creator.generate"]
        tapVisible(generate, in: app)
        let permission = app.alerts["Share study material with AI?"]
        XCTAssertTrue(permission.waitForExistence(timeout: 8))
        capture("light-ai-sharing-consent")
        permission.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["AI sharing is off. You can keep studying offline."].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["creator.keepStudying"].exists)
        tapVisible(generate, in: app)
        permission.buttons["Allow AI sharing"].tap()
        XCTAssertTrue(app.buttons["creator.keepStudying"].waitForExistence(timeout: 8))
        app.buttons["Stop generation"].tap()
        XCTAssertTrue(generate.waitForExistence(timeout: 8))
    }

    @MainActor
    func testStudyFollowUps() {
        let app = launchRedesign()
        defer { app.terminate() }

        openTourMode("mcq", in: app)
        tapVisible(app.buttons["library.warmup"], in: app)
        app.buttons["quiz.option.0"].tap()
        app.buttons["quiz.primary"].tap()
        let mistake = app.buttons["quiz.mistake"]
        tapVisible(mistake, in: app)
        app.buttons["Misread the question"].tap()
        XCTAssertTrue(mistake.label.contains("Misread the question"))

        app.buttons["Practice options"].tap()
        app.buttons["Report question"].tap()
        XCTAssertTrue(app.navigationBars["Report a problem"].waitForExistence(timeout: 10))
        let excerpt = app.staticTexts["studyIssue.messagePreview"]
        scrollTo(excerpt, in: app)
        XCTAssertTrue(excerpt.label.contains("pulmonary trunk"))
        waitForRendering(app)
        capture("light-study-report")
        app.switches["Include question text"].tap()
        XCTAssertFalse(excerpt.exists)
        app.buttons["Cancel"].tap()

        jump(to: "home", in: app)
        tapVisible(app.buttons["home.progress"], in: app)
        let misreads = button(startingWith: "Misread the question", in: app)
        scrollTo(misreads, in: app)
        waitForRendering(app)
        capture("light-study-mistakes")
        misreads.tap()
        XCTAssertTrue(app.staticTexts["Question 1 of 1"].waitForExistence(timeout: 5))

        jump(to: "anki", in: app)
        tapVisible(app.buttons["library.create"], in: app)
        XCTAssertTrue(app.buttons["Write"].waitForExistence(timeout: 5))
        app.buttons["Write"].tap()
        type("Circulation recall", in: "creator.name", app: app)
        app.buttons["creator.keyboardDone"].tap()
        tapVisible(app.buttons["Paste Q&A cards"], in: app)
        type("""
        What connects muscle to bone? | Tendon
        Which tissue covers joint surfaces? | Cartilage
        Which organ pumps blood? | Heart
        What connects one bone to another? | Ligament
        Which vessel carries blood away from the heart? | Artery
        """, in: "creator.material", app: app)
        app.buttons["creator.keyboardDone"].tap()
        tapVisible(app.buttons["Add pasted cards"], in: app)
        tapVisible(app.buttons["Save deck"], in: app)
        tapVisible(button(startingWith: "Circulation recall", in: app), in: app)
        app.buttons["Review options"].tap()
        app.buttons["Make a quiz from this deck"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["deckQuiz.count"].waitForExistence(timeout: 12))
        waitForRendering(app)
        capture("light-study-deck-quiz")
        app.buttons["deckQuiz.save"].tap()
        XCTAssertTrue(app.buttons["deckQuiz.save"].label.contains("Quiz saved"))
        app.buttons["Practise now"].tap()
        XCTAssertTrue(app.staticTexts["Question 1 of 5"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTranscriptWarmUpAndSources() {
        let app = launchRedesign(transcript: """
        Buffers help stabilize the blood while bicarbonate remains available in the plasma.
        The amount of bicarbonate available changes as buffers take up hydrogen ions.
        Pulmonary ventilation changes the amount of carbon dioxide in the blood.
        Changes in ventilation affect pulmonary gas exchange across the alveoli.
        The alveoli provide a large surface for diffusion across thin membranes.
        Oxygen moves into plasma by diffusion before binding to hemoglobin in red cells.
        Hemoglobin carries most of the oxygen transported around the body.
        """)
        defer { app.terminate() }

        openTourMode("narrate", in: app)
        tapVisible(button(startingWith: "Gas exchange notes", in: app), in: app)
        XCTAssertTrue(app.navigationBars["Guess first"].waitForExistence(timeout: 10))
        waitForRendering(app)
        capture("light-transcript-warm-up")
        app.buttons["Start warm-up"].tap()
        tapVisible(app.buttons["warmUp.option.0"], in: app)
        let feedback = app.descendants(matching: .any)["warmUp.feedback"].firstMatch
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        waitForRendering(app)
        capture("light-transcript-feedback")
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))

        jump(to: "home", in: app)
        tapVisible(app.buttons["home.sources"], in: app)
        let search = app.textFields["Search sources"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 12))
        app.typeText("alveoli")
        let source = app.buttons.matching(identifier: "sources.result").firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        app.buttons["Search"].tap()
        waitForRendering(app)
        capture("light-transcript-sources")
        tapVisible(source, in: app)
        tapVisible(button(startingWith: "Open in Audio", in: app), in: app)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Guess first"].exists)
    }

    @MainActor
    func testWardPocket() {
        let app = launchRedesign()
        defer { app.terminate() }

        tapVisible(app.buttons["home.ward"], in: app)
        XCTAssertTrue(app.navigationBars["Ward Pocket"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["ward.learningOnly"].exists)
        app.buttons["ward.tab.labs"].tap()
        XCTAssertTrue(app.staticTexts["Urea and electrolytes"].waitForExistence(timeout: 5))
        waitForRendering(app)
        capture("light-ward-labs")

        app.buttons["ward.tab.calculators"].tap()
        tapVisible(app.buttons["ward.calculator.bodySize"], in: app)
        XCTAssertTrue(app.navigationBars["BMI and body surface area"].waitForExistence(timeout: 5))
        for (id, value) in [("wt", "70"), ("ht", "175")] {
            let field = app.textFields["ward.field." + id]
            scrollTo(field, in: app)
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5)).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 12))
            app.typeText(value)
            app.buttons["ward.keyboardDone"].tap()
        }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "22.9"))
            .firstMatch.waitForExistence(timeout: 5))
        waitForRendering(app)
        capture("light-ward-calculator")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["ward.tab.scores"].tap()
        tapVisible(app.buttons["ward.score.wellsPE"], in: app)
        XCTAssertTrue(app.navigationBars["Wells score for PE"].waitForExistence(timeout: 5))
        for id in ["dvt", "likely"] {
            let criterion = app.switches["ward.criterion." + id]
            scrollTo(criterion, in: app)
            criterion.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["ward.scoreTotal"].firstMatch.label.contains("PE likely"))
        waitForRendering(app)
        capture("light-ward-score")
        app.buttons["Reset"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["ward.scoreTotal"].firstMatch.label.contains("PE unlikely"))
    }

    @MainActor
    func testClinicalReasoning() {
        let app = launchRedesign()
        defer { app.terminate() }

        tapVisible(app.buttons["home.reasoning"], in: app)
        app.buttons["reasoning.examples"].tap()
        app.buttons["reasoning.duels"].tap()
        app.buttons.matching(identifier: "duel.open").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["duel.finding"].waitForExistence(timeout: 8))
        waitForRendering(app)
        capture("light-clinical-duel")
        app.buttons["duel.choice.a"].tap()
        XCTAssertTrue(app.staticTexts["Correct"].waitForExistence(timeout: 5))
        app.buttons["Next finding"].tap()
        XCTAssertTrue(app.staticTexts["Finding 2 of 12"].exists)
        app.buttons["Compare"].tap()
        XCTAssertTrue(app.navigationBars["Comparison"].waitForExistence(timeout: 6))
        waitForRendering(app)
        capture("light-clinical-comparison")
        app.navigationBars["Comparison"].buttons["Done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["reasoning.scripts"].tap()
        app.buttons.matching(identifier: "script.open").firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Disease script"].waitForExistence(timeout: 6))
        waitForRendering(app)
        capture("light-clinical-script")
        app.buttons["Save as cards"].tap()
        XCTAssertTrue(app.buttons["Cards saved"].waitForExistence(timeout: 6))
    }

    @MainActor
    func testStudyLens() {
        let app = launchRedesign()
        defer { app.terminate() }

        tapVisible(app.buttons["home.lens"], in: app)
        let field = app.textViews["lens.input"]
        scrollTo(field, in: app)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        app.typeText("""
        1. Which chamber pumps blood into the pulmonary trunk?
        A. Right ventricle
        B. Left atrium
        C. Left ventricle
        D. Right atrium
        """)
        app.buttons["lens.keyboardDone"].tap()
        tapVisible(app.buttons["lens.find"], in: app)
        tapVisible(app.buttons.matching(identifier: "lens.question").firstMatch, in: app)
        XCTAssertTrue(app.navigationBars["Review question"].waitForExistence(timeout: 8))
        waitForRendering(app)
        capture("light-clinical-lens-review")
        app.buttons["lens.explain"].tap()
        XCTAssertTrue(app.navigationBars["Worked answer"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["lens.save"].waitForExistence(timeout: 5))
        waitForRendering(app)
        capture("light-clinical-lens-answer")
        app.buttons["lens.save"].tap()
        app.buttons["lens.confirmSave"].tap()
        XCTAssertTrue(app.navigationBars["Saved to your library"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testQuestionCoaching() {
        let app = launchRedesign()
        defer { app.terminate() }

        openTourMode("mcq", in: app)
        tapVisible(app.buttons["library.warmup"], in: app)
        tapVisible(app.buttons["quiz.hint"], in: app)
        let hint = app.descendants(matching: .any)["quiz.hint.result"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 8))
        XCTAssertTrue(hint.label.contains("direction of flow"))
        waitForRendering(app)
        capture("light-coach-hint")

        tapVisible(app.buttons["quiz.option.0"], in: app)
        app.buttons["quiz.confidence.sure"].tap()
        app.buttons["quiz.primary"].tap()
        tapVisible(app.buttons["quiz.twin.make"], in: app)
        let scheduled = app.descendants(matching: .any)["quiz.twin.scheduled"].firstMatch
        XCTAssertTrue(scheduled.waitForExistence(timeout: 25))
        scrollTo(scheduled, in: app)
        waitForRendering(app)
        capture("light-coach-scheduled")

        jump(to: "home", in: app)
        tapVisible(app.buttons["home.twins"], in: app)
        XCTAssertTrue(app.navigationBars["Question twins"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Upcoming"].exists)
        waitForRendering(app)
        capture("light-coach-queue")
    }

    @MainActor
    func testSharedSetAndConversion() {
        let app = launchRedesign(sharedSet: """
        {"name":"Shared circulation","subject":"Cardiology","kind":"mcq","questions":[
        {"stem":"Which chamber sends blood to the lungs?","options":["Left atrium","Right ventricle","Left ventricle"],"correctIndex":1,
        "explanation":"The right ventricle pumps into the pulmonary trunk."}]}
        """)
        defer { app.terminate() }

        tapVisible(app.buttons["inbox.open"], in: app)
        XCTAssertTrue(app.navigationBars["Received set"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Shared circulation"].exists)
        waitForRendering(app)
        capture("light-restore-inbox")
        app.buttons["inbox.add"].tap()

        openTourMode("mcq", in: app)
        let actions = app.buttons.matching(identifier: "shelf.setActions").firstMatch
        tapVisible(actions, in: app)
        app.buttons["Edit set"].tap()
        XCTAssertTrue(app.navigationBars["Edit set"].waitForExistence(timeout: 8))
        app.navigationBars["Edit set"].buttons["Cancel"].tap()
        tapVisible(actions, in: app)
        app.buttons["Source material"].tap()
        XCTAssertTrue(app.navigationBars["Source"].waitForExistence(timeout: 8))
        app.navigationBars["Source"].buttons["Done"].tap()
        tapVisible(actions, in: app)
        app.buttons["Turn into…"].tap()
        XCTAssertTrue(app.navigationBars["Turn into"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons.matching(identifier: "conversion.source").firstMatch.exists)
        XCTAssertTrue(app.buttons["conversion.target.osce"].exists)
        scrollTo(app.buttons["conversion.target.anki"], in: app)
        waitForRendering(app)
        capture("light-restore-convert")
        tapVisible(app.buttons["conversion.target.osce"], in: app)
        XCTAssertTrue(app.navigationBars["New set"].waitForExistence(timeout: 8))
        let draftMaterial = app.descendants(matching: .any).matching(identifier: "creator.material").firstMatch
        XCTAssertTrue(draftMaterial.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertTrue((draftMaterial.value as? String)?.contains("Answer: Right ventricle") == true)
        app.navigationBars["New set"].buttons["Cancel"].tap()
        tapVisible(app.buttons["conversion.target.anki"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["conversion.count"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["conversion.save"].tap()
        XCTAssertTrue(button(startingWith: "Shared circulation · Cards", in: app).waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["mode.anki"].isSelected)
        openTourMode("mcq", in: app)
        XCTAssertTrue(button(startingWith: "Shared circulation", in: app).exists)
    }

    @MainActor
    func testTimedStudyArtwork() {
        let app = launchRedesign()
        defer { app.terminate() }

        openTourMode("mcq", in: app)
        tapVisible(app.buttons["library.warmup"], in: app)
        app.buttons["Practice options"].tap()
        app.buttons["Timed practice"].tap()
        let start = app.buttons["exam.startMock"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        start.tap()
        let clock = app.descendants(matching: .any)["exam.mockClock"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Next"].isHittable)
        let option = app.buttons["exam.mockOption.0"]
        tapVisible(option, in: app)
        XCTAssertTrue(option.isSelected)
        XCTAssertTrue(clock.isHittable)
        XCTAssertTrue(app.buttons["Next"].isHittable)
        capture("light-artwork-timed")
    }

    @MainActor
    func testStudyArtworkAccessibility() {
        let app = launchRedesign(additionalArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM",
            "-UIAccessibilityReduceMotionEnabled", "YES"
        ])
        defer { app.terminate() }

        let quiz = app.buttons["mode.mcq"]
        XCTAssertTrue(quiz.isHittable)
        quiz.tap()
        tapVisible(app.buttons["library.warmup"], in: app)
        let check = app.buttons["quiz.primary"]
        XCTAssertTrue(check.waitForExistence(timeout: 8))
        XCTAssertTrue(check.isHittable)
        XCTAssertFalse(check.isEnabled)
        tapVisible(app.buttons["quiz.option.0"], in: app)
        XCTAssertTrue(check.isHittable)
        XCTAssertTrue(check.isEnabled)
        capture("light-artwork-accessibility")
    }

    @MainActor
    func testStudyShortcuts() {
        let app = launchRedesign()
        defer { app.terminate() }

        XCTAssertTrue(app.buttons["home.review"].isHittable)
        XCTAssertTrue(app.buttons["home.quickQuiz"].isHittable)
        let mock = app.buttons["home.mock"]
        tapVisible(mock, in: app)
        XCTAssertTrue(app.navigationBars["Mock paper"].waitForExistence(timeout: 8))
        app.navigationBars.buttons.firstMatch.tap()

        openTourMode("mcq", in: app)
        app.buttons["shelf.library"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["library.import"].isHittable)
        XCTAssertTrue(app.buttons["library.newFolder"].isHittable)
        app.navigationBars.buttons.firstMatch.tap()

        let search = app.textFields["library.search"]
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        search.typeText("lab values")
        let ward = app.buttons["home.ward"]
        XCTAssertTrue(ward.waitForExistence(timeout: 8))
        tapVisible(ward, in: app)
        XCTAssertTrue(app.buttons["ward.tab.labs"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testAutomaticSecondTry() {
        let app = launchRedesign()
        defer { app.terminate() }

        openTourMode("mcq", in: app)
        tapVisible(app.buttons["library.warmup"], in: app)
        for index in [0, 0, 2] {
            tapVisible(app.buttons["quiz.option.\(index)"], in: app)
            app.buttons["quiz.primary"].tap()
            app.buttons["quiz.primary"].tap()
        }
        XCTAssertTrue(app.staticTexts["Second try"].waitForExistence(timeout: 8))
        waitForRendering(app)
        capture("light-restore-second-try")
        tapVisible(app.buttons["quiz.option.1"], in: app)
        app.buttons["quiz.primary"].tap()
        app.buttons["quiz.primary"].tap()
        XCTAssertTrue(app.staticTexts["2 of 3 right"].waitForExistence(timeout: 8))
        capture("light-artwork-quiz-results")
    }

    @MainActor
    private func firstRun(theme: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.staticTexts["onboarding.welcomeTitle"].waitForExistence(timeout: 20))
        let skip = app.buttons["onboarding.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        capture("\(theme)-parity-onboarding")
        skip.tap()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 20))
    }

    @MainActor
    private func expandedStudy(theme: String) {
        let app = launchRedesign()
        defer { app.terminate() }
        app.buttons["home.settings"].tap()
        tapVisible(button(startingWith: "Card review", in: app), in: app)
        let fsrs = app.buttons["FSRS"]
        XCTAssertTrue(fsrs.waitForExistence(timeout: 6))
        fsrs.tap()
        XCTAssertTrue(fsrs.isSelected)
        capture("\(theme)-parity-review")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible(button(startingWith: "Account and sync", in: app), in: app)
        capture("\(theme)-parity-account")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 8))
        app.buttons["tab.study"].tap()
        let manage = app.buttons["home.manage"]
        XCTAssertTrue(manage.waitForExistence(timeout: 8))
        tapVisible(manage, in: app)
        capture("\(theme)-parity-library")
        tapVisible(app.buttons["library.newFolder"], in: app)
        let folder = app.textFields["Folder name"]
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        folder.tap()
        folder.typeText("Term 1")
        app.buttons["Save folder"].tap()
        XCTAssertTrue(button(startingWith: "Term 1", in: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible(app.buttons["home.exam"], in: app, above: app.buttons["tab.tools"])
        XCTAssertTrue(app.navigationBars["Exam prep"].waitForExistence(timeout: 5))
        capture("\(theme)-parity-exam")
        tapVisible(app.buttons["exam.track"], in: app)
        let track = button(startingWith: "USMLE Step 1", in: app)
        tapVisible(track, in: app)
        XCTAssertTrue(track.isSelected)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        openTourMode("narrate", in: app)
        tapVisible(button(startingWith: "Record or import audio", in: app), in: app)
        XCTAssertTrue(app.buttons["Record audio"].waitForExistence(timeout: 5))
        capture("\(theme)-parity-audio")
    }

    @MainActor
    private func launchRedesign(transcript: String? = nil, sharedSet: String? = nil,
                                additionalArguments: [String] = [], allowAI: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-onboardingComplete", "YES"]
            + (allowAI ? ["-study.ai-sharing.v1", "YES"] : []) + additionalArguments
        app.launchEnvironment["STUDY_TEST_SERVER"] = "http://127.0.0.1:18764"
        app.launchEnvironment["STUDY_TEST_TRANSCRIPT"] = transcript
        app.launchEnvironment["STUDY_TEST_SHARED_SET"] = sharedSet
        app.launch()
        XCTAssertTrue(app.buttons["mode.home"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor
    private func libraryRedesign(theme: String) {
        let app = launchRedesign()
        defer { app.terminate() }

        XCTAssertTrue(app.buttons["mode.home"].isSelected)
        XCTAssertTrue(app.buttons["home.review"].isHittable)
        XCTAssertTrue(app.textFields["library.search"].isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["home.wordmark"].exists)
        capture("\(theme)-redesign-home")

        app.scrollViews["library.scroll"].swipeUp()
        scrollTo(app.buttons["home.reasoning"], in: app)
        let pinned = app.descendants(matching: .any)["home.compactWordmark"]
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertLessThan(pinned.frame.midY, app.textFields["library.search"].frame.midY)
        capture("\(theme)-redesign-pinned")

        app.buttons["tab.study"].tap()
        for mode in ["cases", "osce", "narrate", "anki", "mcq"] {
            let tab = app.buttons["mode." + mode]
            XCTAssertTrue(tab.waitForExistence(timeout: 8))
            tapVisible(tab, in: app)
            let create = app.buttons["library.create"]
            XCTAssertTrue(create.waitForExistence(timeout: 5))
            XCTAssertTrue(create.isHittable)
            XCTAssertGreaterThan(create.frame.midY, app.frame.height * 0.65)
            if mode == "anki" { capture("\(theme)-redesign-card-library") }
            tapVisible(app.buttons["All study modes"], in: app, scrollingDown: false)
        }

        tapVisible(app.buttons["mode.mcq"], in: app)
        let quiz = app.buttons["library.warmup"]
        tapVisible(quiz, in: app)
        let check = app.buttons["Check answer"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertFalse(check.isEnabled)
        capture("\(theme)-redesign-quiz")
        app.buttons["quiz.option.0"].tap()
        XCTAssertTrue(check.isEnabled)
        check.tap()
        XCTAssertTrue(app.buttons["Next question"].waitForExistence(timeout: 5))
        capture("\(theme)-redesign-feedback")

        jump(to: "anki", in: app)
        tapVisible(app.buttons["library.create"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["creator.cardFormat"].waitForExistence(timeout: 5))
        tapVisible(app.buttons["Use sample anatomy notes"], in: app)
        capture("\(theme)-redesign-create")
        tapVisible(app.buttons["creator.continue"], in: app)
        XCTAssertTrue(app.buttons["creator.preset.recall"].waitForExistence(timeout: 5))
        capture("\(theme)-redesign-options")
    }

    @MainActor
    private func practiceRedesign(theme: String) {
        let app = launchRedesign()
        defer { app.terminate() }

        openTourMode("anki", in: app)
        tapVisible(button(startingWith: "Cardiology · blood flow", in: app), in: app)
        app.buttons["Reveal answer"].tap()
        let good = app.buttons["cards.rating.good"]
        XCTAssertTrue(good.isHittable)
        capture("\(theme)-redesign-recall")
        good.tap()
        XCTAssertTrue(app.staticTexts["2 left · 1 reviewed"].exists)

        jump(to: "cases", in: app)
        tapVisible(button(startingWith: "Example patients", in: app), in: app)
        tapVisible(button(startingWith: "Avery", in: app), in: app)
        XCTAssertTrue(app.staticTexts["Time-critical case"].exists)
        capture("\(theme)-redesign-case")
        let decide = app.buttons["case.decision"]
        tapVisible(button(startingWith: "Review the past medical history", in: app), in: app, above: decide)
        XCTAssertTrue(app.staticTexts["Patient died after a critical delay"].waitForExistence(timeout: 8))
        capture("\(theme)-redesign-case-result")

        app.buttons["Practise again"].tap()
        XCTAssertTrue(app.staticTexts["On arrival"].waitForExistence(timeout: 8))
        tapVisible(button(startingWith: "Assess airway and call for urgent help", in: app), in: app, above: decide)
        decide.tap()
        let confirm = app.buttons["case.finish"]
        tapVisible(button(startingWith: "Severe airway obstruction", in: app), in: app, above: confirm)
        tapVisible(button(startingWith: "Start immediate emergency management", in: app), in: app, above: confirm)
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Patient managed"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Discharge summary"].exists)

        jump(to: "osce", in: app)
        tapVisible(button(startingWith: "Blood pressure measurement", in: app), in: app)
        tapVisible(button(startingWith: "Blood pressure measurement", in: app), in: app)
        app.buttons["Reveal step"].tap()
        XCTAssertTrue(app.buttons["Redo step"].isHittable)
        capture("\(theme)-redesign-osce")
        app.buttons["I got it"].tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 5"].exists)

        jump(to: "narrate", in: app)
        tapVisible(button(startingWith: "Lecture · acid", in: app), in: app)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        app.buttons["Transcript"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["audio.transcript"].waitForExistence(timeout: 5))
        capture("\(theme)-redesign-audio")
    }

    @MainActor
    private func jump(to mode: String, in app: XCUIApplication) {
        let switchMode = app.buttons["study.switchMode"]
        XCTAssertTrue(switchMode.waitForExistence(timeout: 8))
        XCTAssertTrue(switchMode.isHittable)
        switchMode.tap()
        let option = app.buttons["study.switchMode." + mode]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        XCTAssertTrue(app.buttons["library.create"].waitForExistence(timeout: 8),
                      "The \(mode) shelf should open after switching modes.")
    }

    @MainActor
    private func studyAndSaveSet(theme: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-onboardingComplete", "YES"]
        app.launchEnvironment["STUDY_TEST_SERVER"] = "http://127.0.0.1:18764"
        app.launchArguments += ["-study.ai-sharing.v1", "YES"]
        defer { app.terminate() }
        app.launch()
        let warmup = app.buttons["library.warmup"]
        let home = app.buttons["mode.home"]
        let questions = app.buttons["mode.mcq"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        XCTAssertTrue(home.isSelected)
        XCTAssertFalse(questions.isSelected)
        let expandedWordmark = app.descendants(matching: .any)["home.wordmark"]
        let pinnedWordmark = app.descendants(matching: .any)["home.compactWordmark"]
        capture("\(theme)-01-start")
        XCTAssertTrue(expandedWordmark.exists)
        XCTAssertFalse(pinnedWordmark.exists, "The toolbar wordmark should be absent at the top.")
        app.scrollViews.firstMatch.swipeUp()
        scrollTo(app.buttons["home.reasoning"], in: app)
        capture("\(theme)-23-modeart")
        XCTAssertTrue(pinnedWordmark.waitForExistence(timeout: 5), "The wordmark should pin after scrolling.")
        XCTAssertLessThan(pinnedWordmark.frame.midY, app.textFields["library.search"].frame.midY)
        XCTAssertFalse(expandedWordmark.exists, "Only the pinned wordmark should be exposed after scrolling.")
        app.scrollViews.firstMatch.swipeDown()
        XCTAssertTrue(expandedWordmark.waitForExistence(timeout: 5))
        XCTAssertFalse(pinnedWordmark.exists)
        app.buttons["Study guide"].tap()
        XCTAssertTrue(app.navigationBars["Study guide"].waitForExistence(timeout: 5))
        capture("\(theme)-16-guide")
        app.buttons["Done"].tap()
        tapVisible(app.buttons["home.tutor"], in: app)
        type("What does the pulmonary valve do?", in: "assistant.input", app: app)
        app.buttons["Ask assistant"].tap()
        XCTAssertTrue(app.staticTexts["Recall check"].waitForExistence(timeout: 15))
        capture("\(theme)-08-assistant")
        app.buttons["Done"].tap()
        questions.tap()
        XCTAssertTrue(questions.isSelected)
        XCTAssertFalse(home.isSelected)
        XCTAssertTrue(warmup.waitForExistence(timeout: 5))
        tapVisible(warmup, in: app)

        let check = app.buttons["Check answer"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertFalse(check.isEnabled)
        capture("\(theme)-02-question")

        let disabledButton = check.screenshot().pngRepresentation
        let selected = app.buttons["quiz.option.0"]
        selected.tap()
        XCTAssertTrue(check.isEnabled)
        waitForRendering(check, differentFrom: disabledButton)
        capture("\(theme)-03-selection")
        check.tap()
        let next = app.buttons["Next question"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertEqual(selected.value as? String, "Incorrect answer")
        capture("\(theme)-04-feedback")
        tapVisible(app.buttons["accuracy.control"], in: app)
        XCTAssertTrue(app.navigationBars["Accuracy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Not checked"].exists)
        tapVisible(app.buttons["Check with Opus"], in: app)
        XCTAssertTrue(app.staticTexts["accuracy.result"].waitForExistence(timeout: 12))
        let layers = app.buttons["Verification layers"]
        if layers.isHittable { layers.tap() }
        capture("\(theme)-19-accuracy")
        app.buttons["Done"].tap()
        let tutor = app.buttons["Walk me through this"]
        if !tutor.isHittable { app.swipeUp() }
        tutor.tap()
        app.buttons["Ask assistant"].tap()
        XCTAssertTrue(app.staticTexts["Recall check"].waitForExistence(timeout: 15))
        app.buttons["Done"].tap()
        next.tap()

        app.buttons["quiz.option.0"].tap()
        check.tap()
        next.tap()
        app.buttons["quiz.option.2"].tap()
        check.tap()
        app.buttons["See results"].tap()
        XCTAssertTrue(app.staticTexts["2 of 3 right"].waitForExistence(timeout: 5))
        capture("\(theme)-05-results")

        app.buttons["Practise mistakes"].tap()
        app.buttons["quiz.option.1"].tap()
        check.tap()
        app.buttons["See results"].tap()
        XCTAssertTrue(app.staticTexts["1 of 1 right"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        tapVisible(app.buttons["library.create.manual"], in: app)
        XCTAssertTrue(app.navigationBars["New set"].waitForExistence(timeout: 5))
        capture("\(theme)-06-editor")
        type("Musculoskeletal anatomy", in: "editor.title", app: app)
        type("Which structure attaches muscle to bone?", in: "editor.stem", app: app)
        type("Tendon", in: "editor.option.0", app: app)
        type("Ligament", in: "editor.option.1", app: app)
        let save = app.buttons["Save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let saved = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Musculoskeletal anatomy")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 8))

        app.terminate()
        app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        XCTAssertTrue(home.isSelected)
        questions.tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "The saved set should survive relaunch.")
        scrollTo(saved, in: app)
        capture("\(theme)-07-library")
        saved.tap()
        XCTAssertTrue(app.staticTexts["Which structure attaches muscle to bone?"].waitForExistence(timeout: 5))
        app.buttons["quiz.option.0"].tap()
        app.buttons["Check answer"].tap()
        app.buttons["See results"].tap()
        XCTAssertTrue(app.staticTexts["1 of 1 right"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        tapVisible(app.buttons["library.create"], in: app)
        XCTAssertTrue(app.navigationBars["Generate MCQs"].waitForExistence(timeout: 5))
        tapVisible(app.buttons["Use sample anatomy notes"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["creator.step.1"].isSelected)
        capture("\(theme)-17-creator")
        tapVisible(app.buttons["creator.continue"], in: app)
        XCTAssertTrue(app.staticTexts["Coverage"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["creator.step.2"].isSelected)
        let hard = app.buttons["creator.difficulty.challenge"]
        XCTAssertEqual(hard.label, "Hard")
        tapVisible(hard, in: app)
        XCTAssertTrue(hard.isSelected)
        capture("\(theme)-21-coverage")
        if theme == "light" {
            type("75", in: "creator.count", app: app)
            XCTAssertEqual(app.textFields["creator.count"].value as? String, "75")
        }
        tapVisible(app.buttons["creator.continue"], in: app)
        let vignette = app.buttons["creator.preset.vignettes"]
        tapVisible(vignette, in: app)
        let distractors = app.buttons["creator.preset.distractors"]
        tapVisible(distractors, in: app)
        XCTAssertTrue(vignette.isSelected && distractors.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["creator.step.3"].isSelected)
        capture("\(theme)-22-instructions")
        let prompt = app.descendants(matching: .any).matching(identifier: "creator.prompt").firstMatch
        scrollTo(prompt, in: app)
        type("Use short stems.", in: "creator.prompt", app: app)
        XCTAssertEqual(prompt.value as? String, "Use short stems.")
        tapVisible(app.buttons["creator.generate"], in: app)
        XCTAssertTrue(app.staticTexts["Review your questions"].waitForExistence(timeout: 15),
                      app.staticTexts.matching(identifier: "creator.error").firstMatch.debugDescription)
        XCTAssertTrue(app.staticTexts["Drafted 5 distinct concepts"].exists)
        if theme == "light" {
            XCTAssertTrue(app.staticTexts["You requested 75. The matching notes supported 5 distinct concepts."].exists)
        }
        capture("\(theme)-09-generated")
        let saveGenerated = app.buttons["Save question set"]
        tapVisible(saveGenerated, in: app)
        let generated = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Anatomy from lecture notes")).firstMatch
        XCTAssertTrue(generated.waitForExistence(timeout: 10))
        tryModes(app, theme: theme)
        generateAndStudyCards(app, theme: theme)
        checkSavedSet(app, theme: theme)
        captureLibraryTools(app, theme: theme)
    }

    @MainActor
    private func tryModes(_ app: XCUIApplication, theme: String) {
        func select(_ id: String) {
            app.terminate()
            app.launch()
            openTourMode(id, in: app)
        }

        select("anki")
        tapVisible(button(startingWith: "Cardiology · blood flow", in: app), in: app)
        app.buttons["Reveal answer"].tap()
        XCTAssertTrue(app.staticTexts["How well did you remember?"].exists)
        let ratings = ["again", "hard", "good", "easy"].map { app.buttons["cards.rating." + $0] }
        XCTAssertTrue(ratings.allSatisfy(\.isHittable))
        XCTAssertLessThan(abs(ratings[3].frame.midY - ratings[0].frame.midY), 2)
        XCTAssertGreaterThan(ratings[3].frame.minX, ratings[0].frame.maxX)
        capture("\(theme)-10-cards")
        app.buttons["cards.rating.good"].tap()
        XCTAssertTrue(app.staticTexts["2 left · 1 reviewed"].exists)

        select("cases")
        button(startingWith: "Example patients", in: app).tap()
        button(startingWith: "Jordan", in: app).tap()
        XCTAssertTrue(app.staticTexts["On arrival"].exists)
        capture("\(theme)-11-case")
        tapVisible(button(startingWith: "Ask about fluid intake", in: app), in: app)
        XCTAssertTrue(app.staticTexts["Two days of vomiting with reduced fluid intake."].exists)

        select("osce")
        button(startingWith: "Blood pressure measurement", in: app).tap()
        button(startingWith: "Blood pressure measurement", in: app).tap()
        app.buttons["Reveal step"].tap()
        XCTAssertTrue(app.staticTexts["Introduce yourself, confirm identity and explain the measurement."].exists)
        capture("\(theme)-12-osce")
        app.buttons["Redo step"].tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 5"].exists)
        XCTAssertFalse(app.staticTexts["Introduce yourself, confirm identity and explain the measurement."].exists)
        app.buttons["Reveal step"].tap()
        app.buttons["I got it"].tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 5"].exists)

        select("anki")
        XCTAssertFalse(app.buttons["mode.book"].exists)
        tapVisible(app.buttons["library.create"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["creator.cardFormat"].waitForExistence(timeout: 5))
        app.buttons["Write"].tap()
        type("Mixed recall", in: "creator.name", app: app)
        app.buttons["creator.keyboardDone"].tap()
        type("What connects muscle to bone?", in: "deck.question", app: app)
        app.buttons["creator.keyboardDone"].tap()
        type("A tendon.", in: "deck.answer", app: app)
        app.buttons["creator.keyboardDone"].tap()
        tapVisible(app.buttons["deck.add"], in: app)
        tapVisible(app.buttons["Cloze"], in: app, scrollingDown: false)
        type("The {{optic nerve}} carries signals from the retina.", in: "deck.cloze", app: app)
        app.buttons["creator.keyboardDone"].tap()
        tapVisible(app.buttons["deck.add"], in: app)
        tapVisible(app.buttons["Image occlusion"], in: app, scrollingDown: false)
        XCTAssertTrue(app.buttons["Open image"].exists)
        XCTAssertTrue(app.buttons["2 cards in deck"].exists)
        capture("\(theme)-13-deckeditor")
        tapVisible(app.buttons["Save deck"], in: app)
        XCTAssertTrue(button(startingWith: "Mixed recall", in: app).waitForExistence(timeout: 8))

        select("narrate")
        button(startingWith: "Lecture · acid", in: app).tap()
        XCTAssertTrue(app.staticTexts["Line 1 of 4"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["audio.transcript"].exists)
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        let advanced = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "Line [2-4] of 4")).firstMatch
        XCTAssertTrue(advanced.waitForExistence(timeout: 30))
        capture("\(theme)-14-audio")
        app.buttons["Pause"].tap()

        app.terminate()
        app.launch()
        app.buttons["home.plan"].tap()
        XCTAssertTrue(app.navigationBars["Exam plan"].exists)
        app.buttons["Start block 1"].tap()
        XCTAssertTrue(app.buttons["Pause"].exists)
        capture("\(theme)-15-plan")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].exists)
    }

    @MainActor
    private func generateAndStudyCards(_ app: XCUIApplication, theme: String) {
        app.terminate()
        app.launch()
        openTourMode("anki", in: app)
        app.buttons["library.create"].tap()
        tapVisible(app.buttons["Use sample anatomy notes"], in: app)
        tapVisible(app.buttons["creator.cardFormat"], in: app, scrollingDown: false)
        app.buttons["Mixed"].tap()
        capture("\(theme)-24-cardmaterial")
        tapVisible(app.buttons["creator.continue"], in: app)
        let recall = app.buttons["creator.preset.recall"]
        tapVisible(recall, in: app)
        XCTAssertTrue(recall.isSelected)
        capture("\(theme)-25-cardinstructions")
        tapVisible(app.buttons["Generate cards"], in: app)
        XCTAssertTrue(app.staticTexts["Review your cards"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Cloze"].exists)
        capture("\(theme)-18-carddraft")
        tapVisible(app.buttons["Save and study"], in: app)
        XCTAssertTrue(app.navigationBars["Anatomy recall cards"].waitForExistence(timeout: 10))
        app.buttons["Reveal answer"].tap()
        XCTAssertTrue(app.staticTexts["How well did you remember?"].exists)
    }

    @MainActor
    private func checkSavedSet(_ app: XCUIApplication, theme: String) {
        app.terminate()
        app.launch()
        tapVisible(app.buttons["library.accuracy"], in: app)
        XCTAssertTrue(app.navigationBars["Library accuracy"].waitForExistence(timeout: 5))
        tapVisible(button(startingWith: "Musculoskeletal anatomy", in: app), in: app)
        XCTAssertTrue(app.navigationBars["Set accuracy"].waitForExistence(timeout: 5))
        let start = app.buttons["scan.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.staticTexts["Check complete. Reports are saved."].waitForExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["scan.summary"].label, "1 of 1 complete")
        capture("\(theme)-20-libraryaccuracy")
    }

    @MainActor
    private func captureLibraryTools(_ app: XCUIApplication, theme: String) {
        app.terminate()
        app.launch()
        tapVisible(app.buttons["Progress"], in: app)
        XCTAssertTrue(app.navigationBars["Progress by subject"].waitForExistence(timeout: 5))
        capture("\(theme)-26-progress")

        app.terminate()
        app.launch()
        tapVisible(app.buttons["home.rules"], in: app)
        XCTAssertTrue(app.staticTexts["No rules yet"].waitForExistence(timeout: 5))
        capture("\(theme)-27-rules")

        app.terminate()
        app.launch()
        openTourMode("cases", in: app)
        app.buttons["library.create"].tap()
        XCTAssertTrue(app.staticTexts["Material"].waitForExistence(timeout: 5))
        capture("\(theme)-28-casematerial")
    }

    private func button(startingWith name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    @MainActor
    private func tapVisible(_ element: XCUIElement, in app: XCUIApplication, scrollingDown: Bool = true,
                            above fixedControl: XCUIElement? = nil) {
        scrollTo(element, in: app, scrollingDown: scrollingDown, above: fixedControl)
        element.tap()
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, scrollingDown: Bool = true,
                          above fixedControl: XCUIElement? = nil) {
        let editor = app.scrollViews["creator.scroll"]
        let scroll = editor.exists ? editor : app.scrollViews.firstMatch
        func isVisible() -> Bool {
            guard element.isHittable else { return false }
            // XCTest can mark a scrolled row hittable while its tap point is under a fixed control.
            guard let fixedControl else { return true }
            return element.frame.midY < fixedControl.frame.minY - 12
        }
        for _ in 0..<4 {
            if isVisible() { break }
            if scrollingDown { scroll.swipeUp() }
            else { scroll.swipeDown() }
        }
        // A screen keeps its offset when it comes back from a pushed page, so the control can be above.
        for _ in 0..<4 where !isVisible() {
            if scrollingDown { scroll.swipeDown() }
            else { scroll.swipeUp() }
        }
        XCTAssertTrue(isVisible(), "Expected a visible study action: \(element)")
    }

    @MainActor
    private func type(_ text: String, in identifier: String, app: XCUIApplication) {
        let field = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    // Accessibility updates before the SwiftUI transition reaches the simulator display.
    @MainActor
    private func waitForRendering(_ subject: any XCUIScreenshotProviding, differentFrom previous: Data? = nil) {
        let deadline = Date(timeIntervalSinceNow: 6)
        var lastFrame: Data?
        repeat {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
            let frame = subject.screenshot().pngRepresentation
            if frame != previous && frame == lastFrame { return }
            lastFrame = frame
        } while Date() < deadline
        XCTFail("The view did not finish rendering.")
    }

    @MainActor
    private func captureGuide(_ name: String) {
        // Let the control settle before capturing the gently pulsing spotlight.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.65))
        capture(name)
    }

    @MainActor
    func testLiveMedGemmaPDFPipeline() {
        continueAfterFailure = false
        let pdfPath = ProcessInfo.processInfo.environment["STUDY_TEST_PDF_PATH"] ?? "/tmp/stethoscore-medgemma-lecture.pdf"
        let pdfName = URL(fileURLWithPath: pdfPath).lastPathComponent
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            "-onboardingComplete", "YES",
            "-study.ai-sharing.v1", "YES",
            "-stethoscore.aiTier", "free"
        ]
        app.launchEnvironment["STUDY_TEST_SERVER"] = "http://127.0.0.1:18764"
        app.launchEnvironment["STUDY_TEST_PDF_PATH"] = pdfPath
        defer { app.terminate() }
        app.launch()

        let home = app.buttons["mode.home"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "Home screen did not appear.")

        // 1. Open Questions shelf and launch Generate MCQs creator with real PDF imported via PDFKit
        openTourMode("mcq", in: app)
        tapVisible(app.buttons["library.create"], in: app)
        XCTAssertTrue(app.navigationBars["Generate MCQs"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts[pdfName].waitForExistence(timeout: 10),
                      "Expected PDF file \(pdfName) to load via PDFKit inside NewStudySet.")
        capture("medgemma-01-pdf-loaded")

        // 2. Step through Coverage (request 2 exam MCQs) -> Instructions -> Generate
        tapVisible(app.buttons["creator.continue"], in: app)
        XCTAssertTrue(app.staticTexts["Coverage"].waitForExistence(timeout: 8))
        type("2", in: "creator.count", app: app)
        if app.buttons["creator.keyboardDone"].isHittable { app.buttons["creator.keyboardDone"].tap() }
        tapVisible(app.buttons["creator.continue"], in: app)
        tapVisible(app.buttons["creator.generate"], in: app)

        // 3. Wait for real local MedGemma 2 generation via Stethoscore Server
        let reviewTitle = app.staticTexts["Review your questions"]
        XCTAssertTrue(reviewTitle.waitForExistence(timeout: 360),
                      "MedGemma 2 generation failed or timed out: \(app.staticTexts.matching(identifier: "creator.error").firstMatch.debugDescription)")
        capture("medgemma-02-generated-review")

        // 4. Save the MedGemma 2 generated question set inside the iOS app
        tapVisible(app.buttons["Save question set"], in: app)
        XCTAssertTrue(app.buttons["library.create"].waitForExistence(timeout: 15),
                      "Expected return to Questions shelf after saving generated set.")
        let savedSet = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "stethoscore-medgemma-lecture")).firstMatch
        XCTAssertTrue(savedSet.waitForExistence(timeout: 10),
                      "Expected saved MedGemma 2 question set to appear on the Questions shelf.")
        capture("medgemma-03-saved-shelf")

        // 5. Open the saved MedGemma 2 set and answer a live generated question in the Quiz UI
        tapVisible(savedSet, in: app, above: app.buttons["library.create"])
        let firstOption = app.buttons["quiz.option.0"]
        XCTAssertTrue(firstOption.waitForExistence(timeout: 10),
                      "Expected MedGemma 2 quiz question options to appear.")
        firstOption.tap()
        app.buttons["Check answer"].tap()
        XCTAssertTrue(app.buttons["Next question"].waitForExistence(timeout: 8) || app.buttons["See results"].exists,
                      "Expected checked answer feedback after answering MedGemma 2 question.")
        capture("medgemma-04-quiz-live")
        app.navigationBars.buttons.firstMatch.tap()

        // 6. Verify instant live MedGemma 2 Study Assistant tutoring inside the iOS app
        XCTAssertTrue(home.waitForExistence(timeout: 10), "Expected Home dock button after returning from Quiz.")
        home.tap()
        tapVisible(app.buttons["home.tutor"], in: app, above: app.buttons["tab.tools"])
        type("Which coronary artery supplies the anterior wall of the left ventricle?", in: "assistant.input", app: app)
        app.buttons["Ask assistant"].tap()
        XCTAssertTrue(app.staticTexts["Recall check"].waitForExistence(timeout: 180),
                      "MedGemma 2 tutor response did not complete.")
        capture("medgemma-05-tutor-answer")
        app.buttons["Done"].tap()
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                       uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
