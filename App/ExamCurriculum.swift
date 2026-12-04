import Foundation

// Exam data and study algorithms adapted from red-pen-ios at 82a00b1.

/// The exam the student is sitting, so questions and stations are written in
/// that exam's shape: its question style, its units, whose guidelines, and
/// how its clinical stations are run and marked.
///
/// The same fact is a different question in Boston and in Birmingham: a
/// USMLE vignette gives a glucose in mg/dL and expects US guidelines, a PLAB
/// one gives mmol/L and expects NICE and the BNF.
///
/// Foundation only, so the prompts that use it can be tested without a model.
enum ExamTrack: String, CaseIterable, Identifiable {
    case general, usmle, plab, mrcp, mrcs

    var id: String { rawValue }

    static let storageKey = "examTrack"

    /// The one the student picked, or general revision.
    /// Where the exam date is kept (seconds since 1970, 0 for none).
    static let dateKey = "examDate"

    static var current: ExamTrack {
        ExamTrack(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .general
    }

    var title: String {
        switch self {
        case .general: return "General revision"
        case .usmle: return "USMLE Step 1 / Step 2 CK"
        case .plab: return "PLAB 1 & 2"
        case .mrcp: return "MRCP(UK) Part 1, 2 & PACES"
        case .mrcs: return "MRCS Part A & B"
        }
    }

    /// Seconds a question gets in this exam's written paper, for timed exam
    /// mode: the paper's length divided by its questions, rounded. General
    /// revision gets a middling pace that is neither exam's.
    var secondsPerQuestion: Int {
        switch self {
        case .general: return 75
        case .usmle: return 90   // 40 questions in an hour-long block
        case .plab: return 60    // 180 questions in three hours
        case .mrcp: return 108   // 100 questions in three hours
        case .mrcs: return 60    // Part A's pace, near enough
        }
    }

    /// Minutes with the patient in one of this exam's clinical stations, for
    /// the OSCE station timer.
    var stationMinutes: Int {
        switch self {
        case .plab: return 8     // PLAB 2
        case .mrcp: return 10    // a PACES encounter
        case .mrcs: return 9     // MRCS Part B
        case .usmle, .general: return 15
        }
    }

    /// The opening line of the MCQ writer's instructions.
    var mcqStyle: String {
        switch self {
        case .general:
            return "You are writing single-best-answer multiple-choice questions for a medical student's exam revision, in the NBME/USMLE \"one-best-answer\" style."
        case .usmle:
            return "You are writing USMLE Step 1 / Step 2 CK single-best-answer questions in the NBME style: most are clinical vignettes (age, sex, setting, history, vitals, examination, labs) that end in one clear question. Use US conventional units (mg/dL, \u{00B0}F alongside \u{00B0}C), US generic drug names (acetaminophen, epinephrine) and current US guidelines (e.g. ACC/AHA, ADA, USPSTF, IDSA). Step 1 questions lean on mechanism, pathology and pharmacology; Step 2 CK questions on diagnosis, next best step and management."
        case .plab:
            return "You are writing PLAB 1 single-best-answer questions (the GMC's exam) at the level of a UK foundation-year doctor: short clinical scenarios set in UK practice (GP surgery, A&E, wards) with one best answer from five. Use SI units (mmol/L, \u{00B5}mol/L), UK drug names (paracetamol, adrenaline), and current NICE guidance, NICE CKS and the BNF; where UK and US practice differ, the UK answer is correct. Favour common and dangerous presentations, safe prescribing, ethics and GMC Good Medical Practice."
        case .mrcp:
            return "You are writing MRCP(UK) Part 1 / Part 2 written best-of-five questions at the level of a UK core medical trainee: detailed clinical scenarios with investigation results to interpret (blood tests, ECG and imaging descriptions, blood gases). Use SI units, UK drug names and current UK practice (NICE, BTS, BSG, ESC as used in the UK). Part 1 leans on the science and mechanism behind the medicine; Part 2 on diagnosis, investigation and management decisions."
        case .mrcs:
            return "You are writing MRCS Part A single-best-answer questions (Royal Colleges of Surgeons): applied basic sciences - applied surgical anatomy, physiology and pathology - and the principles of surgery in general (perioperative care, trauma, surgical oncology, infection). Use SI units, UK drug names and UK surgical practice (NICE, ATLS). Anatomy questions should test relations, nerve and blood supply, and the clinical consequence of an injury."
        }
    }

    /// What is added to the OSCE writer's instructions: how this exam's
    /// clinical stations are run and marked.
    var osceStyle: String? {
        switch self {
        case .general: return nil
        case .usmle:
            return "Write each station as a USMLE-style patient encounter: focused history, focused physical examination, counselling, and the patient note (history, examination, differential diagnosis with supporting findings, first investigations)."
        case .plab:
            return "Write each station as a PLAB 2 station: 8 minutes with the patient after 1.5 minutes' reading, set in UK practice, marked on data gathering, clinical management and interpersonal skills. Include safety-netting, checking understanding, and follow-up that a UK foundation doctor would arrange."
        case .mrcp:
            return "Write each station as an MRCP PACES station (history taking, communication and ethics, or a clinical examination station), marked on the PACES skills: physical examination, identifying physical signs, clinical communication, differential diagnosis, clinical judgement, managing patients' concerns and maintaining patient welfare."
        case .mrcs:
            return "Write each station as an MRCS Part B OSCE station (anatomy and surgical pathology, applied physiology and critical care, clinical and procedural skills, or communication skills), with the surgical-safety steps examiners mark: consent, WHO checklist items, asepsis and documentation."
        }
    }
}

// The most common medical exams, each with its format and blueprint, so the
// whole app can put one first: how questions are written (options, stem
// length, lead-ins, units), which topics a generated set leans on, what to
// study next, the coverage map, the mock paper and its clock, and how strict
// the accuracy engine is.
//
// Every blueprint cites where it comes from. Where the exam publishes ranges
// (USMLE, COMLEX), the weights are the ranges' midpoints, normalised to 100%.
// Where it publishes a content map but no percentages (PLAB / MLA, MCC, AMC,
// SCFHS, the Gulf regulators, NBEMS "indicative" numbers), the weights are
// OUR approximation and `blueprintIsApproximate` says so on screen. Exams
// change their formats: every entry was checked against what was public in
// 2025-2026 and the screen always tells the student to confirm with the exam.
//
// Foundation only: tested on Linux (Tests/ExamCatalogTests.swift). The server
// keeps the prompt-relevant half (server/exams.js) and a test checks the two
// agree.

/// A topic area a blueprint is written in. Organ systems for the clinical
/// exams, subjects for the Indian ones, sciences for the basic-science ones -
/// one list, so any two exams can be compared and combined.
enum ExamDomain: String, CaseIterable, Identifiable, Codable {
    case anatomy, physiology, biochemistry, pathology, pharmacology, microbiology, immunology
    case genetics, multisystem, biostatistics, ethics, forensic, community
    case cardio, resp, gi, endocrine, renal, neuro, msk, heme, id, derm, psychiatry
    case peds, obstetrics, gynaecology, ent, ophthalmology, oncology, surgery, orthopaedics
    case anaesthesia, radiology, emergency, geriatrics, palliative, sexualHealth, omm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .anatomy: return "Anatomy"
        case .physiology: return "Physiology"
        case .biochemistry: return "Biochemistry"
        case .pathology: return "Pathology"
        case .pharmacology: return "Pharmacology"
        case .microbiology: return "Microbiology"
        case .immunology: return "Immunology"
        case .genetics: return "Genetics"
        case .multisystem: return "Multisystem processes"
        case .biostatistics: return "Biostatistics and epidemiology"
        case .ethics: return "Ethics, law and communication"
        case .forensic: return "Forensic medicine"
        case .community: return "Community and public health"
        case .cardio: return "Cardiovascular"
        case .resp: return "Respiratory"
        case .gi: return "Gastrointestinal and liver"
        case .endocrine: return "Endocrine and metabolic"
        case .renal: return "Renal and urinary"
        case .neuro: return "Nervous system"
        case .msk: return "Musculoskeletal and rheumatology"
        case .heme: return "Blood and haematology"
        case .id: return "Infectious disease"
        case .derm: return "Skin"
        case .psychiatry: return "Psychiatry and behavioural health"
        case .peds: return "Paediatrics"
        case .obstetrics: return "Obstetrics"
        case .gynaecology: return "Gynaecology and breast"
        case .ent: return "Ear, nose and throat"
        case .ophthalmology: return "Ophthalmology"
        case .oncology: return "Oncology"
        case .surgery: return "General surgery"
        case .orthopaedics: return "Orthopaedics"
        case .anaesthesia: return "Anaesthesia and perioperative"
        case .radiology: return "Radiology"
        case .emergency: return "Acute and emergency"
        case .geriatrics: return "Older adults"
        case .palliative: return "Palliative care"
        case .sexualHealth: return "Sexual health"
        case .omm: return "Osteopathic principles (OMM)"
        }
    }
}

/// One line of a blueprint: a topic area and its weight. `weight` is as the
/// source gives it (a range's midpoint, questions out of 200...); the exam
/// normalises the whole blueprint to percent.
struct BlueprintShare: Hashable {
    let domain: ExamDomain
    let weight: Double
    /// The exam's own name for the area, when it differs from the domain's.
    let label: String?

    var title: String { label ?? domain.title }
}

/// Where the exam is sat, for grouping the picker.
enum ExamRegion: String, CaseIterable, Identifiable {
    case usa, uk, canada, australia, india, gulf, egypt, international

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usa: return "United States"
        case .uk: return "United Kingdom"
        case .canada: return "Canada"
        case .australia: return "Australia"
        case .india: return "India"
        case .gulf: return "Saudi Arabia and the Gulf"
        case .egypt: return "Egypt"
        case .international: return "International"
        }
    }
}

/// The exams sat in one region, for the picker.
struct ExamRegionGroup: Identifiable {
    let region: ExamRegion
    let exams: [TargetExam]
    var id: String { region.rawValue }
}

/// The openly licensed bank whose items show this exam's style
/// (ExamExemplars; server/bench/exam-exemplars.mjs).
enum ExemplarSource: String, Codable {
    /// MedQA's Step 1 items (MIT): long vignettes, mechanism lead-ins.
    case medqaStep1 = "medqa-step1"
    /// MedQA's Step 2 and 3 items: long vignettes, diagnosis and management.
    case medqaStep23 = "medqa-step23"
    /// MedMCQA (Apache-2.0): AIIMS / NEET-PG one-liners, four options.
    case medmcqa
}

/// One exam, as the app puts it first.
struct TargetExam: Identifiable, Hashable {
    let id: String
    /// "USMLE Step 2 CK": in the picker and on the dashboard.
    let name: String
    /// "Step 2 CK": on a set's badge.
    let shortName: String
    let region: ExamRegion
    /// The existing track whose units, guidelines and OSCE style it shares.
    let family: ExamTrack
    /// Options per question: 5 for single-best-of-five, 4 where the exam uses A-D.
    let options: Int
    /// A typical stem's length, in words.
    let stemWords: ClosedRange<Int>
    /// How this exam asks: its usual lead-ins.
    let leadIns: String
    /// Units, drug names, whose guidelines.
    let conventions: String
    /// Roughly how many questions are pure recall rather than a clinical case.
    let recallShare: Double
    let blueprint: [BlueprintShare]
    /// The published document the blueprint follows.
    let blueprintSource: String
    /// True when the weights are our estimate rather than the exam's numbers.
    let blueprintIsApproximate: Bool
    /// The written paper as sat: sections, each with its count and clock.
    let sections: [MockSectionSpec]
    /// USMLE-style blocks: the student chooses how many to sit.
    let sitsBlockwise: Bool
    /// Each section is its own paper, sat on its own (MRCP's two papers).
    let sitsSeparately: Bool
    /// How the real exam runs, in a line.
    let paperNote: String
    /// A rough pass mark as a fraction, for the readiness estimate only.
    let passMark: Double
    let passNote: String
    /// Marks lost for a wrong answer, when the exam takes them.
    let negativeMarking: String?
    let exemplars: ExemplarSource
    /// 0-1: how much stricter the accuracy engine is on this exam's
    /// management questions (AccuracyModel.stricter). Step 2 CK and 3 are
    /// mostly "next best step", where a subtly wrong key does the most harm.
    let accuracyStrictness: Double
    /// False when the exam publishes too little to be sure of the format.
    let formatConfirmed: Bool

    /// Seconds per question across the whole paper.
    var secondsPerQuestion: Int {
        let q: Int = sections.reduce(0) { $0 + $1.questions }
        let m: Int = sections.reduce(0) { $0 + $1.minutes }
        guard q > 0 else { return 60 }
        return Int((Double(m * 60) / Double(q)).rounded())
    }

    var totalWeight: Double { blueprint.reduce(0) { $0 + $1.weight } }

    /// The blueprint in percent, largest first; sums to 100.
    var shares: [(domain: ExamDomain, title: String, percent: Double)] {
        let total: Double = max(totalWeight, 0.0001)
        let rows: [(domain: ExamDomain, title: String, percent: Double)] = blueprint.map {
            (domain: $0.domain, title: $0.title, percent: $0.weight / total * 100)
        }
        return rows.sorted { $0.percent > $1.percent }
    }

    /// Percent for one domain (0 when the exam does not test it by name).
    func percent(_ domain: ExamDomain) -> Double {
        let total: Double = max(totalWeight, 0.0001)
        let w: Double = blueprint.filter { $0.domain == domain }.reduce(0) { $0 + $1.weight }
        return w / total * 100
    }
}

// MARK: - The catalogue

enum ExamCatalog {

    static var all: [TargetExam] {
        [step1, step2ck, step3, comlex1, comlex2, plab1, mrcp1, mrcsA, mccqe1, amc,
         neetpg, inicet, fmge, smle, dha, doh, mohap, qchp, omsb, emle, ifom]
    }

    static func exam(_ id: String?) -> TargetExam? {
        guard let id, !id.isEmpty else { return nil }
        return all.first { $0.id == id }
    }

    /// The catalogue in the picker's order: by region, as listed.
    static var byRegion: [ExamRegionGroup] {
        let list: [TargetExam] = all
        return ExamRegion.allCases.compactMap { region -> ExamRegionGroup? in
            let exams: [TargetExam] = list.filter { $0.region == region }
            return exams.isEmpty ? nil : ExamRegionGroup(region: region, exams: exams)
        }
    }

    private static func s(_ domain: ExamDomain, _ weight: Double, _ label: String? = nil) -> BlueprintShare {
        BlueprintShare(domain: domain, weight: weight, label: label)
    }

    private static func blocks(_ count: Int, questions: Int, minutes: Int, name: String = "Block") -> [MockSectionSpec] {
        (1...count).map { MockSectionSpec(title: "\(name) \($0)", questions: questions, minutes: minutes) }
    }

    static let usUnits: String = "US conventional units (mg/dL, \u{00B0}F alongside \u{00B0}C), US generic drug names (acetaminophen, epinephrine) and current US guidelines"
    static let ukUnits: String = "SI units (mmol/L), UK drug names (paracetamol, adrenaline) and current NICE / BNF guidance; where UK and US practice differ, the UK answer is correct"
    static let intlUnits: String = "SI units, international generic drug names and current international guidelines (WHO and the major specialty societies)"
    static let indiaUnits: String = "SI units, and the answers given by the standard Indian postgraduate textbooks"

    // MARK: United States

    /// USMLE Step 1 Content Outline and Specifications (usmle.org, "Step 1
    /// Content Outline", 2024-2026 edition): system ranges, midpoints here.
    /// Human development 1-3%; blood, lymphoreticular and immune 9-13%;
    /// behavioural health and nervous system / special senses 10-14%;
    /// musculoskeletal, skin 6-10%; cardiovascular 6-10%; respiratory and
    /// renal 11-15%; gastrointestinal 6-10%; reproductive and endocrine 12-16%;
    /// multisystem 8-12%; biostatistics and epidemiology 4-6%; social
    /// sciences (communication, ethics) 6-9%. Split within a shared range is
    /// ours. Seven 60-minute blocks of up to 40 items; pass/fail since 2022.
    static let step1 = TargetExam(
        id: "step1", name: "USMLE Step 1", shortName: "Step 1", region: .usa, family: .usmle,
        options: 5, stemWords: 90...200,
        leadIns: "mechanism, most likely cause, underlying pathophysiology, the drug's mechanism or adverse effect, the expected lab or histology finding",
        conventions: usUnits, recallShare: 0.1,
        blueprint: [s(.genetics, 3, "Human development and genetics"), s(.heme, 7, "Blood and lymphoreticular"), s(.immunology, 4, "Immune system"),
                    s(.psychiatry, 5, "Behavioural health"), s(.neuro, 7, "Nervous system and special senses"),
                    s(.msk, 5), s(.derm, 3), s(.cardio, 8), s(.resp, 6.5), s(.renal, 6.5), s(.gi, 8),
                    s(.endocrine, 7), s(.obstetrics, 3, "Pregnancy"), s(.gynaecology, 4, "Reproductive system and breast"),
                    s(.multisystem, 10, "Multisystem processes and disorders"), s(.biostatistics, 5),
                    s(.ethics, 8, "Social sciences: communication and ethics")],
        blueprintSource: "USMLE Step 1 Content Outline and Specifications (usmle.org): published ranges, midpoints",
        blueprintIsApproximate: false,
        sections: blocks(7, questions: 40, minutes: 60), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "Up to 280 questions in seven 60-minute blocks of up to 40, with break time, in one 8-hour day.",
        passMark: 0.60, passNote: "Pass/fail since January 2022; USMLE does not publish a percent-correct pass mark (about 60% is a common rough guide).",
        negativeMarking: nil, exemplars: .medqaStep1, accuracyStrictness: 0, formatConfirmed: true)

