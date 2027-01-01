import Foundation
import ReadingBridge

// Chrome starts a fresh process for each sendNativeMessage.
guard CommandLine.arguments.dropFirst().first == Bridge.origin else { exit(EXIT_FAILURE) }
do {
    let request = try Bridge.read(STDIN_FILENO)
    try Bridge.write(Bridge.forward(request), to: STDOUT_FILENO)
} catch {
    try? Bridge.write(Bridge.unavailable, to: STDOUT_FILENO)
}
