import Foundation
import SwiftUI
import ImageIO

private final class PublicSession:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping @Sendable (URLRequest?)->Void) {
        completionHandler(nil)
    }
    static let session:URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.timeoutIntervalForRequest = 16
        return URLSession(configuration:configuration,delegate:PublicSession(),delegateQueue:nil)
    }()
}

actor PublicCatalog {
    static let shared = PublicCatalog()
    private var nextTV = Date.distantPast
    private var pause:[String:Date] = [:]
    private var cache:[URL:(Date,J)] = [:]
    private func get(_ host:String,_ path:String,_ params:[String:String],ttl:Double)->JRequest {
        var url = URLComponents()
        url.scheme = "https"; url.host = host; url.path = path
        url.queryItems = params.keys.sorted().map { URLQueryItem(name:$0,value:params[$0]) }
        return JRequest(url:url.url,host:host,ttl:ttl)
    }
    private struct JRequest { let url:URL?; let host:String; let ttl:Double }
    private func read(_ request:JRequest,fresh:Bool = false) async throws -> J {
        guard let url = request.url else { throw Problem("Invalid search.") }
        if !fresh, let (expiry,data) = cache[url], expiry > .now { return data }
        if let delay = pause[request.host],delay > .now { throw Problem("Provider cooling down. Try again in \(Int(delay.timeIntervalSinceNow)+1) seconds.") }
        if request.host == "api.tvmaze.com" {
            while nextTV > .now { try await Task.sleep(for:.seconds(max(0.01,nextTV.timeIntervalSinceNow))) }
            nextTV = Date().addingTimeInterval(0.65)
        }
        try Task.checkCancellation()
        var req = URLRequest(url:url)
        req.setValue("GlDriveRemote/1.0",forHTTPHeaderField:"User-Agent")
        let (data,response) = try await PublicSession.session.data(for:req)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 || status == 503 { pause[request.host] = Date().addingTimeInterval(30) }
        guard status == 200, data.count < 12_000_000 else { throw Problem("Provider unavailable (HTTP \(status)). Try again shortly.") }
        let value = try JSONDecoder().decode(J.self,from:data)
        if request.ttl > 0 {
            if cache.count >= 18 { cache.removeAll() }
            cache[url] = (Date().addingTimeInterval(request.ttl),value)
        }
        return value
    }
    func pre(_ query:String,page:Int) async throws -> [J] {
        var params = ["limit":"100","page":String(page)]
        if !query.isEmpty { params["q"] = query }
        let result = try await read(get("api.predb.net","/",params,ttl:0))
        guard case .list(let rows) = result["data"] else { throw Problem("PreDB could not return releases.") }
        return rows.filter { !$0["release"].text.isEmpty }
    }
    func tv(day:String,web:Bool,fresh:Bool) async throws -> [J] {
        let request = get("api.tvmaze.com",web ? "/schedule/web" : "/schedule",web ? ["date":day] : ["country":"US","date":day],ttl:1800)
        let data = try await read(request,fresh:fresh)
        guard case .list(let episodes) = data else { throw Problem("TVMaze did not return a schedule.") }
        return episodes.compactMap { ep in
            let show = web ? ep["_embedded"]["show"] : ep["show"]
            guard ep["airdate"].text == day, !show["name"].text.isEmpty else { return nil }
            if web && ![1,2,3,107,287,310,329,347].contains(Int(show["webChannel"]["id"].text) ?? 0) { return nil }
            return J.tvListing(show,episode:ep)
        }
    }
    func search(_ query:String) async throws ->[J] {
        let value = try await read(get("api.tvmaze.com","/search/shows",["q":query],ttl:0))
        return value.array.prefix(10).map { J.tvListing($0["show"]) }
    }
    func cast(_ id:Int) async throws -> [J] {
        let data = try await read(get("api.tvmaze.com","/shows/\(id)/cast",[:],ttl:3600))
        return data.array.prefix(10).map { .object(["name":$0["person"]["name"],"role":$0["character"]["name"]]) }
    }
    func next(_ id:Int) async throws ->J {
        let show = try await read(get("api.tvmaze.com","/shows/\(id)",["embed":"nextepisode"],ttl:900))
        return J.tvListing(show,episode:show["_embedded"]["nextepisode"])
    }
}

