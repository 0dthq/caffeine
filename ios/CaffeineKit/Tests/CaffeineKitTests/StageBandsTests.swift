import XCTest
@testable import CaffeineKit

final class StageBandsTests: XCTestCase {
    private let timed = """
    {"id":"p","name":"P","stages":[
      {"name":"Pre-infusion","exit_triggers":[{"type":"time","value":10}]},
      {"name":"Ramp","exit_triggers":[{"type":"time","value":10},{"type":"weight","value":2}]},
      {"name":"Hold","exit_triggers":[{"type":"time","value":20}]}]}
    """
    private let untimed = """
    {"id":"p","name":"P","stages":[
      {"name":"A","exit_triggers":[{"type":"weight","value":2}]},
      {"name":"B"},{"name":"C","exit_triggers":[{"type":"time","value":5}]},{"name":"D"}]}
    """

    private func assertContiguous(_ bands: [StageBand], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(bands.first?.startFraction ?? -1, 0, accuracy: 1e-9, file: file, line: line)
        XCTAssertEqual(bands.last?.endFraction ?? -1, 1, accuracy: 1e-9, file: file, line: line)
        for (a, b) in zip(bands, bands.dropFirst()) {
            XCTAssertEqual(a.endFraction, b.startFraction, accuracy: 1e-9, file: file, line: line)
        }
        XCTAssertTrue(bands.allSatisfy { $0.approximate }, file: file, line: line)
    }

    func testNilEmptyAndUndecodableGiveNoBands() {
        XCTAssertEqual(stageBands(profileJSON: nil, samples: []), [])
        XCTAssertEqual(stageBands(profileJSON: "", samples: []), [])
        XCTAssertEqual(stageBands(profileJSON: "{not json", samples: []), [])
        XCTAssertEqual(stageBands(profileJSON: "[1,2]", samples: []), [])
    }

    func testNoStagesGivesNoBands() {
        XCTAssertEqual(stageBands(profileJSON: #"{"name":"P","stages":[]}"#, samples: []), [])
        XCTAssertEqual(stageBands(profileJSON: #"{"name":"P"}"#, samples: []), [])
    }

    func testTimedStagesUseProportionalWidths() {
        let b = stageBands(profileJSON: timed, samples: [])
        XCTAssertEqual(b.map(\.label), ["Pre-infusion", "Ramp", "Hold"])
        assertContiguous(b)
        XCTAssertEqual(b[0].endFraction, 0.25, accuracy: 1e-9)
        XCTAssertEqual(b[1].endFraction, 0.5, accuracy: 1e-9)
    }

    func testPartiallyTimedStagesSplitEvenly() {
        let b = stageBands(profileJSON: untimed, samples: [])
        XCTAssertEqual(b.map(\.label), ["A", "B", "C", "D"])
        assertContiguous(b)
        XCTAssertEqual(b[1].startFraction, 0.25, accuracy: 1e-9)
        XCTAssertEqual(b[1].endFraction, 0.5, accuracy: 1e-9)
    }
}
