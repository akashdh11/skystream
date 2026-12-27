import XCTest

@testable import SkyPlayerCore

final class FilmFoldersTests: XCTestCase {
  private let base = FileManager.default.temporaryDirectory.appending(path: "FilmFoldersTests-\(UUID().uuidString)")
  private lazy var homes = [base.appending(path: "a"), base.appending(path: "b c")]
  private lazy var folders = FilmFolders(in: homes)

  override func tearDownWithError() throws {
    for home in homes { chmod(home.path(percentEncoded: false), 0o700) }
    try? FileManager.default.removeItem(at: base)
  }

  /// A folder of a film with `bytes` in it, one of them deeper down.
  private func film(_ name: String, in home: Int = 0, bytes: Int = 100, isMarked: Bool = true) throws -> URL {
    let folder = homes[home].appending(path: name)
    let deeper = folder.appending(path: "seg")
    try FileManager.default.createDirectory(at: deeper, withIntermediateDirectories: true)
    try Data(count: bytes - 1).write(to: folder.appending(path: "init.mp4"))
    try Data(count: 1).write(to: deeper.appending(path: "1.m4s"))
    if isMarked { XCTAssertNotNil(FilmFolders.hold(folder)) }
    return folder
  }

  private func isThere(_ folder: URL) -> Bool {
    FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
  }

  func testWithoutAFilmThereIsNothing() throws {
    XCTAssertEqual(folders.bytes(), 0)
    XCTAssertNoThrow(try folders.clear())
  }

  func testAllThatFilmsHoldIsCounted() throws {
    _ = try film("1", bytes: 1000)
    _ = try film("2", in: 1, bytes: 30)
    let playing = try film("3", bytes: 4)
    let hold = FilmFolders.hold(playing)
    XCTAssertEqual(folders.bytes(), 1034)
    withExtendedLifetime(hold) {}
  }

  func testWhatNobodyPlaysGoes() throws {
    let left = try [film("1"), film("2", in: 1)]
    try folders.clear()
    XCTAssertEqual(left.map(isThere), [false, false])
    XCTAssertEqual(folders.bytes(), 0)
  }

  func testTheFilmThatPlaysStaysUntilItsEnd() throws {
    let playing = try film("1")
    let left = try film("2")
    var hold = FilmFolders.hold(playing)
    XCTAssertNotNil(hold)
    try folders.clear()
    XCTAssertEqual([playing, left].map(isThere), [true, false])
    XCTAssertEqual(folders.bytes(), 100)

    hold = nil
    try folders.clear()
    XCTAssertFalse(isThere(playing))
  }

  func testAFolderThatIsJustBeingMadeStays() throws {
    let new = homes[0].appending(path: "1")
    try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
    try folders.clear()
    XCTAssertTrue(isThere(new))

    // Its marker has come, and the lock on it comes next.
    try Data().write(to: new.appending(path: FilmFolders.marker))
    try folders.clear()
    XCTAssertTrue(isThere(new))
  }

  func testAFolderWithoutAMarkerIsNotOurs() throws {
    let other = try film("1", isMarked: false)
    try folders.clear()
    XCTAssertTrue(isThere(other))
  }

  func testNothingElseIsTouched() throws {
    let film = try film("1")
    let elsewhere = base.appending(path: "elsewhere")
    try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
    try Data(count: 7).write(to: elsewhere.appending(path: "other"))
    let link = homes[0].appending(path: "link")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: elsewhere)
    let file = homes[0].appending(path: "file")
    try Data(count: 7).write(to: file)

    try folders.clear()
    XCTAssertFalse(isThere(film))
    XCTAssertTrue(isThere(elsewhere.appending(path: "other")))
    XCTAssertTrue(isThere(file))
  }

  func testWhatCannotBeRemovedIsSaidOnceTheRestHasGone() throws {
    let fixed = try film("1")
    let left = try film("2", in: 1)
    chmod(homes[0].path(percentEncoded: false), 0o500)
    XCTAssertThrowsError(try folders.clear())
    XCTAssertEqual([fixed, left].map(isThere), [true, false])
  }
}
