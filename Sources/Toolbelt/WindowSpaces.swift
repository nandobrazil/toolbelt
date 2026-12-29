import CoreGraphics
import Foundation

enum WindowSpaces {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SpacesForWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?

    private static let allSpacesMask: Int32 = 7
    private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let mainConnection = function(named: "CGSMainConnectionID", as: MainConnection.self)
    private static let spacesForWindows = function(named: "CGSCopySpacesForWindows", as: SpacesForWindows.self)

    static func isAssignedToSpace(_ window: CGWindowID) -> Bool {
        guard let mainConnection, let spacesForWindows else { return false }
        let spaces = spacesForWindows(mainConnection(), allSpacesMask, [window] as CFArray)?.takeRetainedValue()
        return spaces.map { CFArrayGetCount($0) > 0 } ?? false
    }

    private static func function<Function>(named name: String, as type: Function.Type) -> Function? {
        guard let skyLight, let symbol = dlsym(skyLight, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}