    /// USMLE Step 2 CK Content Outline (usmle.org): immune 3-5%, blood 4-6%,
    /// behavioural 8-10%, nervous 6-10%, skin 4-6%, musculoskeletal 6-10%,
    /// cardiovascular 7-11%, respiratory 7-11%, gastrointestinal 7-11%, renal
    /// and male reproductive 4-6%, pregnancy 4-6%, female reproductive and
    /// breast 4-6%, endocrine 5-9%, multisystem 7-9%, biostatistics 3-5%,
    /// social sciences (ethics, patient safety) 10-15%. Midpoints sum to
    /// 112.5 and are normalised. Eight 60-minute blocks of up to 40 items.
    static let step2ck = TargetExam(
        id: "step2ck", name: "USMLE Step 2 CK", shortName: "Step 2 CK", region: .usa, family: .usmle,
        options: 5, stemWords: 100...220,
        leadIns: "most likely diagnosis, next best step in management, most appropriate pharmacotherapy, most appropriate initial investigation, most likely complication",
        conventions: usUnits, recallShare: 0.05,
        blueprint: [s(.immunology, 4), s(.heme, 5), s(.psychiatry, 9), s(.neuro, 8), s(.derm, 5), s(.msk, 8), s(.cardio, 9),
                    s(.resp, 9), s(.gi, 9), s(.renal, 5, "Renal, urinary and male reproductive"), s(.obstetrics, 5),
                    s(.gynaecology, 5), s(.endocrine, 7), s(.multisystem, 8, "Multisystem processes and disorders"),
                    s(.biostatistics, 4), s(.ethics, 12.5, "Social sciences: ethics, law and patient safety")],
        blueprintSource: "USMLE Step 2 CK Content Outline (usmle.org): published ranges, midpoints normalised",
        blueprintIsApproximate: false,
        sections: blocks(8, questions: 40, minutes: 60), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "Up to 318 questions in eight 60-minute blocks of up to 40, in one 9-hour day.",
        passMark: 0.62, passNote: "A three-digit score; the passing standard is set by USMLE (around 214-218 in recent years). The percent here is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.5, formatConfirmed: true)

    /// USMLE Step 3 (usmle.org, Step 3 Content Outline): the same systems as
    /// Step 2 CK with more weight on biostatistics / interpreting the
    /// literature (5-10%) and on ambulatory management. Our midpoints.
    /// Day 1, Foundations of Independent Practice: 232 items in six 60-minute
    /// blocks; day 2, Advanced Clinical Medicine: 180 items in six 45-minute
    /// blocks, then 13 computer-based case simulations (not mocked here).
    static let step3 = TargetExam(
        id: "step3", name: "USMLE Step 3", shortName: "Step 3", region: .usa, family: .usmle,
        options: 5, stemWords: 100...230,
        leadIns: "most appropriate next step, screening and prevention, long-term and ambulatory management, prognosis, interpreting a study's results",
        conventions: usUnits, recallShare: 0.05,
        blueprint: [s(.immunology, 4), s(.heme, 4), s(.psychiatry, 9), s(.neuro, 7), s(.derm, 4), s(.msk, 7), s(.cardio, 10),
                    s(.resp, 9), s(.gi, 8), s(.renal, 5), s(.obstetrics, 5), s(.gynaecology, 5), s(.endocrine, 7),
                    s(.multisystem, 7, "Multisystem processes and disorders"), s(.biostatistics, 8, "Biostatistics and the medical literature"),
                    s(.ethics, 8, "Social sciences: ethics, law and patient safety")],
        blueprintSource: "USMLE Step 3 Content Outline (usmle.org): approximate midpoints",
        blueprintIsApproximate: true,
        sections: blocks(6, questions: 39, minutes: 60, name: "FIP block") + blocks(6, questions: 30, minutes: 45, name: "ACM block"),
        sitsBlockwise: true, sitsSeparately: false,
        paperNote: "Two days: Foundations of Independent Practice (about 232 questions, six 60-minute blocks), then Advanced Clinical Medicine (180 questions, six 45-minute blocks) and 13 case simulations.",
        passMark: 0.60, passNote: "A three-digit score; the passing standard is set by USMLE (about 200). The percent here is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.6, formatConfirmed: true)

    /// COMLEX-USA Level 1 (NBOME, nbome.org "COMLEX-USA Master Blueprint"):
    /// NBOME weights competency domains and clinical presentations, not organ
    /// systems; Osteopathic Principles and Practice is its own domain. The
    /// system split is OUR approximation. Pass/fail since 2022.
    static let comlex1 = TargetExam(
        id: "comlex1", name: "COMLEX-USA Level 1", shortName: "COMLEX 1", region: .usa, family: .usmle,
        options: 5, stemWords: 80...200,
        leadIns: "mechanism, most likely cause, the osteopathic structural finding, the most appropriate osteopathic manipulative treatment",
        conventions: usUnits, recallShare: 0.1,
        blueprint: [s(.omm, 12), s(.cardio, 8), s(.resp, 7), s(.gi, 7), s(.renal, 6), s(.neuro, 8), s(.psychiatry, 5),
                    s(.msk, 7), s(.derm, 3), s(.heme, 5), s(.immunology, 4), s(.endocrine, 7), s(.obstetrics, 3),
                    s(.gynaecology, 3), s(.multisystem, 8), s(.biostatistics, 4), s(.ethics, 3)],
        blueprintSource: "NBOME COMLEX-USA Master Blueprint (nbome.org): our system split of its domains",
        blueprintIsApproximate: true,
        sections: blocks(8, questions: 44, minutes: 60, name: "Section"), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "One day, two 4-hour sessions of hour-long sections (about 352 questions); check nbome.org for the current count.",
        passMark: 0.60, passNote: "Pass/fail; NBOME does not publish a percent-correct pass mark.",
        negativeMarking: nil, exemplars: .medqaStep1, accuracyStrictness: 0, formatConfirmed: true)

    /// COMLEX-USA Level 2-CE (NBOME Master Blueprint): as Level 1, our system
    /// split, with the clinical disciplines' management emphasis.
    static let comlex2 = TargetExam(
        id: "comlex2", name: "COMLEX-USA Level 2-CE", shortName: "COMLEX 2", region: .usa, family: .usmle,
        options: 5, stemWords: 90...220,
        leadIns: "most likely diagnosis, next best step, most appropriate management including osteopathic treatment",
        conventions: usUnits, recallShare: 0.05,
        blueprint: [s(.omm, 12), s(.cardio, 9), s(.resp, 8), s(.gi, 8), s(.renal, 5), s(.neuro, 7), s(.psychiatry, 8),
                    s(.msk, 7), s(.derm, 4), s(.heme, 4), s(.immunology, 2), s(.endocrine, 6), s(.obstetrics, 5),
                    s(.gynaecology, 5), s(.multisystem, 5), s(.emergency, 3), s(.biostatistics, 3), s(.ethics, 4)],
        blueprintSource: "NBOME COMLEX-USA Master Blueprint (nbome.org): our system split of its domains",
        blueprintIsApproximate: true,
        sections: blocks(8, questions: 44, minutes: 60, name: "Section"), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "One day of hour-long sections (about 352 questions); check nbome.org for the current count.",
        passMark: 0.62, passNote: "A three-digit score with a minimum pass set by NBOME. The percent here is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.5, formatConfirmed: true)

    // MARK: United Kingdom

    /// PLAB 1 (GMC, gmc-uk.org): 180 single-best-answer questions in 3 hours,
    /// set against the MLA content map. The GMC publishes the areas of
    /// clinical practice but NOT percentages: these weights are ours, leaning
    /// on acute care, common presentations and prescribing as the GMC's
    /// guidance does.
    static let plab1 = TargetExam(
        id: "plab1", name: "PLAB 1 (UKMLA)", shortName: "PLAB 1", region: .uk, family: .plab,
        options: 5, stemWords: 50...120,
        leadIns: "most likely diagnosis, most appropriate initial or immediate management, most appropriate investigation, what should be done next",
        conventions: ukUnits, recallShare: 0.1,
        blueprint: [s(.emergency, 9), s(.cardio, 7), s(.resp, 6), s(.gi, 6), s(.endocrine, 5), s(.renal, 4), s(.neuro, 5),
                    s(.psychiatry, 6, "Mental health"), s(.msk, 4), s(.heme, 3), s(.id, 4), s(.derm, 3), s(.ent, 3),
                    s(.ophthalmology, 3), s(.peds, 6, "Child health"), s(.obstetrics, 4), s(.gynaecology, 4),
                    s(.oncology, 3, "Cancer"), s(.surgery, 5), s(.geriatrics, 2), s(.palliative, 2), s(.sexualHealth, 2),
                    s(.pharmacology, 4, "Clinical pharmacology and prescribing"), s(.ethics, 3, "Professional knowledge and ethics"),
                    s(.community, 2, "Social and population health")],
        blueprintSource: "GMC MLA content map (gmc-uk.org): areas as published, weights ours",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "PLAB 1", questions: 180, minutes: 180)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "180 single-best-answer questions in 3 hours, as the GMC sets it.",
        passMark: 0.63, passNote: "Set for each sitting by standard setting; usually a little over 60%.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.3, formatConfirmed: true)

    /// MRCP(UK) Part 1 blueprint (mrcpuk.org), questions out of 200:
    /// cardiology 15, haematology and oncology 15, clinical pharmacology 16,
    /// clinical sciences 25, dermatology 8, endocrinology 15, gastroenterology
    /// 15, geriatrics 4, infectious disease 15, nephrology 15, neurology 15,
    /// ophthalmology 4, psychiatry 8, respiratory 15, rheumatology 15. The
    /// splits inside "haematology and oncology" and "clinical sciences" are ours.
    static let mrcp1 = TargetExam(
        id: "mrcp1", name: "MRCP(UK) Part 1", shortName: "MRCP 1", region: .uk, family: .mrcp,
        options: 5, stemWords: 80...200,
        leadIns: "most likely diagnosis, underlying mechanism, most likely explanation for these results, most appropriate investigation",
        conventions: ukUnits, recallShare: 0.15,
        blueprint: [s(.cardio, 15), s(.heme, 9), s(.oncology, 6), s(.pharmacology, 16, "Clinical pharmacology and toxicology"),
                    s(.immunology, 6), s(.genetics, 4), s(.biostatistics, 5), s(.biochemistry, 5, "Biochemistry and metabolism"),
                    s(.physiology, 5, "Physiology and cell biology"), s(.derm, 8), s(.endocrine, 15), s(.gi, 15), s(.geriatrics, 4),
                    s(.id, 15, "Infectious diseases and GU medicine"), s(.renal, 15, "Nephrology"), s(.neuro, 15), s(.ophthalmology, 4),
                    s(.psychiatry, 8), s(.resp, 15), s(.msk, 15, "Rheumatology")],
        blueprintSource: "MRCP(UK) Part 1 blueprint (mrcpuk.org): questions per specialty out of 200",
        blueprintIsApproximate: false,
        sections: [MockSectionSpec(title: "Paper 1", questions: 100, minutes: 180),
                   MockSectionSpec(title: "Paper 2", questions: 100, minutes: 180)],
        sitsBlockwise: false, sitsSeparately: true,
        paperNote: "Two papers of 100 best-of-five questions, 3 hours each, on one day. Sit one now and the other later.",
        passMark: 0.60, passNote: "Standard-set for each diet; reported as a scaled score. About 60% is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.2, formatConfirmed: true)

    /// MRCS Part A (Intercollegiate, intercollegiatemrcsexams.org.uk): Paper 1
    /// Applied Basic Sciences, Paper 2 Principles of Surgery-in-General. The
    /// colleges publish the syllabus and times, not weights: ours.
    static let mrcsA = TargetExam(
        id: "mrcsA", name: "MRCS Part A", shortName: "MRCS A", region: .uk, family: .mrcs,
        options: 5, stemWords: 30...110,
        leadIns: "which structure is most likely injured, the nerve or vessel at risk, the physiological change, the most appropriate perioperative step",
        conventions: ukUnits, recallShare: 0.3,
        blueprint: [s(.anatomy, 30, "Applied surgical anatomy"), s(.physiology, 15, "Applied physiology"),
                    s(.pathology, 15, "Applied pathology"), s(.anaesthesia, 10, "Perioperative care"),
                    s(.emergency, 8, "Trauma"), s(.oncology, 6, "Surgical oncology"), s(.multisystem, 6, "Critical care"),
                    s(.peds, 3, "Paediatric surgery"), s(.surgery, 4, "Surgical technique"), s(.ethics, 3, "Professional practice")],
        blueprintSource: "Intercollegiate MRCS Part A syllabus: areas as published, weights ours",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "Applied Basic Sciences", questions: 180, minutes: 180),
                   MockSectionSpec(title: "Principles of Surgery", questions: 120, minutes: 120)],
        sitsBlockwise: false, sitsSeparately: true,
        paperNote: "Applied Basic Sciences (3 hours) and Principles of Surgery-in-General (2 hours) on one day, at about a question a minute.",
        passMark: 0.70, passNote: "Standard-set each sitting; the colleges publish the mark with the results.",
        negativeMarking: nil, exemplars: .medmcqa, accuracyStrictness: 0.2, formatConfirmed: true)

    // MARK: Canada and Australia

    /// MCCQE Part I (Medical Council of Canada, mcc.ca blueprint): weighted
    /// by dimensions of care and physician activities, not disciplines; the
    /// discipline split here is OURS. 210 MCQs plus clinical decision-making
    /// cases (the cases are not mocked here).
    static let mccqe1 = TargetExam(
        id: "mccqe1", name: "MCCQE Part I", shortName: "MCCQE I", region: .canada, family: .general,
        options: 5, stemWords: 60...150,
        leadIns: "most likely diagnosis, most appropriate next step, most appropriate management, counselling and prevention",
        conventions: "SI units, Canadian drug names and current Canadian guidelines", recallShare: 0.05,
        blueprint: [s(.cardio, 4), s(.resp, 4), s(.gi, 4), s(.endocrine, 3), s(.renal, 3), s(.neuro, 3), s(.heme, 2), s(.id, 3),
                    s(.msk, 2), s(.derm, 1), s(.emergency, 3), s(.surgery, 12), s(.peds, 12), s(.obstetrics, 6), s(.gynaecology, 6),
                    s(.psychiatry, 12), s(.community, 10, "Population health"), s(.ethics, 8, "Ethical, legal and organisational")],
        blueprintSource: "MCC blueprint (mcc.ca): our discipline split",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "Multiple-choice", questions: 210, minutes: 240)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "One day: 210 multiple-choice questions, then clinical decision-making cases (not included here).",
        passMark: 0.60, passNote: "A scaled score with a pass score set by the MCC. The percent here is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.4, formatConfirmed: true)

    /// AMC CAT MCQ (Australian Medical Council, amc.org.au): 150 items (120
    /// scored) in 3.5 hours across adult health (medicine, surgery), women's
    /// health, child health, mental health and population health. The
    /// proportions are ours.
    static let amc = TargetExam(
        id: "amc", name: "AMC CAT MCQ", shortName: "AMC", region: .australia, family: .general,
        options: 5, stemWords: 60...150,
        leadIns: "most likely diagnosis, most appropriate next step, most appropriate management",
        conventions: "SI units, Australian drug names and current Australian guidelines (Therapeutic Guidelines, RACGP)", recallShare: 0.05,
        blueprint: [s(.cardio, 5), s(.resp, 4), s(.gi, 4), s(.endocrine, 4), s(.renal, 3), s(.neuro, 4), s(.heme, 2), s(.id, 3),
                    s(.msk, 2), s(.derm, 2), s(.emergency, 2), s(.surgery, 15, "Adult health: surgery"), s(.obstetrics, 7.5),
                    s(.gynaecology, 7.5), s(.peds, 12.5, "Child health"), s(.psychiatry, 12.5, "Mental health"),
                    s(.community, 5, "Population health"), s(.ethics, 5)],
        blueprintSource: "AMC MCQ examination specifications (amc.org.au): areas as published, proportions ours",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "CAT MCQ", questions: 150, minutes: 210)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "150 questions (120 scored) in 3.5 hours, computer-adaptive.",
        passMark: 0.60, passNote: "A scaled score (pass 250 on a 0-500 scale). The percent here is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.3, formatConfirmed: true)

    // MARK: India

    /// NEET-PG (NBEMS, natboard.edu.in information bulletin): 200 MCQs in
    /// 3.5 hours, four options, +4 / -1. The bulletin's subject distribution
    /// is "indicative"; ours, out of 200: anatomy 10, physiology 10,
    /// biochemistry 10, pathology 14, pharmacology 14, microbiology 13,
    /// forensic 6, PSM 16, medicine 25 (split by system), surgery 25, OBG 17,
    /// paediatrics 8, ENT 6, ophthalmology 6, orthopaedics 6, anaesthesia 3,
    /// radiology 3, dermatology 4, psychiatry 4.
    static let neetBlueprint: [BlueprintShare] = [
        s(.anatomy, 10), s(.physiology, 10), s(.biochemistry, 10), s(.pathology, 14), s(.pharmacology, 14),
        s(.microbiology, 13), s(.forensic, 6), s(.community, 16, "Social and preventive medicine"),
        s(.cardio, 4), s(.resp, 3), s(.gi, 3), s(.endocrine, 3), s(.renal, 3), s(.neuro, 3), s(.heme, 3), s(.id, 3),
        s(.surgery, 25), s(.obstetrics, 9), s(.gynaecology, 8), s(.peds, 8), s(.ent, 6), s(.ophthalmology, 6),
        s(.orthopaedics, 6), s(.anaesthesia, 3), s(.radiology, 3), s(.derm, 4), s(.psychiatry, 4)]

    static let neetpg = TargetExam(
        id: "neetpg", name: "NEET-PG", shortName: "NEET-PG", region: .india, family: .general,
        options: 4, stemWords: 8...60,
        leadIns: "direct one-line recall (\"drug of choice for...\", \"most common site of...\", \"all of the following are true EXCEPT\"), short clinical one-liners, investigation of choice",
        conventions: indiaUnits, recallShare: 0.6,
        blueprint: neetBlueprint,
        blueprintSource: "NBEMS NEET-PG information bulletin (natboard.edu.in): indicative subject distribution, approximate",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "NEET-PG", questions: 200, minutes: 210)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "200 four-option questions in 3.5 hours; +4 for right, -1 for wrong.",
        passMark: 0.50, passNote: "Qualifying is by percentile (50th for the general category), not a fixed percent.",
        negativeMarking: "-1 of +4 for a wrong answer", exemplars: .medmcqa, accuracyStrictness: 0.1, formatConfirmed: true)

    /// INI-CET (AIIMS New Delhi, aiimsexams.ac.in): 200 MCQs in 3 hours, four
    /// options, -1/3 for a wrong answer. AIIMS publishes no subject
    /// distribution: NEET-PG's is used, approximate.
    static let inicet = TargetExam(
        id: "inicet", name: "INI-CET", shortName: "INI-CET", region: .india, family: .general,
        options: 4, stemWords: 10...80,
        leadIns: "short clinical one-liners and direct recall, drug of choice, investigation of choice, next step",
        conventions: indiaUnits, recallShare: 0.5,
        blueprint: neetBlueprint,
        blueprintSource: "No published distribution: NEET-PG's, approximate",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "INI-CET", questions: 200, minutes: 180)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "200 four-option questions in 3 hours; a third of a mark off for a wrong answer.",
        passMark: 0.50, passNote: "Qualifying is by percentile (50th for the general category).",
        negativeMarking: "-1/3 for a wrong answer", exemplars: .medmcqa, accuracyStrictness: 0.1, formatConfirmed: true)

