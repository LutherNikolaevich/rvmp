import Foundation
import XCTest
@testable import RvmpCore

final class LaunchAgentPlistTests: XCTestCase {
    private let executablePath = "/Users/example/.local/bin/rvmp"
    private let logPath = "/Users/example/Library/Logs/rvmp.log"

    func testGeneratesExpectedLaunchAgentPropertyList() throws {
        let data = try LaunchAgentPlist.data(
            executablePath: executablePath,
            logPath: logPath
        )

        var format = PropertyListSerialization.PropertyListFormat.xml
        let object = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: &format
        )
        let plist = try XCTUnwrap(object as? [String: Any])

        XCTAssertEqual(format, .xml)
        XCTAssertEqual(LaunchAgentPlist.label, "com.mcvoid.rvmp")
        XCTAssertEqual(plist["Label"] as? String, LaunchAgentPlist.label)
        XCTAssertEqual(
            plist["ProgramArguments"] as? [String],
            [executablePath, "start", "--foreground", "--daemon"]
        )
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(plist["KeepAlive"] as? Bool, false)
        XCTAssertEqual(plist["StandardOutPath"] as? String, logPath)
        XCTAssertEqual(plist["StandardErrorPath"] as? String, logPath)
        XCTAssertEqual(plist.count, 6)
    }

    func testRoundTripsThroughPropertyListSerialization() throws {
        let data = try LaunchAgentPlist.data(
            executablePath: executablePath,
            logPath: logPath
        )
        var format = PropertyListSerialization.PropertyListFormat.xml
        let object = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: &format
        )
        let decoded = try XCTUnwrap(object as? [String: Any])

        let reserialized = try PropertyListSerialization.data(
            fromPropertyList: decoded,
            format: .xml,
            options: 0
        )
        var roundTripFormat = PropertyListSerialization.PropertyListFormat.xml
        let roundTripObject = try PropertyListSerialization.propertyList(
            from: reserialized,
            options: [],
            format: &roundTripFormat
        )
        let roundTrip = try XCTUnwrap(roundTripObject as? [String: Any])

        XCTAssertEqual(roundTripFormat, .xml)
        XCTAssertEqual(
            NSDictionary(dictionary: decoded),
            NSDictionary(dictionary: roundTrip)
        )
        XCTAssertEqual(
            NSDictionary(
                dictionary: LaunchAgentPlist.propertyList(
                    executablePath: executablePath,
                    logPath: logPath
                )
            ),
            NSDictionary(dictionary: roundTrip)
        )
    }
}
