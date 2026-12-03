import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// The add-ons that are off, whose fields an add-on's pattern completes in a folded group
/// (ADR 0159).
extension NameReviewModelTests {
    @Test func anAddOnWithoutALicenceIsOffForAnotherAddOnsPattern() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free, Self.paid], templates: [:]),
            forFolderAt: "review")
        let host = host(modules: [Self.freeDescription, Self.paidDescription])
        host.setLicenceState(.unlicensed, for: Self.paid)
        let model = await model(host)
        let off = model.offAddOns(besides: Self.free)
        #expect(off.map(\.name) == [NameReviewText.name(ofModule: Self.paid)])
        #expect(off.first?.fields == Self.paidDescription.names.fields)
    }

    @Test func noAddOnIsOffWhileAllWork() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free, Self.paid], templates: [:]),
            forFolderAt: "review")
        let model = await model(host(modules: [Self.freeDescription, Self.paidDescription]))
        #expect(model.offAddOns(besides: Self.free).isEmpty)
    }
}
