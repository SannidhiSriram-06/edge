import Testing
@testable import EdgeKit

// A K is 1,024, as the Models screen counts context: a 32,768 window reads 32K.
@Test func tokenCountsKeepOneDecimalOnlyWhenItSaysSomething() {
  #expect(tokens(0) == "0")
  #expect(tokens(1_023) == "1023")
  #expect(tokens(1_024) == "1K")
  #expect(tokens(4_200) == "4.1K")
  #expect(tokens(32_768) == "32K")
  #expect(tokens(262_144) == "256K")
  #expect(tokens(1_048_575) == "1M")
  #expect(tokens(1_048_576) == "1M")
}

@Test func contextMeterReportsUsedFreeAndShare() {
  let meter = ContextMeter(used: 4_096, limit: 32_768)
  #expect(meter.fraction == 0.125)
  #expect(meter.label == "4K / 32K")
  #expect(meter.percent == "13%")
  #expect(meter.free == "28K")
}

@Test func contextMeterWithoutALimitShowsOnlyWhatIsUsed() {
  for meter in [ContextMeter(used: 1_536, limit: nil), ContextMeter(used: 1_536, limit: 0)] {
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