    /// FMGE (NBEMS information bulletin): 300 MCQs in two parts of 150, 150
    /// minutes each, four options, no negative marking, pass 150/300. Subject
    /// distribution out of 300 as the bulletin gives it (medicine split by
    /// system by us); it adds to 295, normalised.
    static let fmge = TargetExam(
        id: "fmge", name: "FMGE", shortName: "FMGE", region: .india, family: .general,
        options: 4, stemWords: 8...50,
        leadIns: "direct one-line recall, drug of choice, most common cause, investigation of choice",
        conventions: indiaUnits, recallShare: 0.6,
        blueprint: [s(.anatomy, 17), s(.physiology, 17), s(.biochemistry, 17), s(.pathology, 13), s(.microbiology, 13),
                    s(.pharmacology, 13), s(.forensic, 10), s(.community, 30, "Community medicine"),
                    s(.cardio, 5), s(.resp, 4), s(.gi, 4), s(.endocrine, 4), s(.renal, 3), s(.neuro, 4), s(.heme, 3), s(.id, 6),
                    s(.psychiatry, 5), s(.derm, 5), s(.surgery, 32), s(.orthopaedics, 5), s(.anaesthesia, 5), s(.radiology, 5),
                    s(.peds, 15), s(.ophthalmology, 15), s(.ent, 15), s(.obstetrics, 15), s(.gynaecology, 15)],
        blueprintSource: "NBEMS FMGE information bulletin (natboard.edu.in): subject-wise questions, approximate",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "Part A", questions: 150, minutes: 150),
                   MockSectionSpec(title: "Part B", questions: 150, minutes: 150)],
        sitsBlockwise: false, sitsSeparately: true,
        paperNote: "300 four-option questions in two parts of 150 minutes each, on one day. No negative marking.",
        passMark: 0.50, passNote: "150 out of 300 to pass.",
        negativeMarking: nil, exemplars: .medmcqa, accuracyStrictness: 0.1, formatConfirmed: true)

    // MARK: Saudi Arabia and the Gulf

    /// SMLE (Saudi Commission for Health Specialties, scfhs.org.sa, sat at
    /// Prometric): the SCFHS blueprint weights medicine, surgery, paediatrics
    /// and obstetrics & gynaecology, with basic sciences applied within them.
    /// The split and the paper here are approximate - check the current SCFHS
    /// candidate guide.
    static let smle = TargetExam(
        id: "smle", name: "SMLE (Saudi Medical Licensing Exam)", shortName: "SMLE", region: .gulf, family: .general,
        options: 4, stemWords: 30...100,
        leadIns: "most likely diagnosis, most appropriate next step, most appropriate management, best initial investigation",
        conventions: intlUnits, recallShare: 0.2,
        blueprint: [s(.cardio, 5), s(.resp, 4), s(.gi, 4), s(.endocrine, 4), s(.renal, 3), s(.neuro, 3), s(.heme, 2), s(.id, 3),
                    s(.psychiatry, 2), s(.surgery, 12), s(.orthopaedics, 3), s(.ent, 2), s(.ophthalmology, 2), s(.emergency, 5),
                    s(.peds, 20), s(.obstetrics, 10), s(.gynaecology, 10), s(.ethics, 5, "Ethics and professionalism")],
        blueprintSource: "SCFHS SMLE blueprint (scfhs.org.sa): disciplines as published, split approximate",
        blueprintIsApproximate: true,
        sections: blocks(4, questions: 75, minutes: 90, name: "Section"), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "About 300 four-option questions in timed sections at a Prometric centre; check the current SCFHS guide.",
        passMark: 0.60, passNote: "A scaled score with a pass mark set by SCFHS. About 60% is a rough guide.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.2, formatConfirmed: false)

    /// The Gulf regulators' general-practitioner licensing exams (Prometric):
    /// no public blueprint gives percentages; this is OUR general-practice
    /// weighting, the same for each.
    static let gulfBlueprint: [BlueprintShare] = [
        s(.cardio, 6), s(.resp, 5), s(.gi, 5), s(.endocrine, 5), s(.renal, 3), s(.neuro, 4), s(.heme, 2), s(.id, 5),
        s(.surgery, 12), s(.emergency, 8), s(.peds, 13), s(.obstetrics, 7), s(.gynaecology, 6), s(.psychiatry, 5),
        s(.derm, 3), s(.ent, 2), s(.ophthalmology, 2), s(.orthopaedics, 3), s(.ethics, 2), s(.community, 2)]

    private static func gulf(_ id: String, _ name: String, _ short: String, _ body: String) -> TargetExam {
        TargetExam(
            id: id, name: name, shortName: short, region: .gulf, family: .general,
            options: 4, stemWords: 30...100,
            leadIns: "most likely diagnosis, most appropriate next step, most appropriate management",
            conventions: intlUnits, recallShare: 0.2,
            blueprint: gulfBlueprint,
            blueprintSource: "\(body): no published percentages; our general-practice weighting",
            blueprintIsApproximate: true,
            sections: [MockSectionSpec(title: short, questions: 150, minutes: 180)], sitsBlockwise: false, sitsSeparately: false,
            paperNote: "A Prometric computer-based exam, typically 100-150 four-option questions in 2.5-3 hours depending on the licence category; check with \(body).",
            passMark: 0.60, passNote: "Commonly reported as 60%; set by \(body).",
            negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.2, formatConfirmed: false)
    }

    static let dha: TargetExam = gulf("dha", "DHA licensing exam (Dubai)", "DHA", "the Dubai Health Authority")
    static let doh: TargetExam = gulf("doh", "DOH licensing exam (Abu Dhabi, formerly HAAD)", "DOH", "the Department of Health Abu Dhabi")
    static let mohap: TargetExam = gulf("mohap", "MOHAP licensing exam (UAE)", "MOHAP", "the UAE Ministry of Health and Prevention")
    static let qchp: TargetExam = gulf("qchp", "QCHP / DHP licensing exam (Qatar)", "QCHP", "Qatar's Department of Healthcare Professions")
    static let omsb: TargetExam = gulf("omsb", "OMSB licensing exam (Oman)", "OMSB", "the Oman Medical Specialty Board")

    // MARK: Egypt

    /// The Egyptian Medical Licensing Exam for new graduates (announced by the
    /// Supreme Council of Universities / Ministry of Health): its full format
    /// and blueprint are not published in detail. This is a general clinical
    /// single-best-answer blueprint, four options, marked unconfirmed.
    /// (The Egyptian Fellowship's written exams are specialty by specialty
    /// with no public blueprint, so they are not listed.)
    static let emle = TargetExam(
        id: "emle", name: "Egyptian Medical Licensing Exam", shortName: "Egypt MLE", region: .egypt, family: .general,
        options: 4, stemWords: 20...90,
        leadIns: "most likely diagnosis, most appropriate next step, most appropriate management, direct recall",
        conventions: "SI units, international generic drug names, and current guidelines as taught in Egyptian faculties of medicine", recallShare: 0.3,
        blueprint: [s(.cardio, 6), s(.resp, 5), s(.gi, 5), s(.endocrine, 5), s(.renal, 4), s(.neuro, 4), s(.heme, 3), s(.id, 5),
                    s(.surgery, 14), s(.emergency, 5), s(.peds, 13), s(.obstetrics, 8), s(.gynaecology, 7), s(.psychiatry, 3),
                    s(.pharmacology, 5), s(.community, 5, "Community medicine"), s(.ethics, 3)],
        blueprintSource: "Not published in detail: a general clinical blueprint, ours",
        blueprintIsApproximate: true,
        sections: [MockSectionSpec(title: "Paper", questions: 100, minutes: 120)], sitsBlockwise: false, sitsSeparately: false,
        paperNote: "The format is not fully published: practise at about a question every 70 seconds and check the official announcements.",
        passMark: 0.60, passNote: "Not published; 60% is a placeholder.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.2, formatConfirmed: false)

    // MARK: International

    /// IFOM Clinical Science Examination (NBME, nbme.org): 160 items in four
    /// sections; content medicine 30-40%, surgery 15-20%, paediatrics
    /// 15-20%, obstetrics and gynaecology 10-15%, psychiatry 10-15% (our
    /// reading of NBME's outline; midpoints, medicine split by system).
    static let ifom = TargetExam(
        id: "ifom", name: "IFOM Clinical Science (NBME)", shortName: "IFOM", region: .international, family: .general,
        options: 5, stemWords: 90...200,
        leadIns: "most likely diagnosis, next best step in management, most appropriate pharmacotherapy",
        conventions: "SI units with conventional units alongside, and current international guidelines", recallShare: 0.05,
        blueprint: [s(.cardio, 6), s(.resp, 5), s(.gi, 5), s(.endocrine, 4), s(.renal, 4), s(.neuro, 4), s(.heme, 3), s(.id, 4),
                    s(.surgery, 17.5), s(.peds, 17.5), s(.obstetrics, 6.5), s(.gynaecology, 6), s(.psychiatry, 12.5)],
        blueprintSource: "NBME IFOM Clinical Science content outline (nbme.org): midpoints, approximate",
        blueprintIsApproximate: true,
        sections: blocks(4, questions: 40, minutes: 65, name: "Section"), sitsBlockwise: true, sitsSeparately: false,
        paperNote: "160 questions in four sections, about 4.5 hours in all.",
        passMark: 0.60, passNote: "Scaled scores; the pass standard is set by whoever uses the exam.",
        negativeMarking: nil, exemplars: .medqaStep23, accuracyStrictness: 0.4, formatConfirmed: true)
}

/// One thing an exam expects the student to know - "Asthma", "Brachial
/// plexus" - with the words that give it away when it turns up in the
/// student's own material.
///
/// Keywords are lowercase and singular. British spellings are enough: the
/// coverage engine folds "haemorrhage" and "hemorrhage", "tumour" and
/// "tumor" into the same word before it compares them.
struct SyllabusSubtopic: Identifiable, Hashable {
    let name: String
    let keywords: [String]
    var id: String { name }
}

/// A heading in an exam's blueprint - an area of clinical practice, an organ
/// system, a specialty - and the subtopics under it.
struct SyllabusArea: Identifiable, Hashable {
    let name: String
    let subtopics: [SyllabusSubtopic]
    var id: String { name }
}

/// What each exam covers, as a list of areas and subtopics to check the
/// library against.
///
/// These lists are CONDENSED from the public blueprints - the GMC's MLA
/// content map (PLAB), the USMLE content outline, the MRCP(UK) Part 1
/// blueprint and the MRCS Part A syllabus - and are approximate: the headings
/// follow the blueprints, the subtopics are a fair sample of what sits under
/// each rather than the full list, and the keywords are ours. They say where
/// the gaps probably are, not what the exam will ask.
///
/// Foundation only, so the coverage engine can be tested without the app.
enum Syllabus {

    /// The areas for one exam. General revision gets the broad organ-system
    /// map, which suits any medical exam.
    static func areas(for track: ExamTrack) -> [SyllabusArea] {
        switch track {
        case .plab: return plab
        case .usmle, .general: return usmle
        case .mrcp: return mrcp
        case .mrcs: return mrcs
        }
    }

    /// Which blueprint a track's list is condensed from, for the screen.
    static func blueprint(for track: ExamTrack) -> String {
        switch track {
        case .plab: return "the GMC's MLA content map"
        case .usmle: return "the USMLE content outline"
        case .general: return "the USMLE content outline's organ systems"
        case .mrcp: return "the MRCP(UK) Part 1 blueprint"
        case .mrcs: return "the MRCS Part A syllabus"
        }
    }

    /// A subtopic from a name and its keywords, comma-separated.
    private static func t(_ name: String, _ keywords: String) -> SyllabusSubtopic {
        SyllabusSubtopic(name: name,
                         keywords: keywords.split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                            .filter { !$0.isEmpty })
    }

    private static func area(_ name: String, _ subtopics: [SyllabusSubtopic]) -> SyllabusArea {
        SyllabusArea(name: name, subtopics: subtopics)
    }

    // MARK: - Clinical blocks shared by more than one exam

    static let cardiology: [SyllabusSubtopic] = [
        t("Ischaemic heart disease", "angina, myocardial infarction, acute coronary syndrome, stemi, nstemi, troponin, coronary artery, coronary"),
        t("Heart failure", "heart failure, ejection fraction, bnp, cardiomyopathy, pulmonary oedema, cardiac failure"),
        t("Arrhythmias", "arrhythmia, atrial fibrillation, atrial flutter, tachycardia, bradycardia, heart block, long qt, wolff parkinson white, svt, ventricular fibrillation"),
        t("Hypertension", "hypertension, blood pressure, antihypertensive, amlodipine, ramipril, ace inhibitor"),
        t("Valve disease", "aortic stenosis, aortic regurgitation, mitral stenosis, mitral regurgitation, murmur, valve replacement, heart valve"),
        t("Endocarditis and pericardial disease", "endocarditis, pericarditis, pericardial effusion, tamponade, myocarditis, duke criteria"),
        t("Vascular disease", "aortic dissection, aortic aneurysm, peripheral arterial disease, claudication, limb ischaemia, varicose vein"),
        t("Congenital heart disease", "ventricular septal defect, atrial septal defect, tetralogy of fallot, patent ductus arteriosus, coarctation, congenital heart"),
        t("Lipids and cardiovascular prevention", "cholesterol, statin, hyperlipidaemia, lipid, qrisk, cardiovascular risk"),
    ]

    static let respiratory: [SyllabusSubtopic] = [
        t("Asthma", "asthma, wheeze, inhaler, salbutamol, peak flow, bronchodilator"),
        t("COPD", "copd, chronic obstructive, emphysema, chronic bronchitis, spirometry"),
        t("Pneumonia", "pneumonia, curb 65, chest infection, lower respiratory tract infection, consolidation, legionella, mycoplasma"),
        t("Pulmonary embolism", "pulmonary embolism, wells score, d dimer, ctpa, thromboembolism"),
        t("Lung cancer", "lung cancer, bronchial carcinoma, small cell, non small cell, mesothelioma, pancoast"),
        t("Interstitial lung disease", "interstitial lung disease, pulmonary fibrosis, sarcoidosis, asbestosis, pneumoconiosis, extrinsic allergic alveolitis"),
        t("Pleural disease", "pleural effusion, pneumothorax, empyema, chest drain, pleural"),
        t("Tuberculosis", "tuberculosis, mycobacterium, rifampicin, isoniazid, latent tb"),
        t("Bronchiectasis and cystic fibrosis", "bronchiectasis, cystic fibrosis, cftr"),
        t("Respiratory failure and sleep", "respiratory failure, type 2 respiratory failure, non invasive ventilation, obstructive sleep apnoea, sleep apnoea, oxygen therapy"),
    ]

    static let gastro: [SyllabusSubtopic] = [
        t("Upper GI and peptic disease", "dyspepsia, peptic ulcer, helicobacter, reflux, gord, gerd, barrett, oesophagitis, proton pump inhibitor"),
        t("Inflammatory bowel disease", "crohn, ulcerative colitis, inflammatory bowel disease, ibd"),
        t("Liver disease", "cirrhosis, hepatitis, liver failure, ascites, varices, jaundice, alcoholic liver disease, fatty liver, nafld, hepatic encephalopathy"),
        t("Pancreas and biliary tree", "pancreatitis, gallstone, cholecystitis, cholangitis, biliary colic, obstructive jaundice"),
        t("GI cancers", "colorectal cancer, bowel cancer, oesophageal cancer, gastric cancer, pancreatic cancer, hepatocellular carcinoma, colonic polyp"),
        t("Coeliac disease and malabsorption", "coeliac, malabsorption, gluten, irritable bowel syndrome, ibs"),
        t("GI infection and diarrhoea", "diarrhoea, gastroenteritis, clostridium difficile, c difficile, food poisoning"),
        t("GI bleeding", "haematemesis, melaena, gi bleed, gastrointestinal bleeding, rockall, glasgow blatchford, rectal bleeding"),
    ]

    static let endocrine: [SyllabusSubtopic] = [
        t("Diabetes mellitus", "diabetes, insulin, metformin, hba1c, hyperglycaemia, diabetic ketoacidosis, dka, hypoglycaemia, sglt2"),
        t("Thyroid disease", "thyroid, hyperthyroidism, hypothyroidism, graves, hashimoto, levothyroxine, tsh, goitre, thyrotoxicosis"),
        t("Adrenal disease", "cushing, addison, adrenal, cortisol, phaeochromocytoma, conn syndrome, hyperaldosteronism"),
        t("Pituitary disease", "pituitary, prolactinoma, acromegaly, diabetes insipidus, hypopituitarism, prolactin, siadh"),
        t("Calcium and bone metabolism", "hypercalcaemia, hypocalcaemia, parathyroid, hyperparathyroidism, osteoporosis, vitamin d, osteomalacia, paget"),
        t("Obesity and metabolic syndrome", "obesity, metabolic syndrome, bmi, bariatric"),
        t("Reproductive endocrinology", "polycystic ovary, pcos, hypogonadism, klinefelter, turner syndrome, gynaecomastia"),
    ]

    static let renal: [SyllabusSubtopic] = [
        t("Acute kidney injury", "acute kidney injury, aki, oliguria, acute renal failure, nephrotoxic"),
        t("Chronic kidney disease", "chronic kidney disease, ckd, egfr, dialysis, renal transplant, haemodialysis"),
        t("Glomerular disease", "glomerulonephritis, nephrotic syndrome, nephritic syndrome, iga nephropathy, proteinuria, haematuria"),
        t("Electrolytes and acid-base", "hyperkalaemia, hypokalaemia, hyponatraemia, hypernatraemia, metabolic acidosis, metabolic alkalosis, anion gap"),
        t("Urinary tract infection", "urinary tract infection, uti, pyelonephritis, cystitis"),
        t("Urological cancer", "prostate cancer, bladder cancer, renal cell carcinoma, testicular cancer, psa"),
        t("Stones and obstruction", "renal colic, kidney stone, nephrolithiasis, hydronephrosis, urinary retention, benign prostatic hyperplasia, bph"),
        t("Scrotal and penile problems", "testicular torsion, epididymitis, epididymo orchitis, hydrocele, varicocele, erectile dysfunction"),
    ]

    static let neurology: [SyllabusSubtopic] = [
        t("Stroke and TIA", "stroke, transient ischaemic attack, tia, thrombolysis, thrombectomy, cerebral infarction, intracerebral haemorrhage"),
        t("Headache", "headache, migraine, cluster headache, subarachnoid haemorrhage, idiopathic intracranial hypertension, tension type headache"),
        t("Epilepsy and seizures", "epilepsy, seizure, status epilepticus, antiepileptic, sodium valproate, levetiracetam, lamotrigine"),
        t("Movement disorders", "parkinson, tremor, huntington, levodopa, dystonia, chorea"),
        t("Multiple sclerosis and demyelination", "multiple sclerosis, demyelination, demyelinating, optic neuritis, guillain barre"),
        t("Neuromuscular disease", "myasthenia gravis, motor neurone disease, peripheral neuropathy, muscular dystrophy, amyotrophic lateral sclerosis, neuropathy"),
        t("Dementia and delirium", "dementia, alzheimer, delirium, cognitive impairment, lewy body, frontotemporal"),
        t("CNS infection and tumours", "meningitis, encephalitis, brain tumour, glioma, glioblastoma, meningioma, brain abscess"),
        t("Spinal cord and nerve roots", "spinal cord compression, cauda equina, radiculopathy, myelopathy, syringomyelia"),
    ]

    static let rheumatology: [SyllabusSubtopic] = [
        t("Inflammatory arthritis", "rheumatoid arthritis, psoriatic arthritis, ankylosing spondylitis, reactive arthritis, spondyloarthritis, methotrexate"),
        t("Crystal arthritis", "gout, pseudogout, urate, allopurinol, chondrocalcinosis, colchicine"),
        t("Osteoarthritis", "osteoarthritis, joint replacement, hip replacement, knee replacement"),
        t("Connective tissue disease", "systemic lupus erythematosus, lupus, sle, scleroderma, systemic sclerosis, sjogren, dermatomyositis, polymyositis, antiphospholipid"),
        t("Vasculitis and polymyalgia", "vasculitis, giant cell arteritis, temporal arteritis, polymyalgia rheumatica, granulomatosis with polyangiitis, anca"),
        t("Back and neck pain", "back pain, sciatica, disc prolapse, mechanical back pain, neck pain"),
        t("Bone and joint infection", "septic arthritis, osteomyelitis, discitis"),
        t("Fractures and injuries", "fracture, dislocation, neck of femur, colles, scaphoid, compartment syndrome, sprain"),
    ]

    static let haematology: [SyllabusSubtopic] = [
        t("Anaemia", "anaemia, iron deficiency, b12 deficiency, folate deficiency, pernicious anaemia, haemolytic, haemolysis"),
        t("Haemoglobinopathies", "sickle cell, thalassaemia, haemoglobinopathy"),
        t("Leukaemia", "leukaemia, acute myeloid, acute lymphoblastic, chronic lymphocytic, chronic myeloid"),
        t("Lymphoma and myeloma", "lymphoma, hodgkin, non hodgkin, myeloma, paraprotein, bence jones"),
        t("Myeloproliferative and marrow disorders", "myeloproliferative, polycythaemia, essential thrombocythaemia, myelofibrosis, myelodysplastic, aplastic anaemia"),
        t("Bleeding disorders", "haemophilia, von willebrand, thrombocytopenia, itp, disseminated intravascular coagulation, dic, bleeding disorder"),
        t("Thrombosis and anticoagulation", "deep vein thrombosis, dvt, anticoagulant, anticoagulation, warfarin, heparin, apixaban, rivaroxaban, thrombophilia"),
        t("Transfusion", "transfusion, blood product, transfusion reaction, fresh frozen plasma, cryoprecipitate"),
        t("Neutropenia and the spleen", "neutropenia, neutropenic, splenomegaly, splenectomy, hyposplenism"),
    ]

    static let infection: [SyllabusSubtopic] = [
        t("Sepsis", "sepsis, septic shock, qsofa, sepsis six, blood culture, bacteraemia"),
        t("HIV", "hiv, antiretroviral, aids, cd4, pneumocystis"),
        t("Tropical and travel infection", "malaria, typhoid, dengue, schistosomiasis, returning traveller, travel"),
        t("Antimicrobial prescribing", "antibiotic, antimicrobial, penicillin, amoxicillin, co amoxiclav, vancomycin, gentamicin, antimicrobial resistance, mrsa, stewardship"),
        t("Viral infections", "influenza, covid, herpes simplex, varicella, shingles, epstein barr, glandular fever, cytomegalovirus, measles, mumps"),
        t("Healthcare-associated infection", "hospital acquired, healthcare associated, infection control, hand hygiene, isolation, clostridioides"),
        t("Fungal and parasitic infection", "candida, aspergillus, fungal, parasite, helminth, giardia, worm"),
        t("Vaccination", "vaccine, vaccination, immunisation"),
    ]

    static let childHealth: [SyllabusSubtopic] = [
        t("Neonates", "neonate, neonatal, newborn, neonatal jaundice, prematurity, preterm, apgar, respiratory distress syndrome"),
        t("Growth and development", "developmental milestone, milestone, growth chart, failure to thrive, faltering growth, puberty, developmental delay"),
        t("Childhood infections and fever", "bronchiolitis, croup, febrile convulsion, kawasaki, scarlet fever, hand foot and mouth, feverish child"),
        t("Safeguarding", "safeguarding, non accidental injury, child abuse, child protection, neglect"),
        t("Paediatric surgery", "intussusception, pyloric stenosis, hirschsprung, undescended testis, malrotation, intestinal atresia"),
        t("Congenital and neurodevelopmental conditions", "down syndrome, cerebral palsy, cleft lip, congenital, autism, adhd"),
        t("Feeding and nutrition", "breastfeeding, infant feeding, cows milk protein allergy, rickets, weaning"),
        t("Childhood chronic illness", "childhood asthma, type 1 diabetes, epilepsy in children, juvenile idiopathic arthritis, nephrotic syndrome in children"),
    ]

    static let obstetrics: [SyllabusSubtopic] = [
        t("Antenatal care", "antenatal, booking visit, pregnancy, gestation, folic acid, antenatal screening"),
        t("Early pregnancy problems", "ectopic pregnancy, miscarriage, hyperemesis gravidarum, molar pregnancy"),
        t("Complications of pregnancy", "pre eclampsia, eclampsia, gestational diabetes, placenta praevia, placental abruption, obstetric cholestasis"),
        t("Labour and delivery", "labour, caesarean, induction of labour, shoulder dystocia, cardiotocography, ctg, instrumental delivery"),
        t("Postnatal care", "postnatal, postpartum, puerperal, postpartum haemorrhage, postnatal depression"),
    ]

    static let gynaecology: [SyllabusSubtopic] = [
        t("Menstrual disorders", "menorrhagia, heavy menstrual bleeding, amenorrhoea, dysmenorrhoea, endometriosis, fibroid"),
        t("Gynaecological cancer", "cervical cancer, ovarian cancer, endometrial cancer, cervical screening, smear test, ca 125"),
        t("Contraception and fertility", "contraception, contraceptive, infertility, ivf, intrauterine device, combined pill"),
        t("Menopause and pelvic floor", "menopause, hormone replacement therapy, hrt, uterovaginal prolapse, prolapse, urinary incontinence"),
        t("Breast disease", "breast cancer, breast lump, mammogram, fibroadenoma, brca, mastitis"),
    ]

    static let mentalHealth: [SyllabusSubtopic] = [
        t("Depression and anxiety", "depression, anxiety, generalised anxiety disorder, panic disorder, ssri, antidepressant, sertraline"),
        t("Psychosis and schizophrenia", "psychosis, schizophrenia, antipsychotic, hallucination, delusion, clozapine"),
        t("Bipolar disorder", "bipolar, mania, hypomania, lithium"),
        t("Self-harm and suicide", "self harm, suicide, suicidal, overdose, risk assessment"),
        t("Substance misuse", "alcohol dependence, alcohol withdrawal, delirium tremens, opioid dependence, substance misuse, wernicke, drug misuse"),
        t("Eating disorders", "anorexia nervosa, bulimia, eating disorder, refeeding"),
        t("Personality, OCD and trauma", "personality disorder, obsessive compulsive, ocd, ptsd, post traumatic stress"),
        t("Mental health law and capacity", "mental health act, mental capacity, capacity, sectioning, deprivation of liberty"),
    ]

    static let dermatology: [SyllabusSubtopic] = [
        t("Eczema and dermatitis", "eczema, dermatitis, emollient, atopic"),
        t("Psoriasis", "psoriasis, plaque psoriasis, guttate"),
        t("Skin cancer", "melanoma, basal cell carcinoma, squamous cell carcinoma, actinic keratosis, naevus, mole"),
        t("Skin infections and infestations", "cellulitis, impetigo, tinea, scabies, erysipelas, molluscum"),
        t("Acne and rosacea", "acne, rosacea, isotretinoin"),
        t("Urticaria and drug eruptions", "urticaria, angioedema, stevens johnson, toxic epidermal necrolysis, drug eruption"),
        t("Blistering disease", "pemphigus, pemphigoid, dermatitis herpetiformis, blister"),
        t("Skin signs of systemic disease", "erythema nodosum, pyoderma gangrenosum, acanthosis nigricans, vitiligo, erythema multiforme"),
    ]

    static let ent: [SyllabusSubtopic] = [
        t("Ear disease and hearing", "otitis media, otitis externa, hearing loss, tinnitus, cholesteatoma, glue ear"),
        t("Vertigo and balance", "vertigo, bppv, benign paroxysmal positional vertigo, meniere, vestibular neuritis, labyrinthitis"),
        t("Nose and sinuses", "epistaxis, sinusitis, rhinitis, nasal polyp"),
        t("Throat and airway", "tonsillitis, pharyngitis, quinsy, peritonsillar abscess, stridor, epiglottitis"),
        t("Head and neck cancer and neck lumps", "head and neck cancer, laryngeal cancer, neck lump, hoarseness, oral cancer, parotid, salivary gland"),
    ]

    static let ophthalmology: [SyllabusSubtopic] = [
        t("Red eye", "red eye, conjunctivitis, uveitis, iritis, keratitis, scleritis, episcleritis"),
        t("Glaucoma", "glaucoma, intraocular pressure, angle closure"),
        t("Sudden visual loss", "visual loss, retinal detachment, central retinal artery occlusion, retinal vein occlusion, vitreous haemorrhage, amaurosis fugax"),
        t("Retinopathy and macular disease", "diabetic retinopathy, retinopathy, macular degeneration, macular oedema"),
        t("Cataract", "cataract"),
        t("Neuro-ophthalmology", "papilloedema, optic neuritis, visual field defect, hemianopia, diplopia, horner, third nerve palsy"),
        t("Eye injury", "eye injury, corneal abrasion, foreign body in the eye, chemical eye injury, hyphaema"),
    ]

    static let oncology: [SyllabusSubtopic] = [
        t("Suspected cancer and referral", "two week wait, urgent suspected cancer, cancer referral, red flag, unexplained weight loss"),
        t("Oncological emergencies", "neutropenic sepsis, metastatic spinal cord compression, superior vena cava obstruction, tumour lysis, hypercalcaemia of malignancy"),
        t("Chemotherapy, radiotherapy and immunotherapy", "chemotherapy, radiotherapy, immunotherapy, cytotoxic, targeted therapy, checkpoint inhibitor"),
        t("Cancer screening", "cancer screening, bowel screening, breast screening, cervical screening"),
        t("Tumour biology and staging", "tumour marker, oncogene, tumour suppressor, metastasis, staging, tnm, carcinogenesis"),
        t("Breast cancer", "breast cancer, tamoxifen, aromatase inhibitor, her2, brca"),
    ]

    static let palliative: [SyllabusSubtopic] = [
        t("Symptom control", "palliative, symptom control, breathlessness, nausea and vomiting, terminal agitation"),
        t("Pain and opioids", "analgesic ladder, morphine, opioid, breakthrough pain, syringe driver, oxycodone"),
        t("Care in the last days of life", "end of life, last days of life, dying, anticipatory medicine, terminal care"),
        t("Advance care planning", "advance care planning, dnacpr, dnar, advance decision, lasting power of attorney"),
        t("Breaking bad news and bereavement", "breaking bad news, bereavement, grief"),
        t("After death", "death certificate, coroner, verification of death, cremation"),
    ]

    static let perioperative: [SyllabusSubtopic] = [
        t("Preoperative assessment", "preoperative, pre operative assessment, asa grade, fasting, fitness for surgery"),
        t("Anaesthesia", "anaesthesia, anaesthetic, general anaesthesia, local anaesthetic, regional anaesthesia, intubation, airway management, malignant hyperthermia"),
        t("Postoperative complications", "postoperative, post operative complication, wound infection, anastomotic leak, atelectasis, ileus, wound dehiscence"),
        t("Fluids and electrolytes", "iv fluid, intravenous fluid, maintenance fluid, fluid resuscitation, crystalloid, fluid balance"),
        t("VTE prophylaxis", "vte prophylaxis, thromboprophylaxis, low molecular weight heparin, compression stocking, venous thromboembolism"),
        t("Perioperative drugs", "perioperative, bridging anticoagulation, steroid cover, stopping anticoagulant"),
        t("Postoperative pain", "patient controlled analgesia, epidural, postoperative pain, nerve block"),
        t("Nutrition in surgery", "enteral nutrition, parenteral nutrition, tpn, nasogastric feeding, malnutrition"),
    ]

    static let olderAdults: [SyllabusSubtopic] = [
        t("Falls", "falls, faller, postural hypotension, gait, fall prevention"),
        t("Frailty and geriatric assessment", "frailty, frail, comprehensive geriatric assessment, older adult, elderly, geriatric"),
        t("Delirium and dementia", "delirium, dementia, acute confusion, cognitive impairment"),
        t("Polypharmacy", "polypharmacy, deprescribing, stopp start, anticholinergic burden"),
        t("Continence and pressure care", "incontinence, pressure ulcer, pressure sore"),
        t("Osteoporosis and fragility fracture", "osteoporosis, fragility fracture, bisphosphonate, dexa"),
        t("Discharge and social care", "discharge planning, care home, social care, occupational therapy, rehabilitation"),
    ]

    static let pharmacology: [SyllabusSubtopic] = [
        t("Safe prescribing", "prescribing, prescription, drug chart, bnf, medication error"),
        t("Adverse drug reactions", "adverse drug reaction, side effect, yellow card, drug allergy"),
        t("Drug interactions", "drug interaction, cytochrome p450, enzyme inducer, enzyme inhibitor"),
        t("Pharmacokinetics", "pharmacokinetic, half life, clearance, volume of distribution, bioavailability, first pass"),
        t("Pharmacodynamics", "pharmacodynamic, receptor, agonist, antagonist, dose response, therapeutic index"),
        t("Prescribing in special groups", "prescribing in pregnancy, renal impairment, hepatic impairment, breastfeeding, elderly prescribing, teratogen"),
        t("High-risk drugs", "warfarin, insulin, digoxin, lithium, methotrexate, gentamicin, amiodarone, opioid"),
        t("Therapeutic drug monitoring and toxicity", "therapeutic drug monitoring, drug level, toxicity, overdose, antidote, poisoning"),
    ]

    static let immunology: [SyllabusSubtopic] = [
        t("Allergy and anaphylaxis", "anaphylaxis, allergy, allergic, adrenaline auto injector, food allergy, ige"),
        t("Hypersensitivity", "hypersensitivity, hypersensitivity reaction, type iv hypersensitivity, immune complex"),
        t("Immunodeficiency", "immunodeficiency, hypogammaglobulinaemia, complement deficiency, recurrent infection, severe combined immunodeficiency"),
        t("Autoimmunity", "autoimmune, autoantibody, antinuclear antibody, anca, autoimmunity"),
        t("Transplant immunology", "transplant, graft rejection, rejection, graft versus host, immunosuppression, tacrolimus, ciclosporin"),
        t("The immune system", "antibody, immunoglobulin, t cell, b cell, cytokine, complement, innate immunity, adaptive immunity, mhc"),
    ]

    static let genetics: [SyllabusSubtopic] = [
        t("Patterns of inheritance", "autosomal dominant, autosomal recessive, x linked, inheritance, pedigree, mitochondrial inheritance"),
        t("Chromosomal disorders", "down syndrome, trisomy, turner syndrome, klinefelter, chromosomal, karyotype"),
        t("Genetic testing and counselling", "genetic testing, genetic counselling, genomic, genome sequencing, carrier testing"),
        t("Cancer genetics", "brca, lynch syndrome, familial adenomatous polyposis, hereditary cancer"),
        t("Pharmacogenomics", "pharmacogenomic, pharmacogenetic, tpmt, hla b"),
        t("Single-gene disorders", "cystic fibrosis, huntington, sickle cell, haemophilia, marfan, duchenne, fragile x"),
    ]

    static let sexualHealth: [SyllabusSubtopic] = [
        t("Sexually transmitted infections", "chlamydia, gonorrhoea, syphilis, sexually transmitted, genital herpes, genital wart, trichomonas"),
        t("HIV prevention", "hiv, prep, pre exposure prophylaxis, post exposure prophylaxis"),
        t("Contraception", "contraception, emergency contraception, contraceptive"),
        t("Vaginal discharge", "vaginal discharge, bacterial vaginosis, thrush, vulvovaginal candidiasis"),
        t("Pelvic inflammatory disease", "pelvic inflammatory disease, pid"),
        t("Sexual history and partner notification", "sexual history, partner notification, contact tracing, gillick, fraser"),
    ]

    static let epidemiology: [SyllabusSubtopic] = [
        t("Study design", "cohort study, case control, randomised controlled trial, cross sectional, systematic review, meta analysis"),
        t("Diagnostic test performance", "sensitivity, specificity, positive predictive value, negative predictive value, likelihood ratio"),
        t("Measures of risk", "relative risk, odds ratio, absolute risk, number needed to treat, nnt, attributable risk"),
        t("Statistical tests and inference", "p value, confidence interval, t test, chi squared, standard deviation, statistical significance, type 1 error"),
        t("Bias and confounding", "bias, confounding, selection bias, lead time bias, blinding"),
        t("Incidence, prevalence and screening", "incidence, prevalence, screening programme, wilson and jungner, epidemiology"),
    ]

    static let ethics: [SyllabusSubtopic] = [
        t("Consent", "consent, informed consent"),
        t("Confidentiality", "confidentiality, disclosure, data protection"),
        t("Capacity and decision making", "capacity, best interest, mental capacity act, advance directive, surrogate"),
        t("End-of-life ethics", "withdrawing treatment, euthanasia, assisted dying, dnacpr"),
        t("Patient safety and quality improvement", "patient safety, clinical governance, audit, quality improvement, significant event, never event, root cause analysis, medical error"),
        t("Professionalism and communication", "good medical practice, gmc, duty of candour, whistleblowing, professionalism, breaking bad news, interpreter"),
    ]

    // MARK: - PLAB (UK MLA content map)

    static let plab: [SyllabusArea] = [
        area("Acute and emergency", [
            t("Cardiac arrest and resuscitation", "cardiac arrest, resuscitation, cpr, advanced life support, defibrillation"),
            t("Shock", "shock, hypovolaemic, septic shock, cardiogenic shock, fluid resuscitation"),
            t("Anaphylaxis", "anaphylaxis, adrenaline, angioedema"),
            t("Poisoning and overdose", "poisoning, overdose, paracetamol overdose, toxicology, naloxone, activated charcoal"),
            t("Acute chest pain and breathlessness", "acute chest pain, chest pain, breathlessness, acute dyspnoea"),
            t("Reduced consciousness and collapse", "reduced consciousness, glasgow coma scale, gcs, coma, collapse, syncope"),
            t("The deteriorating patient", "news2, early warning score, abcde, deteriorating patient, sepsis"),
            t("Major trauma and head injury", "major trauma, head injury, atls, burns, primary survey"),
        ]),
        area("Cancer", oncology),
        area("Cardiovascular", cardiology),
        area("Child health", childHealth),
        area("Clinical haematology", haematology),
        area("Clinical imaging", [
            t("Chest X-ray", "chest x ray, cxr, chest radiograph"),
            t("CT and MRI", "ct scan, computed tomography, mri, magnetic resonance"),
            t("Ultrasound and echocardiography", "ultrasound, echocardiogram, echocardiography, fast scan, doppler"),
            t("Radiation safety and contrast", "ionising radiation, radiation dose, contrast, contrast nephropathy, irmer"),
            t("Choosing the right imaging", "imaging, radiology, investigation of choice, radiograph"),
            t("Nuclear medicine", "pet scan, nuclear medicine, bone scan, v q scan"),
        ]),
        area("Dermatology", dermatology),
        area("Ear, nose and throat", ent),
        area("Endocrine and metabolic", endocrine),
        area("Gastrointestinal including liver", gastro),
        area("General practice and primary care", [
            t("Chronic disease management", "chronic disease, long term condition, annual review, multimorbidity, qof"),
            t("Health promotion", "health promotion, smoking cessation, lifestyle advice, brief intervention, physical activity"),
            t("Common presentations", "sore throat, cough, tiredness, fatigue, rash, dizziness"),
            t("Prescribing in primary care", "repeat prescription, medication review, polypharmacy"),
            t("Referral and safety netting", "referral, safety netting, two week wait"),
            t("Consultation skills", "consultation, ideas concerns expectations, shared decision making"),
        ]),
        area("Infection", infection),
        area("Mental health", mentalHealth),
        area("Musculoskeletal", rheumatology),
        area("Neurosciences", neurology),
        area("Obstetrics and gynaecology", obstetrics + gynaecology),
        area("Ophthalmology", ophthalmology),
        area("Palliative and end of life care", palliative),
        area("Perioperative medicine and anaesthesia", perioperative),
        area("Renal and urology", renal),
        area("Respiratory", respiratory),
        area("Sexual health", sexualHealth),
        area("Surgery", [
            t("Acute abdomen", "acute abdomen, appendicitis, bowel obstruction, perforation, peritonitis, diverticulitis, volvulus"),
            t("Hernia", "hernia, inguinal hernia, femoral hernia, umbilical hernia"),
            t("Vascular surgery", "abdominal aortic aneurysm, aaa, acute limb ischaemia, carotid endarterectomy, varicose vein, leg ulcer"),
            t("Anorectal conditions", "haemorrhoid, anal fissure, fistula in ano, perianal abscess, pilonidal"),
            t("Breast surgery", "breast lump, breast abscess, fibroadenoma, mastectomy"),
            t("Trauma and orthopaedics", "fracture, trauma, dislocation, neck of femur, compartment syndrome"),
            t("Surgical consent and safety", "consent, who checklist, surgical safety, marking"),
        ]),
        area("Clinical biochemistry", [
            t("Liver function tests", "liver function test, alt, alkaline phosphatase, bilirubin, albumin, lft"),
            t("Renal function and electrolytes", "urea, creatinine, electrolyte, potassium, sodium"),
            t("Blood gases and acid-base", "arterial blood gas, acidosis, alkalosis, anion gap, bicarbonate, lactate"),
            t("Cardiac and other markers", "troponin, bnp, creatine kinase, amylase, lipase, crp"),
            t("Glucose and lipids", "glucose, hba1c, cholesterol, triglyceride, lipid profile"),
            t("Calcium, phosphate and bone", "calcium, phosphate, magnesium, pth, parathyroid hormone"),
            t("Therapeutic drug levels", "therapeutic drug monitoring, drug level, digoxin level, lithium level, gentamicin level"),
        ]),
        area("Clinical pharmacology and therapeutics", pharmacology),
        area("Medicine of older adults", olderAdults),
        area("Allergy and immunology", immunology),
        area("Genetics and genomics", genetics),
        area("Laboratory haematology", [
            t("Full blood count", "full blood count, haemoglobin, mcv, white cell count, platelet count"),
            t("Blood film", "blood film, target cell, schistocyte, spherocyte, reticulocyte"),
            t("Coagulation tests", "prothrombin time, inr, aptt, fibrinogen, d dimer"),
            t("Haematinics", "ferritin, transferrin, b12, folate, iron studies"),
            t("Blood groups and cross-matching", "blood group, cross match, abo, rhesus, coombs"),
        ]),
        area("Social and population health", [
            t("Epidemiology", "incidence, prevalence, epidemiology, relative risk, odds ratio, cohort study, case control"),
            t("Screening", "screening, wilson and jungner, sensitivity, specificity, positive predictive value"),
            t("Health inequalities", "health inequality, inequalities, deprivation, social determinant"),
            t("Public health and prevention", "public health, notifiable disease, outbreak, primary prevention, secondary prevention"),
            t("Evidence-based medicine", "evidence based, randomised controlled trial, systematic review, meta analysis, confidence interval, number needed to treat"),
        ]),
        area("Professional knowledge and ethics", ethics),
    ]

    // MARK: - USMLE Step 1 / Step 2 CK (systems)

    static let usmle: [SyllabusArea] = [
        area("General principles", [
            t("Biochemistry and molecular biology", "dna, rna, enzyme, glycolysis, krebs cycle, gluconeogenesis, metabolism, lysosomal storage, glycogen storage"),
            t("Genetics", "mutation, chromosome, inheritance, autosomal dominant, autosomal recessive, x linked, gene"),
            t("Cell biology and histology", "cell cycle, organelle, collagen, cytoskeleton, histology, epithelium"),
            t("Microbiology principles", "bacteria, gram positive, gram negative, virus, virulence factor, exotoxin, endotoxin"),
            t("Pathology: cell injury and inflammation", "necrosis, apoptosis, inflammation, cell injury, amyloid, wound healing"),
            t("Neoplasia", "neoplasia, oncogene, tumour suppressor, carcinogen, metastasis"),
            t("Pharmacology principles", "pharmacokinetic, pharmacodynamic, half life, agonist, antagonist, autonomic drug"),
            t("Nutrition and vitamins", "vitamin, malnutrition, kwashiorkor, marasmus, scurvy, beriberi"),
        ]),
        area("Immune system", immunology),
        area("Blood and lymphoreticular system", haematology),
        area("Behavioral health", mentalHealth + [
            t("Sleep disorders", "insomnia, narcolepsy, sleep disorder, sleep"),
            t("Neurodevelopmental disorders", "adhd, autism, tourette, intellectual disability"),
        ]),
        area("Nervous system and special senses", neurology + [
            t("Neuroanatomy and neurophysiology", "brainstem, cranial nerve, neurotransmitter, cerebellum, basal ganglia, internal capsule"),
            t("Eye", "glaucoma, cataract, retinopathy, uveitis, visual field, macular degeneration"),
            t("Ear", "hearing loss, vertigo, otitis media, tinnitus, meniere"),
        ]),
        area("Skin and subcutaneous tissue", dermatology),
        area("Musculoskeletal system", rheumatology + [
            t("Musculoskeletal anatomy", "brachial plexus, rotator cuff, muscle, carpal tunnel, lumbosacral plexus"),
        ]),
        area("Cardiovascular system", cardiology + [
            t("Cardiac physiology", "cardiac output, preload, afterload, cardiac action potential, cardiac cycle, pressure volume loop"),
        ]),
        area("Respiratory system", respiratory + [
            t("Respiratory physiology", "ventilation perfusion, compliance, oxygen dissociation curve, dead space, lung volume, surfactant"),
        ]),
        area("Gastrointestinal system", gastro + [
            t("GI physiology", "gastrin, secretin, cholecystokinin, bile acid, gastric acid secretion"),
        ]),
        area("Renal and urinary system", renal + [
            t("Renal physiology", "nephron, glomerular filtration, renin angiotensin, diuretic, loop of henle, collecting duct"),
        ]),
        area("Pregnancy, childbirth and the puerperium", obstetrics),
        area("Female reproductive system and breast", gynaecology),
        area("Male reproductive system", [
            t("Prostate", "benign prostatic hyperplasia, bph, prostate cancer, prostatitis, psa"),
            t("Testis and scrotum", "testicular cancer, testicular torsion, varicocele, hydrocele, cryptorchidism"),
            t("Sexual function and hypogonadism", "erectile dysfunction, hypogonadism, testosterone, infertility"),
            t("Male reproductive anatomy and physiology", "spermatogenesis, sertoli, leydig, male reproductive"),
            t("Penile and urethral disease", "hypospadias, phimosis, peyronie, urethritis"),
        ]),
        area("Endocrine system", endocrine),
        area("Multisystem processes and disorders", [
            t("Temperature regulation", "hypothermia, heat stroke, fever, malignant hyperthermia"),
            t("Multisystem disease", "sarcoidosis, amyloidosis, sepsis, multi organ failure"),
            t("Fluid and electrolyte balance", "dehydration, fluid balance, hyponatraemia, hyperkalaemia"),
            t("Poisoning and environmental injury", "poisoning, carbon monoxide, overdose, envenomation, burns, drowning"),
            t("Nutrition", "malnutrition, obesity, vitamin deficiency, refeeding"),
        ]),
        area("Biostatistics and epidemiology", epidemiology + [
            t("Prevention and population health", "primary prevention, secondary prevention, tertiary prevention, vaccination, outbreak"),
        ]),
        area("Social sciences, ethics and communication", ethics + [
            t("Health care systems", "medicare, medicaid, health insurance, hospice"),
        ]),
    ]

    // MARK: - MRCP(UK) Part 1 (specialties)

    static let mrcp: [SyllabusArea] = [
        area("Cardiology", cardiology),
        area("Clinical pharmacology", pharmacology),
        area("Clinical sciences", [
            t("Cell and molecular biology", "cell cycle, dna, rna, apoptosis, signal transduction, pcr"),
            t("Biochemistry and metabolism", "enzyme, metabolism, lipid metabolism, porphyria, inborn error"),
            t("Genetics", "inheritance, autosomal dominant, autosomal recessive, x linked, chromosome, trinucleotide repeat"),
            t("Immunology", "antibody, t cell, b cell, complement, cytokine, hypersensitivity, immunodeficiency"),
            t("Statistics and epidemiology", "sensitivity, specificity, p value, confidence interval, relative risk, number needed to treat, study design"),
            t("Physiology", "physiology, cardiac output, renal physiology, respiratory physiology, action potential"),
            t("Anatomy", "anatomy, cranial nerve, brachial plexus, dermatome"),
        ]),
        area("Dermatology", dermatology),
        area("Endocrinology", endocrine),
        area("Gastroenterology", gastro),
        area("Geriatric medicine", olderAdults),
        area("Haematology", haematology),
        area("Infectious diseases", infection + [
            t("Sexually transmitted infections", "chlamydia, gonorrhoea, syphilis, sexually transmitted, genital herpes"),
        ]),
        area("Nephrology", renal),
        area("Neurology", neurology),
        area("Oncology", oncology + [
            t("Palliative care", "palliative, end of life, syringe driver, symptom control"),
        ]),
        area("Ophthalmology", ophthalmology),
        area("Psychiatry", mentalHealth),
        area("Respiratory medicine", respiratory),
        area("Rheumatology", rheumatology),
    ]

    // MARK: - MRCS Part A

    static let mrcs: [SyllabusArea] = [
        area("Applied surgical anatomy", [
            t("Thorax", "mediastinum, thoracic, intercostal, diaphragm, phrenic nerve, pleura, heart anatomy"),
            t("Abdomen", "peritoneum, inguinal canal, abdominal wall, coeliac trunk, superior mesenteric, portal vein, retroperitoneum"),
            t("Pelvis and perineum", "pelvis, perineum, pudendal, ureter, rectum, pelvic floor"),
            t("Upper limb", "brachial plexus, median nerve, ulnar nerve, radial nerve, axillary nerve, rotator cuff, carpal tunnel, cubital fossa"),
            t("Lower limb", "femoral triangle, sciatic nerve, common peroneal, common fibular, popliteal fossa, femoral nerve, tibial nerve"),
            t("Head and neck", "cranial nerve, parotid, carotid sheath, triangles of the neck, larynx, thyroid gland, recurrent laryngeal"),
            t("Neuroanatomy", "brainstem, spinal cord, circle of willis, cerebellum, internal capsule, dural venous sinus"),
            t("Spine and back", "vertebra, vertebral column, spinal nerve, intervertebral disc"),
        ]),
        area("Applied physiology", [
            t("Cardiovascular physiology", "cardiac output, preload, afterload, starling, blood pressure regulation, baroreceptor"),
            t("Respiratory physiology", "ventilation perfusion, compliance, oxygen dissociation curve, dead space, lung volume"),
            t("Renal physiology and fluids", "glomerular filtration, renin angiotensin, loop of henle, antidiuretic hormone, fluid compartment"),
            t("Gastrointestinal physiology", "gastrin, secretin, cholecystokinin, bile, gastric emptying"),
            t("Metabolic response to surgery", "stress response, metabolic response to injury, catabolism, cortisol response"),
            t("Acid-base", "acid base, acidosis, alkalosis, henderson hasselbalch, bicarbonate"),
            t("Haemostasis", "haemostasis, coagulation cascade, platelet, fibrinolysis, clotting factor"),
            t("Thermoregulation and endocrine physiology", "thermoregulation, hypothermia, thyroid hormone, adrenal, insulin"),
        ]),
        area("Applied pathology", [
            t("Inflammation and healing", "inflammation, wound healing, granulation tissue, scar, keloid, repair"),
            t("Cell injury and necrosis", "necrosis, apoptosis, cell injury, gangrene, infarction"),
            t("Neoplasia", "neoplasia, carcinogenesis, metastasis, tumour, dysplasia, metaplasia, benign, malignant"),
            t("Thrombosis, embolism and infarction", "thrombosis, embolism, virchow, fat embolism, infarct"),
            t("Atherosclerosis and vascular pathology", "atherosclerosis, atheroma, aneurysm, arteritis"),
            t("Surgical microbiology", "surgical site infection, mrsa, sterilisation, asepsis, antibiotic prophylaxis, necrotising fasciitis"),
            t("Immunology and transplant", "transplant, rejection, immunosuppression, hypersensitivity"),
        ]),
        area("Perioperative care", perioperative + [
            t("Blood transfusion in surgery", "blood transfusion, transfusion reaction, massive transfusion, cell salvage"),
        ]),
        area("Trauma", [
            t("ATLS and the primary survey", "atls, primary survey, abcde, trauma, secondary survey"),
            t("Head injury", "head injury, extradural haematoma, subdural haematoma, glasgow coma scale, raised intracranial pressure"),
            t("Chest trauma", "haemothorax, tension pneumothorax, flail chest, cardiac tamponade, chest trauma"),
            t("Abdominal and pelvic trauma", "splenic injury, liver laceration, fast scan, pelvic fracture, abdominal trauma"),
            t("Burns", "burn, burns, parkland formula, escharotomy"),
            t("Spinal injury", "spinal injury, cervical spine, spinal shock, neurogenic shock"),
            t("Musculoskeletal trauma", "fracture, compartment syndrome, open fracture, dislocation"),
            t("Haemorrhagic shock", "haemorrhagic shock, hypovolaemic shock, major haemorrhage, tranexamic acid"),
        ]),
        area("Surgical care of the paediatric patient", [
            t("Pyloric stenosis and intussusception", "pyloric stenosis, intussusception"),
            t("Congenital anomalies", "congenital diaphragmatic hernia, tracheo oesophageal fistula, hirschsprung, malrotation, gastroschisis, exomphalos"),
            t("Groin and scrotum in children", "undescended testis, inguinal hernia in children, hydrocele, testicular torsion"),
            t("Paediatric fluids and physiology", "paediatric fluid, child weight, paediatric physiology"),
            t("Consent and safeguarding in children", "gillick, parental consent, safeguarding, non accidental injury"),
        ]),
        area("Surgical oncology", [
            t("Principles of cancer surgery", "resection margin, lymphadenectomy, curative surgery, palliative surgery, multidisciplinary team"),
            t("Staging and grading", "staging, tnm, grading, sentinel node"),
            t("Screening", "screening, bowel screening, breast screening"),
            t("Adjuvant and neoadjuvant therapy", "adjuvant, neoadjuvant, chemotherapy, radiotherapy"),
            t("Common surgical cancers", "colorectal cancer, breast cancer, oesophageal cancer, gastric cancer, pancreatic cancer, melanoma"),
        ]),
        area("Critical care", [
            t("Sepsis and multi-organ failure", "sepsis, septic shock, multi organ failure, sofa"),
            t("Respiratory support", "mechanical ventilation, ards, acute respiratory distress, tracheostomy"),
            t("Cardiovascular support", "inotrope, vasopressor, noradrenaline, arterial line, central line"),
            t("Renal support", "renal replacement therapy, haemofiltration, acute kidney injury"),
            t("Monitoring", "central venous pressure, arterial blood gas, lactate, cardiac output monitoring"),
        ]),
        area("Surgical technique and technology", [
            t("Sutures and wound closure", "suture, wound closure, stapler, knot, skin closure"),
            t("Diathermy and energy devices", "diathermy, electrosurgery, harmonic scalpel"),
            t("Laparoscopic surgery", "laparoscopy, laparoscopic, pneumoperitoneum, minimally invasive"),
            t("Tourniquets, drains and dressings", "tourniquet, surgical drain, dressing"),
            t("Surgical safety", "who checklist, surgical safety, sterile field, swab count"),
        ]),
        area("Professional practice and ethics", ethics),
    ]
}

/// How well the library covers one subtopic.
enum CoverageStatus: String, Codable, CaseIterable {
    /// Plenty of material, some of it practice, and not answered badly.
    case covered
    /// Something is there, but not much, only reading, or answered poorly.
    case thin
    /// Nothing in the library mentions it.
    case notCovered

    var label: String {
        switch self {
        case .covered: return "Covered"
        case .thin: return "Thin"
        case .notCovered: return "Not covered"
        }
    }
}

/// What the engine found for one subtopic.
struct SubtopicCoverage: Identifiable, Hashable {
    let area: String
    let subtopic: SyllabusSubtopic
    /// Items that mention it: questions, cards, stations, pages.
    let evidence: Int
    /// Of those, the ones that test the student rather than being read.
    let practice: Int
    /// Answers given to the matching questions, and how many were right.
    let answered: Int
    let correct: Int
    /// A few of the matching items, shortened, for the AI check to read.
    let samples: [String]
    let status: CoverageStatus

    /// Stable across launches and exams: the area and the subtopic's name.
    var id: String { CoverageEngine.key(area: area, subtopic: subtopic.name) }

    var accuracy: Double? { answered > 0 ? Double(correct) / Double(answered) : nil }
}

/// One area of the blueprint with its subtopics assessed.
struct AreaCoverage: Identifiable, Hashable {
    let area: SyllabusArea
    let subtopics: [SubtopicCoverage]
    var id: String { area.name }

    func count(_ status: CoverageStatus) -> Int { subtopics.filter { $0.status == status }.count }
}

/// Which parts of an exam's blueprint the student's library actually covers.
///
/// Plain keyword matching over everything in the library - set names and
/// subjects, question stems, card fronts, case text, OSCE steps, textbook
/// pages, transcripts and the kept lectures' page text - counted per
/// subtopic, plus how the student did on the matching questions.
///
/// Deliberately simple and explainable: "12 items mention it, 3 of them
/// questions, 58% right" is something a student can check, and a keyword that
/// misfires shows up as an obviously wrong count rather than a mystery.
///
/// Pure Foundation, so it can be tested with a hand-made library.
enum CoverageEngine {

    /// At least this many items, and this many of them practice, to count as
    /// covered.
    static let coveredEvidence = 5
    static let coveredPractice = 3
    /// Answered at least this many times at below this accuracy is thin,
    /// however much material there is.
    static let weakAnswers = 5
    static let weakAccuracy = 0.6

    static func key(area: String, subtopic: String) -> String { area + "/" + subtopic }

    /// One piece of the library, reduced to its words.
    struct Item {
        /// Canonical words, each also without a trailing "s".
        let words: Set<String>
        /// The canonical words in order, space-padded, for phrase matching.
        let phraseText: String
        let isPractice: Bool
        /// The question this is, when it is one, for the answer history.
        let questionId: UUID?
        /// A short version, to show the AI check what the item is.
        let preview: String
    }

    // MARK: - The whole assessment

    static func assess(items: [Item], history: [UUID: [Bool]], areas: [SyllabusArea]) -> [AreaCoverage] {
        areas.map { area in
            AreaCoverage(area: area, subtopics: area.subtopics.map { sub in
                assess(sub, in: area.name, items: items, history: history)
            })
        }
    }

    static func assess(_ sub: SyllabusSubtopic, in area: String,
                       items: [Item], history: [UUID: [Bool]]) -> SubtopicCoverage {
        let keys = sub.keywords.map(Keyword.init)
        var evidence = 0, practice = 0, answered = 0, correct = 0
        var samples: [String] = []
        for item in items where keys.contains(where: { $0.matches(item) }) {
            evidence += 1
            if item.isPractice { practice += 1 }
            if let id = item.questionId, let past = history[id] {
                answered += past.count
                correct += past.filter { $0 }.count
            }
            // practice first in the samples: a question says more about what
            // is being studied than a page that mentions it in passing
            if samples.count < 5 || (item.isPractice && samples.count < 8) {
                samples.append(item.preview)
            }
        }
        return SubtopicCoverage(area: area, subtopic: sub, evidence: evidence, practice: practice,
                                answered: answered, correct: correct, samples: samples,
                                status: status(evidence: evidence, practice: practice,
                                               answered: answered, correct: correct))
    }

    /// The rule, on its own so it can be tested and explained.
    static func status(evidence: Int, practice: Int, answered: Int, correct: Int) -> CoverageStatus {
        guard evidence > 0 else { return .notCovered }
        if answered >= weakAnswers, Double(correct) / Double(answered) < weakAccuracy { return .thin }
        if evidence >= coveredEvidence, practice >= coveredPractice { return .covered }
        return .thin
    }

    // MARK: - The library as items

    static func item(_ text: String, practice: Bool, question: UUID? = nil) -> Item {
        let tokens = canonicalWords(text)
        var words = Set<String>()
        for w in tokens {
            words.insert(w)
            if w.count > 3, w.hasSuffix("s") { words.insert(fold(String(w.dropLast()))) }
        }
        let preview = text.split(whereSeparator: { $0.isNewline || $0 == " " })
            .joined(separator: " ")
        return Item(words: words,
                    phraseText: " " + tokens.joined(separator: " ") + " ",
                    isPractice: practice,
                    questionId: question,
                    preview: String(preview.prefix(180)))
    }

    // MARK: - Words

    /// A keyword, split into canonical words once.
    struct Keyword {
        let words: [String]
        let phrase: String

        init(_ text: String) {
            words = CoverageEngine.canonicalWords(text)
            phrase = words.joined(separator: " ")
        }

        func matches(_ item: Item) -> Bool {
            guard !words.isEmpty, words.allSatisfy({ item.words.contains($0) }) else { return false }
            if words.count == 1 { return true }
            // every word is there; now check they are there together, in order
            return item.phraseText.contains(" " + phrase + " ")
                || item.phraseText.contains(" " + phrase + "s ")
        }
    }

    /// Lowercase words with British and American spellings folded together:
    /// "haemorrhage" and "hemorrhage", "oesophagus" and "esophagus", "tumour"
    /// and "tumor", "centre" and "center", "immunisation" and "immunization"
    /// all come out the same. Short words are left alone, so "toe" stays "toe".
    static func canonicalWords(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map(fold)
    }

    static func fold(_ word: String) -> String {
        guard word.count >= 6 else { return word }
        var w = word.replacingOccurrences(of: "ae", with: "e")
            .replacingOccurrences(of: "oe", with: "e")
            .replacingOccurrences(of: "isation", with: "ization")
        if w.hasSuffix("our") { w = String(w.dropLast(2)) + "r" }
        if w.hasSuffix("ours") { w = String(w.dropLast(3)) + "rs" }
        if w.hasSuffix("tre") { w = String(w.dropLast(3)) + "ter" }
        if w.hasSuffix("tres") { w = String(w.dropLast(4)) + "ters" }
        return w
    }
}

/// One area of the plan the app studies to: a blueprint line with its
/// syllabus subtopics, the primary exam's share, and the weight it gets once
/// a second exam is counted in.
struct BlueprintArea: Identifiable, Hashable {
    let domain: ExamDomain
    let title: String
    /// Percent of the primary exam (0 for an area only the second exam has).
    let percent: Double
    /// Percent of the combined plan: 70% primary, 30% second exam.
    let weight: Double
    let syllabus: SyllabusArea
    var id: String { domain.rawValue }
}

/// Where the student stands on one blueprint area.
struct BlueprintStanding: Identifiable, Hashable {
    let area: BlueprintArea
    /// 0-1: covered subtopics count 1, thin ones a half.
    let coverage: Double
    let answered: Int
    let correct: Int
    /// 0-1: the expected share right on this area's questions on the day -
    /// the student's own answers, pulled towards a prior set by coverage
    /// while there are few of them.
    let readiness: Double
    /// Weight x weakness: how much studying this area now is worth.
    let priority: Double
    var id: String { area.id }
}

/// An exam's blueprint turned into the coverage map, the readiness estimate,
/// what to study next, and the share of a generated set each area gets.
///
/// Pure Foundation over CoverageEngine, so all of it is tested on Linux.
enum ExamBlueprint {

    /// How much a second exam counts in the combined plan.
    static let secondaryShare = 0.3

    // MARK: - Subtopics per domain

    /// The syllabus subtopics each domain is matched with: the coverage
    /// engine's shared blocks, the exam-specific areas already written for
    /// PLAB, USMLE and MRCS, and a few basic-science blocks of our own.
    static func subtopics(_ domain: ExamDomain) -> [SyllabusSubtopic] {
        switch domain {
        case .anatomy: return area(Syllabus.mrcs, "Applied surgical anatomy")
        case .physiology: return area(Syllabus.mrcs, "Applied physiology")
        case .biochemistry: return area(Syllabus.plab, "Clinical biochemistry") + generalPrinciples([0, 7])
        case .pathology: return area(Syllabus.mrcs, "Applied pathology")
        case .pharmacology: return Syllabus.pharmacology
        case .microbiology: return microbiology
        case .immunology: return Syllabus.immunology
        case .genetics: return Syllabus.genetics
        case .multisystem: return area(Syllabus.usmle, "Multisystem processes and disorders")
        case .biostatistics: return Syllabus.epidemiology
        case .ethics: return Syllabus.ethics
        case .forensic: return forensic
        case .community: return area(Syllabus.plab, "Social and population health")
        case .cardio: return Syllabus.cardiology
        case .resp: return Syllabus.respiratory
        case .gi: return Syllabus.gastro
        case .endocrine: return Syllabus.endocrine
        case .renal: return Syllabus.renal
        case .neuro: return Syllabus.neurology
        case .msk: return Syllabus.rheumatology
        case .heme: return Syllabus.haematology
        case .id: return Syllabus.infection
        case .derm: return Syllabus.dermatology
        case .psychiatry: return Syllabus.mentalHealth
        case .peds: return Syllabus.childHealth
        case .obstetrics: return Syllabus.obstetrics
        case .gynaecology: return Syllabus.gynaecology
        case .ent: return Syllabus.ent
        case .ophthalmology: return Syllabus.ophthalmology
        case .oncology: return Syllabus.oncology
        case .surgery: return area(Syllabus.plab, "Surgery")
        case .orthopaedics: return orthopaedics
        case .anaesthesia: return Syllabus.perioperative
        case .radiology: return area(Syllabus.plab, "Clinical imaging")
        case .emergency: return area(Syllabus.plab, "Acute and emergency")
        case .geriatrics: return Syllabus.olderAdults
        case .palliative: return Syllabus.palliative
        case .sexualHealth: return Syllabus.sexualHealth
        case .omm: return omm
        }
    }

    private static func area(_ list: [SyllabusArea], _ name: String) -> [SyllabusSubtopic] {
        list.first { $0.name == name }?.subtopics ?? []
    }

    /// Some of USMLE's "General principles" subtopics, by position.
    private static func generalPrinciples(_ picks: [Int]) -> [SyllabusSubtopic] {
        let all: [SyllabusSubtopic] = area(Syllabus.usmle, "General principles")
        return picks.compactMap { all.indices.contains($0) ? all[$0] : nil }
    }

    private static func t(_ name: String, _ keywords: String) -> SyllabusSubtopic {
        SyllabusSubtopic(name: name, keywords: keywords.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty })
    }

    static let microbiology: [SyllabusSubtopic] = [
        t("Bacteriology", "gram positive, gram negative, staphylococcus, streptococcus, clostridium, mycobacterium, bacterial toxin, exotoxin, endotoxin"),
        t("Virology", "virus, viral, dna virus, rna virus, herpes, influenza, retrovirus, hepatitis virus"),
        t("Mycology", "fungus, fungal, candida, aspergillus, cryptococcus, dermatophyte"),
        t("Parasitology", "parasite, protozoa, helminth, malaria, plasmodium, giardia, entamoeba, tapeworm"),
        t("Sterilisation and laboratory diagnosis", "sterilisation, disinfection, culture medium, gram stain, pcr, serology"),
    ]

    static let forensic: [SyllabusSubtopic] = [
        t("Thanatology", "rigor mortis, livor mortis, post mortem, postmortem, autopsy, time since death"),
        t("Injuries and wounds", "abrasion, contusion, laceration, incised wound, firearm, gunshot"),
        t("Toxicology", "poisoning, toxicology, organophosphate, arsenic, snake bite, antidote"),
        t("Asphyxia", "hanging, strangulation, drowning, asphyxia"),
        t("Medical law", "medicolegal, dying declaration, inquest, consent, negligence, ipc"),
    ]

    static let orthopaedics: [SyllabusSubtopic] = [
        t("Fractures", "fracture, colles, scaphoid, supracondylar, neck of femur, open fracture"),
        t("Dislocations and nerve injuries", "dislocation, shoulder dislocation, hip dislocation, nerve injury, wrist drop, foot drop"),
        t("Bone infection and tumours", "osteomyelitis, osteosarcoma, ewing, giant cell tumour, bone tumour"),
        t("Paediatric orthopaedics", "developmental dysplasia, perthes, slipped capital femoral epiphysis, clubfoot"),
        t("Spine and joints", "prolapsed disc, spondylolisthesis, osteoarthritis, compartment syndrome"),
    ]

    static let omm: [SyllabusSubtopic] = [
        t("Somatic dysfunction and diagnosis", "somatic dysfunction, tart, tissue texture, restriction, asymmetry"),
        t("Techniques", "counterstrain, muscle energy, hvla, high velocity, myofascial release, osteopathic manipulative"),
        t("Viscerosomatic and Chapman reflexes", "viscerosomatic, chapman point, somatovisceral"),
        t("Spinal and rib mechanics", "fryette, rib dysfunction, sacral torsion, vertebral motion"),
    ]

    // MARK: - The plan

    /// The areas to study to, the primary exam's first by share, then any
    /// the second exam adds. Each area appears once, however many blueprint
    /// lines share its domain.
    static func plan(primary: TargetExam, secondary: TargetExam? = nil) -> [BlueprintArea] {
        let second: TargetExam? = (secondary?.id == primary.id) ? nil : secondary
        let own: Double = second == nil ? 1 : 1 - secondaryShare
        var out: [BlueprintArea] = []
        var seen = Set<ExamDomain>()
        // names are how the coverage map matches areas, so none repeats
        var titles = Set<String>()
        func add(_ domain: ExamDomain, _ label: String, percent: Double, weight: Double) {
            let title: String = titles.insert(label).inserted ? label : domain.title
            titles.insert(title)
            out.append(BlueprintArea(domain: domain, title: title, percent: percent, weight: weight,
                                     syllabus: SyllabusArea(name: title, subtopics: subtopics(domain))))
        }
        for row in primary.shares where seen.insert(row.domain).inserted {
            let p: Double = primary.percent(row.domain)
            let extra: Double = second.map { $0.percent(row.domain) * secondaryShare } ?? 0
            add(row.domain, row.title, percent: p, weight: p * own + extra)
        }
        if let second {
            for row in second.shares where seen.insert(row.domain).inserted {
                add(row.domain, row.title, percent: 0, weight: second.percent(row.domain) * secondaryShare)
            }
        }
        return out
    }

    /// The coverage map's areas for the plan.
    static func syllabus(_ plan: [BlueprintArea]) -> [SyllabusArea] {
        plan.map(\.syllabus)
    }

    // MARK: - Standing, readiness, priority

    /// A prior for an area's share right, from how well the library covers
    /// it: 35% with nothing, 65% when all of it is covered.
    static func prior(coverage: Double) -> Double { 0.35 + 0.3 * min(1, max(0, coverage)) }

    /// How many answers the prior is worth.
    static let priorAnswers = 8.0

    static func coverage(_ area: AreaCoverage) -> Double {
        guard !area.subtopics.isEmpty else { return 0 }
        let points: Double = area.subtopics.reduce(0) { sum, s in
            sum + (s.status == .covered ? 1 : s.status == .thin ? 0.5 : 0)
        }
        return points / Double(area.subtopics.count)
    }

    /// Each plan area's standing, from the coverage engine's assessment of
    /// the same areas (matched by name).
    static func standings(plan: [BlueprintArea], assessed: [AreaCoverage]) -> [BlueprintStanding] {
        var byName: [String: AreaCoverage] = [:]
        for a in assessed { byName[a.area.name] = a }
        return plan.map { area in
            let found: AreaCoverage? = byName[area.title]
            let cov: Double = found.map(coverage) ?? 0
            let answered: Int = found?.subtopics.reduce(0) { $0 + $1.answered } ?? 0
            let correct: Int = found?.subtopics.reduce(0) { $0 + $1.correct } ?? 0
            let ready: Double = (Double(correct) + prior(coverage: cov) * priorAnswers) / (Double(answered) + priorAnswers)
            let weakness: Double = 1 - (0.5 * cov + 0.5 * ready)
            return BlueprintStanding(area: area, coverage: cov, answered: answered, correct: correct,
                                     readiness: ready, priority: area.weight * weakness)
        }
    }

    /// The expected share right on the primary exam: each area's readiness
    /// weighted by its share.
    static func predictedScore(_ standings: [BlueprintStanding]) -> Double {
        let total: Double = standings.reduce(0) { $0 + $1.area.percent }
        guard total > 0 else { return 0 }
        return standings.reduce(0) { $0 + $1.readiness * $1.area.percent } / total
    }

    /// Blueprint coverage: the primary exam's shares, weighted by coverage.
    static func weightedCoverage(_ standings: [BlueprintStanding]) -> Double {
        let total: Double = standings.reduce(0) { $0 + $1.area.percent }
        guard total > 0 else { return 0 }
        return standings.reduce(0) { $0 + $1.coverage * $1.area.percent } / total
    }

    /// What to study next: the areas worth most now, first.
    static func studyNext(_ standings: [BlueprintStanding], limit: Int = 3) -> [BlueprintStanding] {
        let ranked: [BlueprintStanding] = standings.sorted {
            $0.priority != $1.priority ? $0.priority > $1.priority : $0.area.title < $1.area.title
        }
        return Array(ranked.prefix(max(0, limit)))
    }

    // MARK: - A generated set's topics

    /// How `count` questions divide across the plan: by weight, largest
    /// remainder, heaviest first; areas that get none are left out.
    static func quotas(count: Int, plan: [BlueprintArea]) -> [(area: BlueprintArea, questions: Int)] {
        guard count > 0 else { return [] }
        let total: Double = plan.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return [] }
        let exact: [Double] = plan.map { Double(count) * $0.weight / total }
        var given: [Int] = exact.map { Int($0.rounded(.down)) }
        var left: Int = count - given.reduce(0, +)
        let order: [Int] = plan.indices.sorted {
            let a: Double = exact[$0] - Double(given[$0])
            let b: Double = exact[$1] - Double(given[$1])
            return a != b ? a > b : plan[$0].weight > plan[$1].weight
        }
        var k = 0
        while left > 0 && !order.isEmpty {
            given[order[k % order.count]] += 1
            left -= 1
            k += 1
        }
        let rows: [(area: BlueprintArea, questions: Int)] = plan.indices.compactMap {
            given[$0] > 0 ? (area: plan[$0], questions: given[$0]) : nil
        }
        return rows.sorted { $0.questions != $1.questions ? $0.questions > $1.questions : $0.area.weight > $1.area.weight }
    }

    // MARK: - What a piece of text is about

    private static let keywordIndex: [(ExamDomain, [CoverageEngine.Keyword])] = ExamDomain.allCases.map { d -> (ExamDomain, [CoverageEngine.Keyword]) in
        let words: [String] = subtopics(d).flatMap { $0.keywords }
        return (d, words.map { CoverageEngine.Keyword($0) })
    }

    /// The domain a question, card or topic line is most about, among
    /// `within` when given; nil when no keyword matches.
    static func domain(of text: String, within: Set<ExamDomain>? = nil) -> ExamDomain? {
        let item: CoverageEngine.Item = CoverageEngine.item(text, practice: true)
        guard !item.words.isEmpty else { return nil }
        var best: ExamDomain? = nil
        var bestScore = 0
        for (d, keys) in keywordIndex {
            if let within, !within.contains(d) { continue }
            var score = 0
            for k in keys where k.matches(item) { score += 1 }
            if score > bestScore {
                best = d
                bestScore = score
            }
        }
        return best
    }
}

