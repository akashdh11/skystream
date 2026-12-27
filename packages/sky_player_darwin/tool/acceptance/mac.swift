// What heat.py has to know of the Mac: {"screen":"on","thermal":"nominal"}. A screen can be off or locked as well.
import CoreGraphics
import Foundation

let session = CGSessionCopyCurrentDictionary() as? [String: Any]
let isLocked = session.map { $0["CGSSessionScreenIsLocked"] as? Bool ?? false } ?? true
let screen = CGDisplayIsAsleep(CGMainDisplayID()) != 0 ? "off" : isLocked ? "locked" : "on"
let states = ["nominal", "fair", "serious", "critical"]
let thermal = states[min(ProcessInfo.processInfo.thermalState.rawValue, states.count - 1)]
print("{\"screen\":\"\(screen)\",\"thermal\":\"\(thermal)\"}")
