//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ActivityPubKit
import Fluent
import Queues
import Testing
import Vapor

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("ActivityPubDownloadStatusService", .serialized)
struct ActivityPubDownloadStatusServiceTests {
    var application: Application!

    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }

    @Test
    func `Downloading remote followers-only note does not import it as public`() async throws {
        // Arrange.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoteAudienceURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let service = ActivityPubDownloadStatusService(urlSession: session)
        let context = application.getQueueContext(queueName: .apStatus)
        let noteId = NoteAudienceURLProtocol.noteId

        // Act.
        await #expect(throws: EntityForbiddenError.statusForbidden) {
            try await service.download(activityPubId: noteId, on: context.executionContext)
        }
        // Assert.
        let saved = try await Status.query(on: application.db).filter(\.$activityPubId == noteId).first()
        #expect(saved == nil)
    }

    @Test(arguments: ["Public", "as:Public"])
    func `Downloading a note with compact public addressing imports a public status`(address: String) async throws {
        // Arrange.
        let author = try await application.createDirectMessageUser(isLocal: false)
        author.activityPubProfile = NoteAudienceURLProtocol.actorId + "/" + address
        author.activityPubProfileNormalized = author.activityPubProfile.uppercased()
        author.userFollowers = author.activityPubProfile + "/followers"
        try await author.save(on: application.db)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoteAudienceURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let service = ActivityPubDownloadStatusService(urlSession: session)
        let previous = application.services.temporaryFileService
        application.services.temporaryFileService = FixtureTemporaryFileService(base: previous)
        defer { application.services.temporaryFileService = previous }
        let noteId = NoteAudienceURLProtocol.noteId + "?audience=" + address
        let context = application.getQueueContext(queueName: .apStatus).executionContext

        // Act.
        let status = try await service.download(activityPubId: noteId, on: context)

        // Assert.
        #expect(status.visibility == .public)
        #expect(status.$user.id == author.id)
        #expect(status.activityPubId == noteId)
        let attachment = try await application.getAttachment(userId: author.requireID())
        defer { application.clearFiles(attachments: [attachment]) }
        #expect(attachment.$status.id == status.id)
    }

}

private final class NoteAudienceURLProtocol: URLProtocol {
    static let actorId = "https://visibility.example/users/author"
    static let noteId = actorId + "/statuses/1"

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "visibility.example",
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                             headerFields: ["Content-Type": "application/activity+json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let address = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "audience" })?.value
        let actorId = address.map { Self.actorId + "/" + $0 } ?? Self.actorId
        let recipient = address ?? actorId + "/followers"
        let body = """
            {"id":"\(url.absoluteString)","type":"Note","attributedTo":"\(actorId)",
             "url":"\(url.absoluteString)","content":"Photo","to":["\(recipient)"],"cc":[],
             "attachment":[{"type":"Document","mediaType":"image/png","url":"\(FixtureTemporaryFileService.imageUrl)","width":1706,"height":882}]}
            """
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() { }
}
