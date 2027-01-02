import Testing
@testable import EdgeKit

@Test func tokenCountsKeepOneDecimalOnlyWhenItSaysSomething() {
  #expect(tokens(0) == "0")
  #expect(tokens(999) == "999")
  #expect(tokens(4_200) == "4.2K")
  #expect(tokens(32_000) == "32K")
  #expect(tokens(32_768) == "32.8K")
  #expect(tokens(999_999) == "1M")
  #expect(tokens(1_000_000) == "1M")
}

@Test func contextMeterReportsUsedFreeAndShare() {
  let meter = ContextMeter(used: 4_096, limit: 32_768)
  #expect(meter.fraction == 0.125)
  #expect(meter.label == "4.1K / 32.8K")
  #expect(meter.percent == "13%")
  #expect(meter.free == "28.7K")
}

@Test func contextMeterWithoutALimitShowsOnlyWhatIsUsed() {
  for meter in [ContextMeter(used: 1_500, limit: nil), ContextMeter(used: 1_500, limit: 0)] {
    #expect(meter.fraction == 0)
    #expect(meter.label == "1.5K")
    #expect(meter.percent == nil)
    #expect(meter.free == nil)
  }
}

@Test func contextMeterNeverOverfills() {
  let meter = ContextMeter(used: 40_000, limit: 32_000)
  #expect(meter.fraction == 1)
  #expect(meter.percent == "100%")
  #expect(meter.free == "0")
}

// Used and total are in the same unit, the one macOS calls GB.
@Test func memoryLabelUsesOneUnit() {
  let gib = 1_073_741_824.0
  #expect(memoryLabel(used: 15.56 * gib, total: 18 * gib) == "15.6 / 18 GB")
}
