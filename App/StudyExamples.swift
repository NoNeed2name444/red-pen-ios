import Foundation

enum StudyExamples {
    private static func id(_ number: Int) -> UUID {
        UUID(uuidString: "70F557EF-EF62-4BDC-88AC-" + String(format: "%012d", number))!
    }

    static let questions = [
        Question(id: id(1), stem: "Which chamber pumps blood into the pulmonary trunk?",
                 options: ["Left atrium", "Right ventricle", "Left ventricle"], key: 1,
                 explanation: "The right ventricle sends blood through the pulmonary valve into the pulmonary trunk."),
        Question(id: id(2), stem: "Which structure connects a muscle to a bone?",
                 options: ["Tendon", "Ligament", "Articular cartilage"], key: 0,
                 explanation: "Tendons transmit the pull of a muscle to bone. Ligaments connect bones across joints."),
        Question(id: id(3), stem: "Which nerve carries visual signals from the retina?",
                 options: ["Oculomotor nerve", "Trigeminal nerve", "Optic nerve"], key: 2,
                 explanation: "Axons of retinal ganglion cells form the optic nerve, cranial nerve II.")
    ]

    static let materials: [MaterialSet] = [
        MaterialSet(id: id(10), title: "Cardiology · blood flow", subject: "Cardiology", material: .cards([
            RecallCard(id: id(100), front: "Which valve sits between the right ventricle and pulmonary trunk?",
                       back: "The pulmonary valve.", why: "It opens during ventricular ejection and closes as the ventricle relaxes."),
            RecallCard(id: id(101), front: "Where do pulmonary veins deliver blood?", back: "The left atrium."),
            RecallCard(id: id(102), front: "Which chamber pumps blood into the aorta?", back: "The left ventricle.")
        ])),
        MaterialSet(id: id(12), title: "Blood pressure measurement", subject: "Clinical skills", material: .osce([
            SkillStation(id: id(120), title: "Blood pressure measurement", steps: [
                "Introduce yourself, confirm identity and explain the measurement.",
                "Let the patient rest, seated with their back supported and feet flat.",
                "Support the bare arm at heart level and choose an appropriately sized cuff.",
                "Ask the patient to remain still and quiet while you measure.",
                "Record the reading, the arm used and the patient’s position."
            ])
        ])),
        MaterialSet(id: id(13), title: "Lecture · acid–base physiology", subject: "Physiology", material: .audio([
            "The body maintains blood pH through buffers, the lungs and the kidneys.",
            "Buffers act quickly by binding or releasing hydrogen ions.",
            "The lungs change the carbon dioxide level through ventilation.",
            "The kidneys help regulate bicarbonate and excrete acid."
        ])),
        MaterialSet(id: id(14), title: "Example patients", subject: "Clinical reasoning", material: .cases([
            StudyPatient(id: id(140), title: "Jordan · dizziness on standing",
                         presentation: "Jordan comes in after two days of vomiting and poor fluid intake. They feel light-headed when they stand up.",
                         observations: "Alert on arrival. Resting pulse 96/min. Seated blood pressure 112/72 mmHg.",
                         actions: [
                            .init(id: id(141), title: "Ask about fluid intake and losses",
                                  result: "Two days of vomiting with reduced fluid intake.", minutes: 2, key: true),
                            .init(id: id(142), title: "Compare lying and standing observations",
                                  result: "Blood pressure drops on standing and the patient's symptoms recur.", minutes: 4, key: true),
                            .init(id: id(143), title: "Ask about bleeding and black stools",
                                  result: "No bleeding or black stools reported. Bleeding is an important alternative to consider.", minutes: 2, redFlag: true, mustNotMiss: true),
                            .init(id: id(144), title: "Ask about past headaches",
                                  result: "Occasional tension headaches. No headache today.", minutes: 3, lowYield: true)
                         ],
                         differential: ["Volume depletion", "Benign positional vertigo", "Migraine"],
                         correctDiagnosis: 0,
                         nextSteps: ["Assess hydration and review whether fluids can be taken orally",
                                     "Perform a positional manoeuvre for vertigo", "Arrange a routine headache review"],
                         correctStep: 0,
                         teaching: "Postural symptoms after fluid loss point towards volume depletion. Distinguish light-headedness from spinning and check for important causes such as bleeding.",
                         priority: .init(firstAction: 0, deadline: 0, fatalSteps: [], rationale: "With stable arrival observations, start with focused history about losses and intake. Then test for a positional change and check for bleeding.")),
            StudyPatient(id: id(145), title: "Avery · sudden difficulty speaking",
                         presentation: "During a meal, Avery suddenly struggles to breathe. They can’t speak or cough effectively.",
                         observations: "Visible respiratory distress. The patient signals toward their throat.",
                         actions: [
                            .init(id: id(146), title: "Assess airway and call for urgent help", result: "There is almost no air movement. Emergency help has been called.", minutes: 1, key: true, redFlag: true, mustNotMiss: true),
                            .init(id: id(147), title: "Ask a witness about the onset", result: "The change began suddenly while the patient was eating.", minutes: 2, key: true),
                            .init(id: id(148), title: "Review the past medical history", result: "No known history explains the sudden onset.", minutes: 4, lowYield: true)
                         ], differential: ["Severe airway obstruction", "Panic attack", "Asthma"], correctDiagnosis: 0,
                         nextSteps: ["Start immediate emergency management for severe airway obstruction", "Leave the patient alone to obtain paperwork", "Wait to see if breathing improves"],
                         correctStep: 0, teaching: "Inability to speak or cough effectively with sudden distress during eating points to severe obstruction. Airway support takes priority over history gathering.",
                         priority: .init(firstAction: 0, deadline: 3, fatalSteps: [1, 2], rationale: "Recognize the airway threat immediately. Time spent gathering routine history cannot substitute for urgent assessment and escalation."))
        ]))
    ]
}
