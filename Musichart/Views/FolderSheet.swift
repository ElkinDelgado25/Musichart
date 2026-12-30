import SwiftUI
import UniformTypeIdentifiers

struct FolderSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var isPicking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    choice("En mi iPhone", detail: "Archivos, En mi iPhone, Musichart", isOn: isLocal) {
                        library.use(.local)
                    }
                    choice(
                        isLocal ? "Otra carpeta" : library.folder.name,
                        detail: isLocal ? "iCloud Drive u otra ubicación de Archivos" : "Toca para cambiarla",
                        isOn: !isLocal
                    ) {
                        isPicking = true
                    }
                } header: {
                    Text("Guardar las próximas descargas")
                } footer: {
                    if let problem { Text(problem).foregroundStyle(.red) }
                }
                Section("Para oírlas en Apple Music") {
                    step(1, "Elige una carpeta de iCloud Drive o comparte las canciones a tu computadora.")
                    step(2, "En la computadora, arrástralas a la ventana de la app Música o Apple Music.")
                    step(3, "Sincroniza el iPhone por cable. Con suscripción a Apple Music, activa Sincronizar biblioteca y aparecerán solas.")
                }
            }
            .navigationTitle("Dónde se guardan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
                do {
                    library.use(try SaveFolder(picked: result.get()))
                    problem = nil
                } catch {
                    problem = "No se pudo usar esa carpeta. Elige otra."
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var isLocal: Bool { library.folder.id == SaveFolder.local.id }

    private func choice(_ title: String, detail: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.primary)
                    Text(detail).font(.subheadline).foregroundStyle(Color.secondary)
                }
                Spacer()
                if isOn { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func step(_ number: Int, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "\(number).circle.fill")
        }
    }
}