/// Symptom-first blocks: "Chest pain block", "Breathless block", "Groin lump
/// block" - questions from every deck that share a presenting complaint,
/// mixed so the student has to tell the lookalikes apart the way the exam
/// asks (ACS from PE, dissection and pericarditis).
///
/// Interleaving helps most when the items are easy to confuse, and in
/// diagnosis that means one presentation with several causes. Training by
/// presentation has improved final diagnoses in multi-centre studies.
///
/// Tagging is by keyword on the question stem, no model: each presentation
/// has the phrases a stem uses for it, matched on word boundaries, and a
/// phrase with a negation just before it ("denies chest pain", "no
/// shortness of breath") does not count. The lookalikes listed with each
/// are the textbook differential, shown on screen, not used for tagging.
///
/// Foundation only.
enum SymptomBlocks {

    struct Presentation: Hashable, Identifiable {
        var id: String
        /// "Chest pain".
        var name: String
        var symbol: String
        /// Phrases a stem uses for it, lower case.
        var phrases: [String]
        /// The causes the block makes you tell apart.
        var lookalikes: [String]

        var blockTitle: String { "\(name) block" }
    }

    /// The presentations, in the order they are listed.
    static let all: [Presentation] = [
        Presentation(id: "chest-pain", name: "Chest pain", symbol: "heart.text.square",
                     phrases: ["chest pain", "chest tightness", "tight chest", "chest discomfort",
                               "retrosternal pain", "central chest", "pleuritic pain", "pleuritic chest",
                               "crushing chest", "pain in the chest", "pain in his chest",
                               "pain in her chest"],
                     lookalikes: ["Acute coronary syndrome", "Pulmonary embolism", "Aortic dissection",
                                  "Pericarditis", "Pneumothorax", "Pneumonia",
                                  "Oesophageal rupture", "Gastro-oesophageal reflux",
                                  "Musculoskeletal pain"]),
        Presentation(id: "breathless", name: "Breathless", symbol: "lungs",
                     phrases: ["short of breath", "shortness of breath", "breathless", "breathlessness",
                               "dyspnoea", "dyspnea", "difficulty breathing", "orthopnoea", "orthopnea",
                               "paroxysmal nocturnal dyspnoea", "paroxysmal nocturnal dyspnea",
                               "exertional dyspnoea", "exertional dyspnea"],
                     lookalikes: ["Asthma", "COPD exacerbation", "Heart failure", "Pulmonary embolism",
                                  "Pneumonia", "Pneumothorax", "Pleural effusion",
                                  "Interstitial lung disease", "Anaemia", "Anaphylaxis"]),
        Presentation(id: "groin-lump", name: "Groin lump", symbol: "circle.dashed",
                     phrases: ["groin lump", "groin swelling", "groin mass", "lump in the groin",
                               "lump in his groin", "lump in her groin", "lump in their groin",
                               "swelling in the groin", "swelling in his groin", "swelling in her groin",
                               "inguinal swelling", "inguinal lump", "inguinal mass", "inguinal bulge",
                               "groin bulge"],
                     lookalikes: ["Indirect inguinal hernia", "Direct inguinal hernia", "Femoral hernia",
                                  "Saphena varix", "Inguinal lymphadenopathy", "Femoral artery aneurysm",
                                  "Undescended or ectopic testis", "Psoas abscess",
                                  "Hydrocele of the cord", "Lipoma"]),
        Presentation(id: "abdominal-pain", name: "Abdominal pain", symbol: "stethoscope",
                     phrases: ["abdominal pain", "epigastric pain", "right upper quadrant pain",
                               "right iliac fossa pain", "left iliac fossa pain", "periumbilical pain",
                               "loin to groin", "flank pain", "lower abdominal pain", "abdominal cramps",
                               "pain in the abdomen", "tummy pain"],
                     lookalikes: ["Appendicitis", "Acute cholecystitis", "Biliary colic", "Acute pancreatitis",
                                  "Diverticulitis", "Bowel obstruction", "Perforated peptic ulcer",
                                  "Ruptured ectopic pregnancy", "Renal colic",
                                  "Ruptured abdominal aortic aneurysm", "Mesenteric ischaemia"]),
        Presentation(id: "headache", name: "Headache", symbol: "brain.head.profile",
                     phrases: ["headache", "headaches", "thunderclap", "head pain"],
                     lookalikes: ["Subarachnoid haemorrhage", "Migraine", "Tension-type headache",
                                  "Cluster headache", "Meningitis", "Giant cell arteritis",
                                  "Idiopathic intracranial hypertension", "Subdural haematoma",
                                  "Medication-overuse headache", "Space-occupying lesion"]),
        Presentation(id: "collapse", name: "Collapse", symbol: "figure.fall",
                     phrases: ["collapsed", "syncope", "syncopal", "fainted", "fainting",
                               "blackout", "blacked out", "loss of consciousness", "passed out",
                               "transient loss of consciousness"],
                     lookalikes: ["Vasovagal syncope", "Orthostatic hypotension", "Arrhythmia",
                                  "Aortic stenosis", "Hypertrophic cardiomyopathy", "Seizure",
                                  "Hypoglycaemia", "Pulmonary embolism", "Situational syncope"]),
        Presentation(id: "jaundice", name: "Jaundice", symbol: "drop.halffull",
                     phrases: ["jaundice", "jaundiced", "yellow sclera", "yellowing of the skin",
                               "yellowing of his", "yellowing of her", "icteric", "scleral icterus"],
                     lookalikes: ["Choledocholithiasis", "Pancreatic cancer", "Ascending cholangitis",
                                  "Viral hepatitis", "Alcohol-related liver disease", "Gilbert syndrome",
                                  "Haemolysis", "Primary biliary cholangitis",
                                  "Primary sclerosing cholangitis", "Drug-induced liver injury"]),
        Presentation(id: "back-pain", name: "Back pain", symbol: "figure.walk",
                     phrases: ["back pain", "low back pain", "lower back pain", "backache", "pain in his back",
                               "pain in her back"],
                     lookalikes: ["Mechanical back pain", "Cauda equina syndrome", "Spinal metastases",
                                  "Ankylosing spondylitis", "Discitis or epidural abscess",
                                  "Osteoporotic vertebral fracture", "Prolapsed disc with sciatica",
                                  "Abdominal aortic aneurysm"]),
        Presentation(id: "confusion", name: "Confusion", symbol: "questionmark.bubble",
                     phrases: ["confusion", "confused", "delirium", "delirious", "disorientated",
                               "disoriented", "acutely confused"],
                     lookalikes: ["Delirium from infection", "Hypoglycaemia", "Hyponatraemia",
                                  "Hypercalcaemia", "Wernicke encephalopathy", "Stroke",
                                  "Subdural haematoma", "Drug toxicity", "Dementia"]),
        Presentation(id: "palpitations", name: "Palpitations", symbol: "waveform.path.ecg",
                     phrases: ["palpitations", "palpitation", "racing heart", "heart racing",
                               "fluttering in", "pounding heart"],
                     lookalikes: ["Atrial fibrillation", "Supraventricular tachycardia",
                                  "Ventricular tachycardia", "Ectopic beats", "Thyrotoxicosis",
                                  "Wolff-Parkinson-White syndrome", "Anxiety", "Anaemia"]),
        Presentation(id: "gi-bleed", name: "GI bleeding", symbol: "drop.fill",
                     phrases: ["rectal bleeding", "bleeding per rectum", "blood in his stool",
                               "blood in her stool", "blood in the stool", "blood in stool",
                               "bright red blood", "melaena", "melena", "haematochezia", "hematochezia",
                               "haematemesis", "hematemesis", "vomiting blood", "coffee-ground",
                               "coffee ground"],
                     lookalikes: ["Peptic ulcer bleed", "Oesophageal varices", "Mallory-Weiss tear",
                                  "Haemorrhoids", "Anal fissure", "Colorectal cancer",
                                  "Diverticular bleed", "Inflammatory bowel disease", "Angiodysplasia"]),
        Presentation(id: "swollen-leg", name: "Swollen leg", symbol: "figure.stand",
                     phrases: ["swollen calf", "calf swelling", "swollen leg", "leg swelling",
                               "swelling of the leg", "swelling of his leg", "swelling of her leg",
                               "swollen left leg", "swollen right leg", "unilateral leg swelling"],
                     lookalikes: ["Deep vein thrombosis", "Cellulitis", "Ruptured Baker's cyst",
                                  "Heart failure", "Lymphoedema", "Venous insufficiency",
                                  "Compartment syndrome"]),
        Presentation(id: "hot-joint", name: "Hot swollen joint", symbol: "figure.flexibility",
                     phrases: ["swollen joint", "hot joint", "hot, swollen", "hot swollen", "swollen knee",
                               "swollen ankle", "painful swollen", "monoarthritis", "acute arthritis"],
                     lookalikes: ["Septic arthritis", "Gout", "Pseudogout", "Reactive arthritis",
                                  "Rheumatoid arthritis flare", "Haemarthrosis", "Cellulitis over a joint"]),
        Presentation(id: "scrotal", name: "Scrotal pain or lump", symbol: "exclamationmark.circle",
                     phrases: ["scrotal pain", "testicular pain", "scrotal swelling", "testicular swelling",
                               "testicular lump", "scrotal lump", "scrotal mass", "testicular mass",
                               "painful testis", "painful testicle"],
                     lookalikes: ["Testicular torsion", "Epididymo-orchitis", "Hydrocele", "Varicocele",
                                  "Testicular cancer", "Epididymal cyst", "Inguinoscrotal hernia",
                                  "Torsion of the appendix testis"]),
        Presentation(id: "vision-loss", name: "Loss of vision", symbol: "eye.slash",
                     phrases: ["loss of vision", "visual loss", "vision loss", "lost vision",
                               "sudden blindness", "blurred vision", "blurring of vision",
                               "curtain coming down", "curtain over"],
                     lookalikes: ["Central retinal artery occlusion", "Central retinal vein occlusion",
                                  "Retinal detachment", "Vitreous haemorrhage", "Giant cell arteritis",
                                  "Acute angle-closure glaucoma", "Optic neuritis", "Amaurosis fugax"]),
    ]

