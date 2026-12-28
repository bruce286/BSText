//
//  BSTextLayoutCompat.swift
//  BSTextCompat
//
//  Lightweight compatibility accessors bridging 2.x `TextLayout` callers to 3.0 `BSLayoutSnapshot`.
//

@_exported import BSTextCore
@_exported import BSTextRender

public extension TextLayout {
    /// Exposes the immutable `BSLayoutSnapshot` backing this `TextLayout` instance.
    var bs_snapshot: BSLayoutSnapshot {
        snapshot
    }
}
