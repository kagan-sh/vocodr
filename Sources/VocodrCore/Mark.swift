import Foundation

public struct Mark: Equatable, Sendable {
    public let sample: Int
    public let photo: URL
    public let number: Int

    public init(sample: Int, photo: URL, number: Int) {
        self.sample = sample
        self.photo = photo
        self.number = number
    }
}
