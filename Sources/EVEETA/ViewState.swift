import SwiftUI

/// Recent SDKs implement `@State` as a macro whose plugin ships only with full Xcode.
/// Referring to the property-wrapper type through an alias keeps the project buildable
/// with just the Command Line Tools (`swift build`).
typealias ViewState<Value> = SwiftUI.State<Value>
