import Testing
@testable import ClipnoirCore

@Test func syntheticFixtures() {
    let items = PreviewItem.fakeItems(count: 500)
    #expect(items.count == 500)
    #expect(Set(items.map(\.id)).count == 500)
    #expect(items.allSatisfy { $0.kind == .text && !$0.preview.isEmpty })
    #expect(items == PreviewItem.fakeItems(count: 500))
    #expect(items.contains { $0.preview.contains("สวัสดี") })
    #expect(PreviewItem.fakeItems(count: 0).isEmpty)
    #expect(PreviewItem.fakeItems(count: -1).isEmpty)
}
