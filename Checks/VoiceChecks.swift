import Foundation

@main struct VoiceChecks {
    static func main() throws {
        let pause = VoiceChange(race:false,pause:true)
        let resume = VoiceChange(race:true,pause:false)
        precondition(VoiceRequest.parse("Please pause the download.") == .change(pause))
        precondition(VoiceRequest.parse("Resume my race") == .change(resume))
        precondition(VoiceRequest.parse("What's my F X P progress?") == .check(.races))
        precondition(VoiceRequest.parse("How much space is free?") == .check(.storage))
        precondition(VoiceRequest.parse("How fast are my downloads?") == .check(.downloads))
        precondition(VoiceRequest.parse("Is the PC online?") == .check(.connection))
        precondition(VoiceRequest.parse("Confirm.") == .confirm)
        for unsafe in ["Don't pause the download","pause all downloads","delete the race","do not confirm","cancel and confirm","start the queue","resume the race then pause it"] {
            precondition(VoiceRequest.parse(unsafe) == .unknown)
        }
        let result = try JSONDecoder().decode(J.self,from:Data(#"{"items":[{"id":7,"serverId":"a","status":"Downloading"}],"total":1}"#.utf8))
        let target = pause.uniqueTarget(result)!
        let session = UUID(), date = Date.now
        let pending = PendingVoiceChange(change:pause,target:target,session:session,created:date)
        precondition(pending.permits(result,session:session,now:date))
        precondition(!pending.permits(result,session:UUID(),now:date))
        precondition(!pending.permits(result,session:session,now:date.addingTimeInterval(30)))
        for changed in [#"{"items":[{"id":7,"serverId":"a","status":"Downloading"}],"total":2}"#,
                        #"{"items":[{"id":8,"serverId":"a","status":"Downloading"}],"total":1}"#,
                        #"{"items":[{"id":7,"serverId":"b","status":"Downloading"}],"total":1}"#,
                        #"{"items":[{"id":7,"serverId":"a","status":"Paused"}],"total":1}"#] {
            let live = try JSONDecoder().decode(J.self,from:Data(changed.utf8))
            precondition(!pending.permits(live,session:session,now:date))
        }
        let one:J = .object(["id":.string("a"),"state":.string("Paused")])
        precondition(resume.uniqueTarget(.object(["jobs":.list([one])])) == ["id":.string("a")])
        precondition(resume.uniqueTarget(.object(["jobs":.list([one,one])])) == nil)
        precondition(pause.tool == "downloads.pause" && resume.tool == "spread.resume")
        print("Voice grammar, confirmation expiry, session, target and ambiguity checks passed")
    }
}
