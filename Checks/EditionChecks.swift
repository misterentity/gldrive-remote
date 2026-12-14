import Foundation

@main
struct EditionChecks {
    static func main() throws {
        func file(_ name:String,_ other:String,_ size:Int) -> J {
            .object(["folderPath":.string(name),"comparePath":.string(other),"archiveSize":.number(Decimal(size))])
        }
        func pair(_ a:String,_ b:String,_ size:Int,_ size2:Int) -> EditionBatch.Group {
            let files = [file(a,b,size),file(b,a,size2)]
            precondition(EditionBatch.conflict(files))
            let group = EditionBatch(files).groups[0]
            precondition(group.retaining(a.lowercased()) == [a.lowercased()])
            precondition(group.retaining(nil).count == 2)
            return group
        }
        precondition(pair("a.2160p.mkv","b.1080p.mkv",2,5).preferred=="a.2160p.mkv")
        precondition(pair("a.1080p.mp4","B.1080p.REMUX.mkv",10,8).preferred=="b.1080p.remux.mkv")
        precondition(pair("a.1080p.mp4","b.1080p.mp4",11,15).preferred=="b.1080p.mp4")
        precondition(pair("a.DV.mkv","b.HDR.mkv",5,5).preferred == nil)
        let group = EditionBatch([file("A","B",40),file("B","a",20),file("C","a",15)]).groups[0]
        precondition(group.retaining("a")==["a"])
        precondition(group.retaining("b")==["b","c"])
        precondition(EditionBatch([file("a","other",3)]).groups.isEmpty)
        precondition(EditionBatch([file("a","b",5),file("b","A",4),file("x","",1)]).singles.count==1)
        if CommandLine.arguments.count==2 {
            let data = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
            let rows = try JSONDecoder().decode([J].self,from:data)
            let batch = EditionBatch(rows)
            let retained = batch.groups.reduce(into:Set<String>()) { $0.formUnion($1.retaining($1.preferred)) }
            let active = rows.filter { !retained.contains(EditionBatch.key($0)) }
            precondition(!EditionBatch.conflict(active))
            precondition(batch.singles.allSatisfy { active.contains($0) })
            for g in batch.groups {
                precondition(!retained.isDisjoint(with:g.keys))
                for row in g.files where active.contains(row) { precondition(retained.contains(EditionBatch.other(row))) }
            }
            print("files",rows.count,"groups",batch.groups.count,"kept",retained.count,"other files",batch.singles.count,"remaining conflicts",EditionBatch.conflict(active))
        }
        print("PASS")
    }
}