import Foundation

@main struct IntroChecks {
    static func main() {
        var state = IntroPlayback.waiting
        func shown(_ active:Bool=true,_ locked:Bool=false,_ mode:IntroFrequency = .unlock,_ reduced:Bool=false) -> Bool {
            state.visible(active:active,locked:locked,frequency:mode,reduceMotion:reduced)
        }
        state.activate(locked:true,frequency:.unlock,reduceMotion:false)
        precondition(!shown(true,true))
        precondition(!shown(false,true))
        // Authentication can finish before or after UIKit becomes active.
        state.activate(locked:true,frequency:.unlock,reduceMotion:false)
        precondition(!shown(true,true) && shown())
        precondition(!shown(false,false) && shown())
        state = .done
        state.activate(locked:false,frequency:.unlock,reduceMotion:false)
        precondition(!shown())
        for frequency in IntroFrequency.allCases {
            for locked in [true,false] {
                state = .background
                state.activate(locked:locked,frequency:frequency,reduceMotion:false)
                precondition(shown(true,false,frequency) == (frequency == .always || (locked && frequency == .unlock)))
            }
        }
        state = .waiting
        state.activate(locked:false,frequency:.unlock,reduceMotion:true)
        precondition(!shown())
        state = .replay
        precondition(shown(true,false,.off,true) && !shown(true,true,.off,true))
        state = .done
        state.activate(locked:true,frequency:.always,reduceMotion:false)
        precondition(!shown())
        print("Intro lifecycle checks passed")
    }
}