//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor

struct RecordingWebPushClient: Client {
    let eventLoop: EventLoop
    let recorder: WebPushRecorder

    func delegating(to eventLoop: EventLoop) -> Client {
        return RecordingWebPushClient(eventLoop: eventLoop, recorder: recorder)
    }

    func send(_ request: ClientRequest) -> EventLoopFuture<ClientResponse> {
        recorder.requests.withLock { $0 += 1 }
        return eventLoop.makeSucceededFuture(ClientResponse(status: .created))
    }
}
