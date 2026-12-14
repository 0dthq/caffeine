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

    func testStageIndexFindsTheBandForAMoment() {
        // Three even bands over a 30 s shot: [0,10) [10,20) [20,30].
        let bands = stageBands(profileJSON: #"{"name":"P","stages":[{"name":"A"},{"name":"B"},{"name":"C"}]}"#, samples: [])
        XCTAssertEqual(stageIndex(at: 0, in: bands, duration: 30), 0)
        XCTAssertEqual(stageIndex(at: 9.9, in: bands, duration: 30), 0)
        XCTAssertEqual(stageIndex(at: 10, in: bands, duration: 30), 1)   // boundary belongs to the later band
        XCTAssertEqual(stageIndex(at: 25, in: bands, duration: 30), 2)
        XCTAssertEqual(stageIndex(at: 30, in: bands, duration: 30), 2)   // the closing edge is the last stage's
        XCTAssertEqual(stageIndex(at: 999, in: bands, duration: 30), 2)  // clamped past the end
        XCTAssertEqual(stageIndex(at: -5, in: bands, duration: 30), 0)   // clamped before the start
    }

    func testStageIndexDegenerateInputsGiveNil() {
        let bands = stageBands(profileJSON: #"{"name":"P","stages":[{"name":"A"},{"name":"B"}]}"#, samples: [])
        XCTAssertNil(stageIndex(at: 5, in: [], duration: 30))
        XCTAssertNil(stageIndex(at: 5, in: bands, duration: 0))
        XCTAssertNil(stageIndex(at: 5, in: bands, duration: -1))
    }
}