struct Poster:View {
    let row:J
    var width:CGFloat = 76
    @State private var image:UIImage?
    @State private var loaded:URL?
    private static let images:NSCache<NSURL,UIImage> = {
        let c = NSCache<NSURL,UIImage>()
        c.countLimit = 110; c.totalCostLimit = 40*1024*1024
        return c
    }()
    var body:some View {
        let url = row.artwork
        ZStack {
            Color.header
            if loaded == url, let image {
                Image(uiImage:image).resizable().scaledToFill()
            } else {
                Image(systemName:row["type"].text == "Movie" ? "film" : "tv")
                    .font(.title2).foregroundStyle(Color.dim)
            }
        }.frame(width:width,height:width*1.5).clipShape(.rect(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(Color.edge)).accessibilityHidden(true)
            .task(id:url) {
                guard let url else { image = nil; loaded = nil; return }
                if let cached = Self.images.object(forKey:url as NSURL) { image = cached; loaded = url; return }
                do {
                    let (bytes,response) = try await PublicSession.session.data(from:url)
                    guard !Task.isCancelled, bytes.count <= 5_000_000, (response as? HTTPURLResponse)?.statusCode == 200,
                          response.mimeType?.hasPrefix("image/") == true else { return }
                    let cg = await Task.detached(priority:.utility) {
                        guard let source = CGImageSourceCreateWithData(bytes as CFData,nil) else { return nil as CGImage? }
                        return CGImageSourceCreateThumbnailAtIndex(source,0,[
                            kCGImageSourceCreateThumbnailFromImageAlways:true,
                            kCGImageSourceCreateThumbnailWithTransform:true,
                            kCGImageSourceThumbnailMaxPixelSize:540] as CFDictionary)
                    }.value
                    guard !Task.isCancelled, let cg else { return }
                    let value = UIImage(cgImage:cg)
                    Self.images.setObject(value,forKey:url as NSURL,cost:cg.bytesPerRow*cg.height)
                    image = value; loaded = url
                } catch { }
            }
    }
}

struct TitleTile:View {
    let row:J
    var badge = ""
    var detail = ""
    var tint:Color = .live
    var expanded = false
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(alignment:.top,spacing:13) {
                Poster(row:row,width:expanded ? 113 : 76)
                VStack(alignment:.leading,spacing:6) {
                    if !badge.isEmpty { Text(badge).font(.caption.bold()).foregroundStyle(tint) }
                    Text(row.discoveryName).font(expanded ? .title3.bold() : .headline).foregroundStyle(Color.ink).fixedSize(horizontal:false,vertical:true)
                    if !row.episodeLabel.isEmpty { Text(row.episodeLabel).font(.subheadline.weight(.medium)).foregroundStyle(Color.ink) }
                    let info = [row["type"].text.mediaTitle,row["genres"].text].summaryLine
                    Text(info).lineLimit(expanded ? nil : 2)
                    HStack(spacing:5) {
                        if !row.scoreLabel.isEmpty { Label(row.scoreLabel,systemImage:"star.fill").foregroundStyle(Color.warning).fixedSize() }
                        if !detail.isEmpty { Text(detail) }
                    }
                    if !expanded && !row["plot"].text.isEmpty { Text(row["plot"].text).lineLimit(2) }
                }.font(.caption).foregroundStyle(Color.dim).frame(maxWidth:.infinity,alignment:.leading)
                if !expanded { Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(Color.dim) }
            }
            if expanded && !row["plot"].text.isEmpty { Text(row["plot"].text).font(.subheadline).foregroundStyle(Color.ink).textSelection(.enabled) }
        }.multilineTextAlignment(.leading).padding(12).background(Color.sheet,in:.rect(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.edge)).contentShape(Rectangle())
    }
}
