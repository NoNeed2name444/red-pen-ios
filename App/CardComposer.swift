import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CardComposer: View {
    @Binding var cards: [RecallCard]
    var focus: FocusState<StudyEditorField?>.Binding
    @State private var format = CardFormat.question
    @State private var front = ""
    @State private var back = ""
    @State private var sentence = ""
    @State private var photo: PhotosPickerItem?
    @State private var artwork: Data?
    @State private var covers: [CardPicture.Cover] = []
    @State private var openingImage = false
    @State private var imageError = false
    @Environment(\.studyTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            cardTypes
            ZStack(alignment: .topLeading) {
                fields.id(format).transition(reduceMotion ? .identity : .opacity)
            }
            addButton
            if !cards.isEmpty { deckContents }
        }
        .task(id: photo) {
            guard let photo else { return }
            let data = try? await photo.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            openImage(data)
            self.photo = nil
        }
        .fileImporter(isPresented: $openingImage, allowedContentTypes: [.image]) { result in
            guard let url = try? result.get() else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            openImage(try? Data(contentsOf: url, options: .mappedIfSafe))
        }
    }

    private var cardTypes: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(CardFormat.allCases) { type in
                Button {
                    guard type != format else { return }
                    focus.wrappedValue = nil
                    withAnimation(reduceMotion ? nil : StudyMotion.selection) { format = type }
                } label: {
                    StudyChoiceLabel(title: type.rawValue, icon: type.authoringSymbol)
                }
                .buttonStyle(StudyButtonStyle(selected: format == type, compact: true))
                .accessibilityLabel(type.rawValue)
                .accessibilityAddTraits(format == type ? [.isSelected] : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card type")
        .accessibilityIdentifier("deck.cardType")
    }

    @ViewBuilder private var fields: some View {
        switch format {
        case .question:
            VStack(spacing: 10) {
                TextField("Question", text: $front, axis: .vertical).recessedStudyField()
                    .focused(focus, equals: .cardQuestion)
                    .accessibilityIdentifier("deck.question")
                TextField("Answer", text: $back, axis: .vertical).recessedStudyField()
                    .focused(focus, equals: .cardAnswer)
                    .accessibilityIdentifier("deck.answer")
            }
        case .cloze:
            VStack(alignment: .leading, spacing: 9) {
                Text("Wrap the answer in double braces.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                TextField("The {{optic nerve}} carries visual signals.", text: $sentence, axis: .vertical)
                    .recessedStudyField().focused(focus, equals: .cardCloze)
                    .accessibilityLabel("Sentence with hidden text")
                    .accessibilityIdentifier("deck.cloze")
                if let card = RecallCard.cloze(sentence) {
                    Label(card.front, systemImage: "eye")
                        .font(.subheadline).studyPanel(depth: .recessed)
                }
            }
        case .occlusion:
            imageEditor
        }
    }

    private var addButton: some View {
        let pending = pendingCards
        return Button(pending.count > 1 ? "Add \(pending.count) cards" : "Add card", systemImage: "plus") {
            focus.wrappedValue = nil
            cards.append(contentsOf: pending)
            front = ""
            back = ""
            sentence = ""
            covers = []
        }
        .buttonStyle(StudyButtonStyle(prominent: true))
        .disabled(pending.isEmpty)
        .accessibilityIdentifier("deck.add")
    }

    private var deckContents: some View {
        DisclosureGroup {
            ForEach(cards) { card in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.kind.rawValue).font(.caption).foregroundStyle(theme.ink)
                        Text(card.front).font(.subheadline).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Button("Remove card", systemImage: "minus.circle") {
                        cards.removeAll { $0.id == card.id }
                    }.labelStyle(.iconOnly).buttonStyle(StudyButtonStyle(compact: true))
                }.padding(.top, 6)
            }
        } label: {
            Label("\(cards.count) \(cards.count == 1 ? "card" : "cards") in deck", systemImage: "rectangle.on.rectangle")
                .font(.subheadline.weight(.semibold))
        }
        .studyPanel(depth: .recessed)
        .accessibilityIdentifier("deck.count")
    }

    private var imageEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PhotosPicker(selection: $photo, matching: .images) { Label("Photos", systemImage: "photo") }
                    .buttonStyle(StudyButtonStyle(compact: true))
                Button("Open image", systemImage: "folder") { openingImage = true }
                    .buttonStyle(StudyButtonStyle(compact: true))
            }
            if imageError {
                Label("This image couldn’t be opened.", systemImage: "exclamationmark.circle").font(.footnote)
            }
            if let artwork {
                Text("Draw a box over each answer. Each box makes one card.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                OcclusionCanvas(data: artwork, covers: $covers)
                if !covers.isEmpty {
                    Button("Undo last box", systemImage: "arrow.uturn.backward") { covers.removeLast() }
                        .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
        }
    }

    private var pendingCards: [RecallCard] {
        switch format {
        case .question:
            guard !front.trimmed.isEmpty, !back.trimmed.isEmpty else { return [] }
            return [RecallCard(front: front.trimmed, back: back.trimmed, format: .question)]
        case .cloze:
            return RecallCard.cloze(sentence).map { [$0] } ?? []
        case .occlusion:
            return artwork.map { RecallCard.occlusions(image: $0, covers: covers) } ?? []
        }
    }

    private func openImage(_ data: Data?) {
        guard let data, let image = StudyImageEncoding.jpeg(data) else {
            imageError = true
            return
        }
        artwork = image
        covers = []
        imageError = false
    }
}

