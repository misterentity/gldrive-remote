import Foundation

@main
enum DashboardLayoutChecks {
    static func main() {
        for width:CGFloat in [320,375,390,430,466,600,635] {
            let layout = DashboardLayout(width:width,largeText:false)
            precondition(!layout.sidebar && !layout.pairedPanels)
        }
        for width:CGFloat in [636,669,720,759] {
            let layout = DashboardLayout(width:width,largeText:false)
            precondition(!layout.sidebar && layout.pairedPanels)
        }
        for width:CGFloat in [760,844,895,951,1024] {
            let layout = DashboardLayout(width:width,largeText:false)
            precondition(layout.sidebar && layout.pairedPanels)
            precondition((width - DashboardLayout.railWidth - 1 - 36) / 2 >= 300)
            let large = DashboardLayout(width:width,largeText:true)
            precondition(!large.sidebar && !large.pairedPanels)
        }
        for large in [false,true] {
            for (leading,trailing) in [(0,84),(84,0),(0,72)] {
                let front = DashboardLayout(width:382,largeText:large,
                                            leading:CGFloat(leading),trailing:CGFloat(trailing))
                precondition(front.sideTabs && !front.sidebar && !front.pairedPanels)
            }
            for (width,leading,trailing) in [(382,0,0),(382,0,20),(382,72,72),(669,0,84),(895,84,0)] {
                let other = DashboardLayout(width:CGFloat(width),largeText:large,
                                            leading:CGFloat(leading),trailing:CGFloat(trailing))
                precondition(!other.sideTabs)
            }
        }
        print("Dashboard width, side insets and text size checks passed")
    }
}
