import Testing
@testable import EdgeKit

struct MarkdownTests {
  @Test func readsEachBlock() {
    let text = """
    ## Title

    Two lines
    of one paragraph.

    - one
      - nested
    2. two
    > said
    ---
    | a | b |
    |---|---|
    ```swift
    # not a heading
    ```
    """
    #expect(blocks(text) == [
      .heading(2, "Title"), .paragraph("Two lines\nof one paragraph."),
      .item(depth: 0, marker: "•", text: "one"), .item(depth: 1, marker: "•", text: "nested"), .item(depth: 0, marker: "2.", text: "two"),
      .quote("said"), .rule, .table("| a | b |\n|---|---|"), .code(language: "swift", text: "# not a heading"),
    ])
  }

  @Test func showsAnUnfinishedFenceAsCode() {
    #expect(blocks("Here:\n```\nlet a = 1\n\nlet b") == [.paragraph("Here:"), .code(language: "", text: "let a = 1\n\nlet b")])
  }

  @Test func dropsThinkTags() {
    #expect(blocks("<think></think>Done.") == [.paragraph("Done.")])
    #expect(blocks("") == [])
  }
}
