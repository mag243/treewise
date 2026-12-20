/// An add-on that finds where a file belongs (ADR 0189): what a document says, what the
/// documents of a folder teach, and the folders a document may belong in. It gets no way to
/// reach a file and keeps nothing between questions: what it learns it gives to Treewise,
/// which keeps it without reading it and hands it back with each question.
///
/// Every answer is nil while its licence does not let it work (ADR 0183).
public protocol SmartFilingModule: AddOnModule {
    /// What a file's contents say, for Treewise to keep by the file. It depends on the file
    /// only: the request holds neither its name nor its folder (ADR 0059).
    func record(for request: ContentRequest) async throws -> SmartFilingRecord?
    /// What the documents of one folder the user pointed at teach.
    func learn(_ lesson: SmartFilingLesson) async throws -> SmartFilingLearned?
    /// Where a document may belong, and how sure that is.
    func advice(on question: SmartFilingQuestion) async throws -> SmartFilingAdvice?
}
