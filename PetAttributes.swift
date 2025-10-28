import Foundation
import ActivityKit

public struct PetAttributes: ActivityAttributes {
    public typealias PetStatus = ContentState

    public struct ContentState: Codable, Hashable {
        public var frameIndex: Int
        public var totalFrames: Int
        public var frameInterval: TimeInterval

        public init(frameIndex: Int, totalFrames: Int, frameInterval: TimeInterval) {
            self.frameIndex = frameIndex
            self.totalFrames = totalFrames
            self.frameInterval = frameInterval
        }
    }

    public var name: String

    public init(name: String) {
        self.name = name
    }
}
