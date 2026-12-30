import SwiftUI

struct HomeView: View {
    let open: (Source) -> Void
    let search: (String) -> Void

    @Environment(Library.self) private var library
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var isEditing: Bool

    var body: some View {
        GeometryReader { screen in
            let heroHeight = max(230, min(480, screen.size.height * 0.62))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: heroHeight)
                        .overlay(alignment: .top) {
                            SleeveWall(covers: library.covers)
                                .overlay(alignment: .bottom) {
                                    LinearGradient(colors: [.clear, Color(uiColor: .systemBackground)],
                                                   startPoint: .top, endPoint: .bottom)
                                    .frame(height: heroHeight * 0.34)
                                }
                                .allowsHitTesting(false)
                        }
                        .clipped()
                        .overlay(alignment: .bottom) {
                            linkField
                                .padding(.horizontal, 20)
                                .padding(.bottom, 16)
                        }
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Descarga tu playlist completa")
                            .font(.largeTitle.weight(.heavy))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(problem ?? "Pega una playlist, un álbum o un video de YouTube o YouTube Music.")
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.top, 8)
                    .padding(.bottom, 26)
                }
                .frame(width: screen.size.width, alignment: .leading)
            }
            .frame(width: screen.size.width)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color(uiColor: .systemBackground))
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private var linkField: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .fontWeight(.semibold)
                .accessibilityHidden(true)
            TextField("Enlace de YouTube", text: $text)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($isEditing)
                .onSubmit { submit(text) }
                .onChange(of: text) { problem = nil }
                .frame(minWidth: 0, maxWidth: .infinity)
                .accessibilityLabel("Enlace de YouTube o YouTube Music")
            if text.isEmpty {
                PasteButton(payloadType: String.self) { items in
                    guard let first = items.first else { return }
                    // El sistema puede entregar lo pegado fuera del hilo principal.
                    Task { @MainActor in
                        text = first
                        submit(first)
                    }
                }
                .labelStyle(.titleOnly)
                .fixedSize(horizontal: true, vertical: false)
                .tint(MusichartColor.accent)
                .buttonBorderShape(.capsule)
            } else {
                Button("Abrir", systemImage: "arrow.right") { submit(text) }
                    .labelStyle(.iconOnly)
                    .fontWeight(.semibold)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
            }
        }
        .controlSize(.large)
        .padding(.leading, 18)
        .padding(.trailing, 7)
        .frame(minHeight: 62)
        .background(.regularMaterial, in: .capsule)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func submit(_ value: String) {
        do {
            switch try Source.read(value) {
            case .open(let source):
                finish()
                open(source)
            case .search(let words):
                finish()
                search(words)
            case nil:
                break
            }
        } catch {
            problem = error.localizedDescription
            AccessibilityNotification.Announcement(error.localizedDescription).post()
        }
    }

    private func finish() {
        text = ""
        problem = nil
        isEditing = false
    }
}