    /// Words that, just before a phrase, mean the patient does not have it.
    static let negators: Set<String> = ["no", "denies", "denied", "denying", "without", "nor",
                                        "not", "never", "negative"]

    /// Presentations whose phrases appear, not negated, in `stem`.
    static func presentations(in stem: String) -> [Presentation] {
        let text = stem.lowercased()
        return all.filter { p in p.phrases.contains { mentions($0, in: text) } }
    }

    /// Whether `phrase` appears in `text` (both lower case) as whole words,
    /// at least once without a negation in the four words before it within
    /// the same clause.
    static func mentions(_ phrase: String, in text: String) -> Bool {
        var from = text.startIndex
        while let range = text.range(of: phrase, range: from..<text.endIndex) {
            from = range.upperBound
            let before: Character? = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
            let after: Character? = range.upperBound < text.endIndex ? text[range.upperBound] : nil
            if let b = before, b.isLetter || b.isNumber { continue }
            if let a = after, a.isLetter || a.isNumber { continue }
            if !negated(before: text[text.startIndex..<range.lowerBound]) { return true }
        }
        return false
    }

    /// Whether the clause leading up to a phrase negates it.
    static func negated(before prefix: Substring) -> Bool {
        // only this clause: a full stop, semicolon or "but" starts afresh
        var clause = String(prefix)
        for stop in [".", ";", ":", "?", "!", " but ", " however ", " although "] {
            if let r = clause.range(of: stop, options: .backwards) {
                clause = String(clause[r.upperBound...])
            }
        }
        let words = clause.split { !$0.isLetter }.map(String.init)
        return words.suffix(4).contains { negators.contains($0) }
    }

