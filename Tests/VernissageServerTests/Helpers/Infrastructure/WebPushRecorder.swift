//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Synchronization

final class WebPushRecorder: Sendable {
    let requests = Mutex(0)
}