private extension CardFormat {
    var authoringSymbol: String {
        switch self {
        case .question: "questionmark.bubble"
        case .cloze: "text.word.spacing"
        case .occlusion: "rectangle.dashed"
        }
    }
}

enum StudyImageEncoding {
    static func jpeg(_ data: Data, maximumBytes: Int? = nil) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        for dimension in [1800, 1440, 1080] {
            guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: dimension
            ] as CFDictionary) else { return nil }
            let image = UIImage(cgImage: thumbnail)
            for quality in [0.87, 0.72, 0.57] {
                if let encoded = image.jpegData(compressionQuality: quality),
                   maximumBytes.map({ encoded.count <= $0 }) ?? true { return encoded }
            }
        }
        return nil
    }
}

private struct OcclusionCanvas: View {
    let data: Data
    @Binding var covers: [CardPicture.Cover]
    @GestureState private var selection: CardPicture.Cover?

    var body: some View {
        StudyPicture(data: data, covers: covers + (selection.map { [$0] } ?? []))
            .overlay {
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .highPriorityGesture(DragGesture(minimumDistance: 6)
                            .updating($selection) { drag, selection, _ in
                                selection = box(drag, in: geometry.size)
                            }
                            .onEnded { drag in
                                if let cover = box(drag, in: geometry.size) { covers.append(cover) }
                            })
                }
            }
            .accessibilityLabel("Image occlusion editor")
            .accessibilityValue("\(covers.count) covered regions")
            .accessibilityIdentifier("deck.occlusion")
    }

    private func box(_ drag: DragGesture.Value, in size: CGSize) -> CardPicture.Cover? {
        guard size.width > 0, size.height > 0 else { return nil }
        func clamp(_ point: CGFloat, to limit: CGFloat) -> Double {
            Double(min(max(0, point / limit), 1))
        }
        let x1 = clamp(drag.startLocation.x, to: size.width)
        let y1 = clamp(drag.startLocation.y, to: size.height)
        let x2 = clamp(drag.location.x, to: size.width)
        let y2 = clamp(drag.location.y, to: size.height)
        guard abs(x1 - x2) > 0.01, abs(y1 - y2) > 0.01 else { return nil }
        return .init(x: min(x1, x2), y: min(y1, y2), w: abs(x1 - x2), h: abs(y1 - y2))
    }
}