    // MARK: blocks

    /// One question as the blocks need it.
    struct Item: Hashable {
        var id: UUID
        var stem: String
        /// The correct option's text, for telling the causes apart.
        var answer: String
    }

    /// A presentation and the questions tagged with it.
    struct Block: Hashable, Identifiable {
        var presentation: Presentation
        var ids: [UUID]
        /// Distinct correct answers among them.
        var causes: Int
        var id: String { presentation.id }
    }

    /// A block is offered with at least this many questions...
    static let minimumQuestions = 6
    /// ...across at least this many different answers.
    static let minimumCauses = 3

    /// Every presentation with enough questions to make a block, biggest
    /// first. With `includeThin`, thinner ones too (for a "coming soon" list).
    static func blocks(_ items: [Item], includeThin: Bool = false) -> [Block] {
        var tagged: [String: [Item]] = [:]
        for item in items {
            for p in presentations(in: item.stem) { tagged[p.id, default: []].append(item) }
        }
        var out: [Block] = []
        for p in all {
            let list = tagged[p.id] ?? []
            guard !list.isEmpty else { continue }
            let causes = Set(list.map { normalised($0.answer) }).count
            let enough = list.count >= minimumQuestions && causes >= minimumCauses
            guard enough || includeThin else { continue }
            out.append(Block(presentation: p, ids: list.map(\.id), causes: causes))
        }
        return out.sorted { a, b in
            if a.ids.count != b.ids.count { return a.ids.count > b.ids.count }
            return a.presentation.name < b.presentation.name
        }
    }

