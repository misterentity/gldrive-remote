import Foundation

// Use the current window, even while resizing or the keyboard is visible.
struct DashboardLayout {
    static let railWidth:CGFloat = 84
    let sidebar:Bool
    let pairedPanels:Bool
    let sideTabs:Bool

    init(width:CGFloat,largeText:Bool,leading:CGFloat = 0,trailing:CGFloat = 0) {
        // In portrait the outer screen reports a tall, one-sided status area.
        // Let the system place tabs there, including its camera and clock clearances.
        sideTabs = width < 550 && max(leading,trailing) >= 64 && min(leading,trailing) < 24
        sidebar = !largeText && width >= 760
        let contentWidth = width - (sidebar ? Self.railWidth + 1 : 0)
        pairedPanels = !largeText && contentWidth >= 636
    }
}
