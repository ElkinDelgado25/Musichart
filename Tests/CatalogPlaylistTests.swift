import Foundation
import XCTest
@testable import MusichartCore

final class CatalogPlaylistTests: XCTestCase {
    func testPlaylistContinuesFromAnEmptyFirstPage() async throws {
        let catalog = Catalog { request in
            let payload = try JSON(data: XCTUnwrap(request.httpBody))
            if payload["browseId"].string == "VLPLfixture0001" {
                return Data("""
                {
                  "musicDetailHeaderRenderer": {"title":{"simpleText":"Playlist de prueba"}},
                  "continuations":[{"nextContinuationData":{"continuation":"next-page"}}]
                }
                """.utf8)
            }
            XCTAssertEqual(payload["continuation"].string, "next-page")
            return Data("""
            {
              "musicResponsiveListItemRenderer": {
                "playlistItemData":{"videoId":"fixture0001"},
                "flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{
                  "text":{"runs":[{"text":"Pista de prueba"}]}
                }}]
              }
            }
            """.utf8)
        }

        var titles: [String] = []
        var tracks: [String] = []
        for try await page in catalog.pages(of: .playlist("PLfixture0001")) {
            titles.append(page.info?.title ?? "")
            tracks += page.tracks.map(\.id)
        }
        XCTAssertEqual(titles, ["Playlist de prueba"])
        XCTAssertEqual(tracks, ["fixture0001"])
    }

    func testRepeatedContinuationEndsWithAnError() async throws {
        let catalog = Catalog { _ in
            Data("""
            {
              "continuationItemRenderer":{"continuationEndpoint":{"continuationCommand":{"token":"repeat"}}}
            }
            """.utf8)
        }
        do {
            for try await _ in catalog.pages(of: .playlist("PLfixture0002")) {}
            XCTFail("The recurring continuation must be rejected")
        } catch {
            XCTAssertEqual(error as? MusichartError, .incompletePlaylist)
        }
    }
}