    /// The order to ask them in: round the different answers in turn, so two
    /// questions with the same answer rarely come one after the other.
    static func interleaved<R: RandomNumberGenerator>(_ items: [Item], using rng: inout R) -> [Item] {
        var groups = Dictionary(grouping: items.shuffled(using: &rng), by: { normalised($0.answer) })
            .values.map { $0 }
        groups.shuffle(using: &rng)
        groups.sort { $0.count > $1.count }
        var out: [Item] = []
        var index = 0
        while out.count < items.count {
            var took = false
            for g in groups.indices where index < groups[g].count {
                out.append(groups[g][index])
                took = true
            }
            if !took { break }
            index += 1
        }
        return out
    }

    static func interleaved(_ items: [Item]) -> [Item] {
        var rng = SystemRandomNumberGenerator()
        return interleaved(items, using: &rng)
    }

    /// Answer text reduced for comparing: lower case, letters and digits.
    static func normalised(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

}

/// A rough estimate of the score the student would get if they sat the paper
/// today, and the subjects that would move it most.
///
/// It is an estimate and says so. It starts from recent accuracy, weighted so
/// the latest answers count most, and then takes a little off for what it
/// cannot see: subjects barely practised, and flashcards left waiting for
/// review. The range around it comes from how many answers it is built on, so
/// a handful of answers gives a wide range and a few hundred a narrow one.
///
/// Foundation only: numbers in, numbers out.
struct ReadinessEstimate: Hashable {
    /// The middle of the estimate, 0...1.
    var center: Double
    var low: Double
    var high: Double
    /// Answers the estimate is built on.
    var answers: Int
    /// Recent weighted accuracy before anything was taken off.
    var recentAccuracy: Double
    /// What was taken off for thinly practised subjects, 0...1.
    var coveragePenalty: Double
    /// What was taken off for review cards waiting, 0...1.
    var reviewPenalty: Double
    /// Subjects with fewer than `Readiness.thinSubjectAnswers` answers.
    var thinSubjects: [String]
    var dueCards: Int
    var passMark: Double
    /// Up to three subjects where the most marks are being lost.
    var levers: [Lever]

    struct Lever: Hashable, Identifiable {
        var subject: String
        /// This subject's share of the questions in the library.
        var share: Double
        /// Accuracy so far, or nil when it has not been tried.
        var accuracy: Double?
        /// share x (1 - accuracy): the marks there are to gain.
        var weight: Double
        var id: String { subject }
    }
}

enum Readiness {
    /// Below this there is not enough to say anything useful.
    static let minimumAnswers = 20
    /// How many of the latest answers are read.
    static let window = 200
    /// A subject with fewer answers than this counts as thinly covered.
    static let thinSubjectAnswers = 10
    /// Each answer counts this much less than the one after it, so an answer
    /// 70 back counts about half as much as the latest.
    static let decay = 0.99

    /// `recent` is right/wrong newest first; only the first `window` are read.
    static func estimate(recent: [Bool], subjects: [ExamSubjectStats], dueCards: Int,
                         passMark: Double) -> ReadinessEstimate? {
        let sample = Array(recent.prefix(window))
        guard sample.count >= minimumAnswers else { return nil }

        // recency-weighted accuracy, and how many answers' worth of evidence
        // the weighting leaves (Kish's effective sample size)
        var sumW = 0.0, sumW2 = 0.0, sumRight = 0.0
        var weight = 1.0
        for right in sample {
            sumW += weight
            sumW2 += weight * weight
            if right { sumRight += weight }
            weight *= decay
        }
        let p = sumRight / sumW
        let n = max(1, (sumW * sumW) / sumW2)

        // Wilson score interval at about 90%
        let z = 1.645
        let z2 = z * z
        let denominator = 1 + z2 / n
        let middle = (p + z2 / (2 * n)) / denominator
        let variance: Double = p * (1 - p) / n + z2 / (4 * n * n)
        let half: Double = z * variance.squareRoot() / denominator

        // subjects barely practised are assumed to go ten points worse
        let totalQuestions = subjects.reduce(0) { $0 + $1.questions }
        let thin = subjects.filter { $0.answered < thinSubjectAnswers && $0.questions > 0 }
        let thinQuestions = thin.reduce(0) { $0 + $1.questions }
        let thinShare = totalQuestions == 0 ? 0 : Double(thinQuestions) / Double(totalQuestions)
        let coverage = 0.10 * thinShare

        // a point off for every twenty cards waiting, at most five
        let review = min(0.05, Double(max(0, dueCards)) * 0.0005)

        let off = coverage + review
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

        var levers: [ReadinessEstimate.Lever] = []
        if totalQuestions > 0 {
            for s in subjects where s.questions > 0 {
                let share = Double(s.questions) / Double(totalQuestions)
                let accuracy: Double? = s.answered > 0 ? s.accuracy : nil
                let gain = share * (1 - (accuracy ?? p))
                guard gain > 0 else { continue }
                levers.append(.init(subject: s.subject, share: share, accuracy: accuracy, weight: gain))
            }
        }
        levers.sort { $0.weight > $1.weight }

        return ReadinessEstimate(
            center: clamp(p - off), low: clamp(middle - half - off), high: clamp(middle + half - off),
            answers: sample.count, recentAccuracy: p,
            coveragePenalty: coverage, reviewPenalty: review,
            thinSubjects: thin.map(\.subject).sorted(), dueCards: max(0, dueCards),
            passMark: passMark, levers: Array(levers.prefix(3)))
    }
}

// An exam-faithful mock paper: the real paper's length and clock for the
// student's exam, drawn from their own library, with nothing said about right
// or wrong until the end.
//
// Foundation only, so the assembly and the marking can be tested on Linux.

/// One timed part of a sitting: a PLAB paper, an MRCP paper, one USMLE block.
/// A section's time is its own: time left over does not carry into the next,
/// and once a section is closed its questions cannot be gone back to.
struct MockSectionSpec: Hashable, Codable {
    var title: String
    var questions: Int
    var minutes: Int
}

/// A paper as the exam sets it.
struct MockPaperSpec: Hashable, Identifiable {
    var id: String
    var title: String
    var sections: [MockSectionSpec]
    /// A plain line on how the real exam runs it.
    var note: String

