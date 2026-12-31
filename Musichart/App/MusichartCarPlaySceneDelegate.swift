import CarPlay
import UIKit

@MainActor
@objc(MusichartCarPlaySceneDelegate)
final class MusichartCarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private weak var interface: CPInterfaceController?
    private let library = Library.shared
    private let playback = PlaybackCenter.shared

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect controller: CPInterfaceController) {
        interface = controller
        let saved = CPListItem(text: "Canciones guardadas", detailText: nil)
        saved.handler = { [weak self] _, complete in
            Task { @MainActor in
                defer { complete() }
                guard let self else { return }
                self.library.forgetMissingFiles()
                self.showSongs(self.library.playbackItems(for: self.library.allSongs), title: "Canciones")
            }
        }

        var sections = [CPListSection(items: [saved])]
        let capacity = max(0, CPListTemplate.maximumItemCount - 1)
        let playlists = library.playlists.prefix(capacity).map { playlist in
            let row = CPListItem(text: playlist.name, detailText: nil)
            row.handler = { [weak self] _, complete in
                Task { @MainActor in
                    defer { complete() }
                    guard let self else { return }
                    self.library.forgetMissingFiles()
                    let songs = self.library.songs(in: playlist)
                    self.showSongs(self.library.playbackItems(for: songs), title: playlist.name)
                }
            }
            return row
        }
        if !playlists.isEmpty {
            sections.append(CPListSection(items: playlists, header: "Playlists", sectionIndexTitle: nil))
        }

        let root = CPListTemplate(title: "Musichart", sections: sections)
        controller.setRootTemplate(root, animated: false, completion: nil)
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnectInterfaceController controller: CPInterfaceController) {
        if interface === controller { interface = nil }
    }

    private func showSongs(_ songs: [PlaybackItem], title: String, from start: Int = 0, in page: CPListTemplate? = nil) {
        let list = page ?? CPListTemplate(title: title, sections: [])
        let capacity = max(1, CPListTemplate.maximumItemCount - 2)
        let end = min(songs.count, start + capacity)
        var rows = songs[start..<end].map { song in
            let row = CPListItem(text: song.track.title, detailText: song.track.artist)
            row.handler = { [weak self] _, complete in
                Task { @MainActor in
                    defer { complete() }
                    guard let self, let interface = self.interface else { return }
                    self.playback.play(songs, from: song.id, opensPlayer: false)
                    if self.playback.isPlaying {
                        interface.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
                    }
                }
            }
            return row
        }

        func pageButton(_ label: String, at next: Int) -> CPListItem {
            let row = CPListItem(text: label, detailText: nil)
            row.handler = { [weak self, weak list] _, complete in
                Task { @MainActor in
                    defer { complete() }
                    guard let list else { return }
                    self?.showSongs(songs, title: title, from: next, in: list)
                }
            }
            return row
        }

        if start > 0 { rows.insert(pageButton("Canciones anteriores", at: max(0, start - capacity)), at: 0) }
        if end < songs.count {
            rows.append(pageButton("Más canciones", at: end))
        } else if rows.isEmpty {
            let empty = CPListItem(text: "Biblioteca vacía", detailText: "Guarda canciones desde el iPhone.")
            empty.isEnabled = false
            rows.append(empty)
        }

        list.updateSections([CPListSection(items: rows)])
        if page == nil { interface?.pushTemplate(list, animated: true, completion: nil) }
    }
}