    var questionCount: Int { sections.reduce(0) { $0 + $1.questions } }
    var minutes: Int { sections.reduce(0) { $0 + $1.minutes } }
}

/// The papers each exam sits.
enum MockFormat {
    /// USMLE Step 1 sits up to seven 60-minute blocks of up to 40 questions.
    static let usmleBlockQuestions = 40
    static let usmleBlockMinutes = 60
    static let usmleMaxBlocks = 7

    /// The papers a track offers. USMLE's is built from a count of blocks.
    static func papers(for track: ExamTrack, usmleBlocks: Int = 2) -> [MockPaperSpec] {
        switch track {
        case .plab:
            let s = MockSectionSpec(title: "PLAB 1", questions: 180, minutes: 180)
            return [MockPaperSpec(id: "plab1", title: "PLAB 1 paper", sections: [s],
                                  note: "180 single-best-answer questions in 3 hours, as the GMC sets it.")]
        case .mrcp:
            let one = MockSectionSpec(title: "Paper 1", questions: 100, minutes: 180)
            let two = MockSectionSpec(title: "Paper 2", questions: 100, minutes: 180)
            let note: String = "MRCP(UK) Part 1 is two papers of 100 best-of-five questions, 3 hours each, on one day. Sit one now and the other later."
            return [MockPaperSpec(id: "mrcp1", title: "MRCP Part 1, paper 1", sections: [one], note: note),
                    MockPaperSpec(id: "mrcp2", title: "MRCP Part 1, paper 2", sections: [two], note: note)]
        case .mrcs:
            // the colleges publish the times, not a fixed count: Part A's
            // pace is about a question a minute
            let one = MockSectionSpec(title: "Paper 1", questions: 180, minutes: 180)
            let two = MockSectionSpec(title: "Paper 2", questions: 120, minutes: 120)
            let note: String = "MRCS Part A is Applied Basic Sciences (3 hours) and Principles of Surgery-in-General (2 hours) on one day. The colleges publish the times rather than a fixed question count, so this keeps Part A's pace of about a question a minute."
            return [MockPaperSpec(id: "mrcsa1", title: "MRCS A, Applied Basic Sciences", sections: [one], note: note),
                    MockPaperSpec(id: "mrcsa2", title: "MRCS A, Principles of Surgery", sections: [two], note: note)]
        case .usmle:
            let count: Int = min(max(usmleBlocks, 1), usmleMaxBlocks)
            let blocks: [MockSectionSpec] = (1...count).map { n in
                MockSectionSpec(title: "Block \(n)", questions: usmleBlockQuestions, minutes: usmleBlockMinutes)
            }
            let note: String = "Step 1-style blocks: up to 40 questions in 60 minutes each. The real exam has up to seven, with break time between them."
            return [MockPaperSpec(id: "usmle\(count)", title: "USMLE-style, \(count) block" + (count == 1 ? "" : "s"),
                                  sections: blocks, note: note)]
        case .general:
            let s = MockSectionSpec(title: "Paper", questions: 100, minutes: 125)
            return [MockPaperSpec(id: "general", title: "Practice paper", sections: [s],
                                  note: "100 questions in 2 hours 5 minutes. Pick your exam in Settings for its real paper.")]
        }
    }
}

/// A question that could go into the paper: only what assembly needs.
/// A question the paper may use. One the accuracy check has Flagged is left
/// out by the caller (AccuracyHolds): a mock paper is not the place to sit a
/// possibly wrong question as if it were right.
struct MockCandidate: Hashable {
    var id: UUID
    var subject: String
}

/// A paper put together from the library.
struct MockAssembly: Hashable {
    /// The sections as they will be sat. Short when the library is short:
    /// each keeps the real paper's pace, so its time shrinks with it.
    var sections: [MockSectionSpec]
    /// Question ids, section by section.
    var questionIds: [[UUID]]
    /// How many the real paper has.
    var wanted: Int
    /// Said before starting, when the library cannot fill the paper.
    var shortfallNote: String?

    var count: Int { questionIds.reduce(0) { $0 + $1.count } }
    var isShort: Bool { count < wanted }
}

enum MockAssembler {
    /// Below this there is no paper worth the name.
    static let minimumQuestions = 10

    /// Draws a paper from `pool`, spreading it across subjects the way a real
    /// paper spreads across the syllabus: one question from each subject in
    /// turn, so a big deck in one subject cannot fill the paper on its own.
    /// Order within the paper is then shuffled, so subjects do not come in runs.
    /// Nil when there are fewer than `minimumQuestions`.
    static func assemble<R: RandomNumberGenerator>(_ spec: MockPaperSpec, from pool: [MockCandidate],
                                                   using rng: inout R) -> MockAssembly? {
        let unique: [MockCandidate] = dedupe(pool)
        guard unique.count >= minimumQuestions else { return nil }
        let wanted: Int = spec.questionCount
        let picked: [MockCandidate] = spread(unique, take: wanted, using: &rng)
        var order: [MockCandidate] = picked
        order.shuffle(using: &rng)
        let sections: [MockSectionSpec] = fitted(spec.sections, to: order.count)
        var ids: [[UUID]] = []
        var at: Int = 0
        for section in sections {
            let end: Int = at + section.questions
            ids.append(order[at..<end].map(\.id))
            at = end
        }
        let note: String? = order.count < wanted ? shortfall(have: order.count, spec: spec, sections: sections) : nil
        return MockAssembly(sections: sections, questionIds: ids, wanted: wanted, shortfallNote: note)
    }

    static func assemble(_ spec: MockPaperSpec, from pool: [MockCandidate]) -> MockAssembly? {
        var rng = SystemRandomNumberGenerator()
        return assemble(spec, from: pool, using: &rng)
    }

    /// What is said when the library can't fill the paper.
    static func shortfall(have: Int, spec: MockPaperSpec, sections: [MockSectionSpec]) -> String {
        let minutes: Int = sections.reduce(0) { $0 + $1.minutes }
        return "Your library has \(have) questions; \(spec.title) has \(spec.questionCount). This mock uses all \(have) at the real paper's pace (\(minutes) min), so it is shorter than the exam. Make more question sets to sit the full paper."
    }

    static func dedupe(_ pool: [MockCandidate]) -> [MockCandidate] {
        var seen: Set<UUID> = []
        return pool.filter { seen.insert($0.id).inserted }
    }

    /// Round-robin across subjects, each subject's own order shuffled.
    static func spread<R: RandomNumberGenerator>(_ pool: [MockCandidate], take: Int,
                                                 using rng: inout R) -> [MockCandidate] {
        var bySubject: [String: [MockCandidate]] = [:]
        for c in pool { bySubject[c.subject, default: []].append(c) }
        var subjects: [String] = bySubject.keys.sorted()
        subjects.shuffle(using: &rng)
        let queues: [[MockCandidate]] = subjects.map { name in
            var list: [MockCandidate] = bySubject[name] ?? []
            list.shuffle(using: &rng)
            return list
        }
        var out: [MockCandidate] = []
        var round: Int = 0
        while out.count < take {
            var any: Bool = false
            for i in queues.indices where round < queues[i].count {
                any = true
                out.append(queues[i][round])
                if out.count == take { break }
            }
            if !any { break }
            round += 1
        }
        return out
    }

    /// The sections cut down to `count` questions: whole sections first, and
    /// the last one short, each at the real paper's pace (at least a minute).
    static func fitted(_ sections: [MockSectionSpec], to count: Int) -> [MockSectionSpec] {
        var left: Int = count
        var out: [MockSectionSpec] = []
        for s in sections where left > 0 {
            let n: Int = min(s.questions, left)
            var cut = s
            cut.questions = n
            if n < s.questions {
                let scaled: Double = Double(s.minutes) * Double(n) / Double(max(1, s.questions))
                cut.minutes = max(1, Int(scaled.rounded(.up)))
            }
            out.append(cut)
            left -= n
        }
        return out
    }
}

// MARK: - marking

/// One answer in a sitting, marked after the end.
struct MockMark: Hashable, Codable {
    var questionId: UUID
    var subject: String
    /// Nil when it was left unanswered.
    var picked: Int?
    var correct: Bool
    var flagged: Bool = false
    /// Seconds the question was on screen, in total.
    var seconds: Double = 0
}

/// One subject's line on the results page.
struct MockSubjectScore: Hashable, Identifiable {
    var subject: String
    var total: Int
    var answered: Int
    var correct: Int
    var id: String { subject }
    var fraction: Double { total == 0 ? 0 : Double(correct) / Double(total) }
}

/// The results of a sitting.
struct MockResult: Hashable {
    var marks: [MockMark]
    var passMark: Double
    /// What a wrong answer costs, as a share of a right one's marks
    /// (NEET-PG 1/4, INI-CET 1/3); 0 where nothing is taken off.
    var penalty: Double = 0

    var total: Int { marks.count }
    var correct: Int { marks.filter(\.correct).count }
    var unanswered: Int { marks.filter { $0.picked == nil }.count }
    var wrong: Int { total - correct - unanswered }
    /// The score as the exam marks it: right answers less the penalty for
    /// wrong ones, never below nothing.
    var fraction: Double {
        guard total > 0 else { return 0 }
        let net: Double = Double(correct) - penalty * Double(wrong)
        return max(0, net) / Double(total)
    }
    var passed: Bool { fraction >= passMark }

    /// By subject, weakest first; ties by name.
    var bySubject: [MockSubjectScore] {
        var rows: [String: MockSubjectScore] = [:]
        for m in marks {
            var row = rows[m.subject] ?? MockSubjectScore(subject: m.subject, total: 0, answered: 0, correct: 0)
            row.total += 1
            if m.picked != nil { row.answered += 1 }
            if m.correct { row.correct += 1 }
            rows[m.subject] = row
        }
        return rows.values.sorted { a, b in
            if a.fraction != b.fraction { return a.fraction < b.fraction }
            return a.subject < b.subject
        }
    }

    /// Average seconds per answered question.
    var secondsPerQuestion: Double {
        let spent: Double = marks.reduce(0) { $0 + $1.seconds }
        return total == 0 ? 0 : spent / Double(total)
    }
}

/// Negative marking: what the catalog's line means for the score and for
/// whether to guess.
enum MockMarking {
    /// A wrong answer's cost as a share of a right answer's marks, read from
    /// the catalog's line: "-1 of +4 for a wrong answer" is 0.25, "-1/3 for a
    /// wrong answer" is 1/3, nil or nothing readable is 0.
    static func penalty(_ marking: String?) -> Double {
        guard let marking,
              let regex = try? NSRegularExpression(pattern: #"-\s*(\d+(?:\.\d+)?)\s*(?:/\s*(\d+)|of\s*\+?\s*(\d+))?"#),
              let match = regex.firstMatch(in: marking, range: NSRange(marking.startIndex..., in: marking))
        else { return 0 }
        func number(_ i: Int) -> Double? {
            guard let r = Range(match.range(at: i), in: marking) else { return nil }
            return Double(marking[r])
        }
        guard let lost = number(1) else { return 0 }
        let per: Double = number(2) ?? number(3) ?? 1
        return per > 0 ? lost / per : 0
    }

    /// What to do with a question the student cannot crack, worked out from
    /// the expected marks of a guess rather than assumed: with NEET-PG's -1 of
    /// +4 even a blind guess among four gains on average, so a blank only
    /// throws marks away; with INI-CET's -1/3 a blind guess breaks even.
    static func guessAdvice(exam: String, marking: String?, options: Int) -> String {
        let p: Double = penalty(marking)
        guard p > 0, let marking else {
            return "Never leave one blank: an unanswered question scores nothing."
        }
        let n: Int = max(2, options)
        // a guess among k options gains (1 - p(k - 1)) / k on average
        let blind: Double = 1 - p * Double(n - 1)
        if blind > 1e-9 {
            return "\(exam) marks \(marking), but even a blind guess among \(n) gains marks on average: answer every question."
        }
        if blind > -1e-9 {
            return "\(exam) marks \(marking): a blind guess breaks even, so guess as soon as you can rule out one option and leave it blank only when you have no idea."
        }
        var k: Int = n - 1
        while k > 2 && 1 - p * Double(k - 1) < -1e-9 { k -= 1 }
        return "\(exam) marks \(marking): guess when you are down to \(k) options, leave it blank when you have no idea."
    }
}

/// Where the student should be by now, the checkpoint pacing on the clock:
/// "Q60 by 1:00".
enum MockPacing {
    /// The question number the student should have reached `elapsed`
    /// seconds into a section of `questions` over `minutes`.
    static func target(elapsed: Double, questions: Int, minutes: Int) -> Int {
        let whole: Double = Double(max(1, minutes)) * 60
        let share: Double = min(1, max(0, elapsed / whole))
        return Int((share * Double(questions)).rounded(.down))
    }
}

// The chosen exam's paper: the mock paper's sections and clock, the exam-day
// kit's pacing, and a mock drawn in the blueprint's proportions. Kept apart
// from MockPaper.swift and ExamWeekPlanner.swift so those stay as they were
// for a student with no exam chosen.

extension MockFormat {
    /// The papers an exam offers. A blockwise exam (USMLE, COMLEX, SMLE,
    /// IFOM) is sat as the number of blocks chosen; one whose sections are
    /// sat apart (MRCP's two papers, MRCS A, FMGE's parts) offers each on its
    /// own; anything else is one paper.
    static func papers(for exam: TargetExam, blocks: Int = 2) -> [MockPaperSpec] {
        guard !exam.sections.isEmpty else { return [] }
        if exam.sitsBlockwise {
            let n: Int = min(max(blocks, 1), exam.sections.count)
            let chosen: [MockSectionSpec] = Array(exam.sections.prefix(n))
            let unit: String = chosen[0].title.split(separator: " ").dropLast().joined(separator: " ").lowercased()
            let noun: String = unit.isEmpty ? "block" : unit
            return [MockPaperSpec(id: "\(exam.id)-\(n)", title: "\(exam.shortName), \(n) \(noun)" + (n == 1 ? "" : "s"),
                                  sections: chosen, note: exam.paperNote)]
        }
        if exam.sitsSeparately {
            return exam.sections.enumerated().map { i, section in
                MockPaperSpec(id: "\(exam.id)-p\(i + 1)", title: "\(exam.shortName), \(section.title)",
                              sections: [section], note: exam.paperNote)
            }
        }
        return [MockPaperSpec(id: exam.id, title: "\(exam.shortName) paper", sections: exam.sections, note: exam.paperNote)]
    }
}

/// A mock drawn in the blueprint's proportions: each area gets its share of
/// the paper from the questions filed under it, an area the library is short
/// on gives its places to the others, and questions no area claims fill
/// what is left.
enum ExamMock {

    static func select<R: RandomNumberGenerator>(_ pool: [(candidate: MockCandidate, domain: ExamDomain?)],
                                                 wanted: Int, plan: [BlueprintArea],
                                                 using rng: inout R) -> [MockCandidate] {
        var seen = Set<UUID>()
        var byDomain: [ExamDomain: [MockCandidate]] = [:]
        var loose: [MockCandidate] = []
        for entry in pool where seen.insert(entry.candidate.id).inserted {
            if let d = entry.domain, plan.contains(where: { $0.domain == d }) {
                byDomain[d, default: []].append(entry.candidate)
            } else {
                loose.append(entry.candidate)
            }
        }
        for key in Array(byDomain.keys) { byDomain[key]?.shuffle(using: &rng) }
        loose.shuffle(using: &rng)
        let target: Int = min(wanted, seen.count)
        var picked: [MockCandidate] = []
        // rounds of quotas: what one area cannot fill goes to the others
        var remaining: [BlueprintArea] = plan.filter { !(byDomain[$0.domain] ?? []).isEmpty }
        while picked.count < target && !remaining.isEmpty {
            let need: Int = target - picked.count
            let quotas: [(area: BlueprintArea, questions: Int)] = ExamBlueprint.quotas(count: need, plan: remaining)
            var progressed = false
            for row in quotas {
                var list: [MockCandidate] = byDomain[row.area.domain] ?? []
                let take: Int = min(row.questions, list.count)
                if take > 0 {
                    picked += list.prefix(take)
                    list.removeFirst(take)
                    byDomain[row.area.domain] = list
                    progressed = true
                }
            }
            remaining = remaining.filter { !(byDomain[$0.domain] ?? []).isEmpty }
            if !progressed { break }
        }
        if picked.count < target {
            picked += loose.prefix(target - picked.count)
        }
        return Array(picked.prefix(target))
    }
}

// The exam screen's own tools, as the real test interfaces have them: the
// stem cut into pieces the highlighter can mark, a basic calculator, and the
// reference ranges printed with the paper.
//
// Foundation only, so the logic can be tested on Linux.

// MARK: - highlighter

/// A stem in the pieces the highlighter marks: sentences, and a long
/// sentence's clauses, so a finding can be marked without its whole sentence.
enum StemPieces {
    /// Pieces that, joined with nothing between them, give back the stem.
    static func split(_ stem: String) -> [String] {
        var out: [String] = []
        var piece: String = ""
        let chars: [Character] = Array(stem)
        var i: Int = 0
        while i < chars.count {
            let c: Character = chars[i]
            piece.append(c)
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            let ends: Bool = isBreak(c, next: next, length: piece.count)
            if ends {
                // the space after it goes with this piece
                while i + 1 < chars.count, chars[i + 1] == " " {
                    piece.append(" ")
                    i += 1
                }
                out.append(piece)
                piece = ""
            }
            i += 1
        }
        if !piece.isEmpty { out.append(piece) }
        return out
    }

    private static func isBreak(_ c: Character, next: Character?, length: Int) -> Bool {
        let spaceNext: Bool = next == nil || next == " " || next == "\n"
        if c == "\n" { return true }
        if (c == "." || c == "?" || c == "!") && spaceNext { return true }
        // a clause of a long sentence
        if (c == "," || c == ";") && next == " " && length >= 40 { return true }
        return false
    }
}

enum StudyExamSettings {
    static let primaryKey = "exam.primary"
    static let secondaryKey = "exam.secondary"

    static func selected(in defaults: UserDefaults = .standard) -> TargetExam? {
        ExamCatalog.exam(defaults.string(forKey: primaryKey))
    }
}

struct ExamSubjectStats {
    let subject: String
    let questions: Int
    let answered: Int
    let right: Int

    var accuracy: Double { Double(right) / Double(max(1, answered)) }
}
